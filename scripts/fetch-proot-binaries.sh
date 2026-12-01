#!/bin/bash
# Fetch pre-compiled PRoot binaries from Termux packages for Android.
# Extracts proot, libtalloc, and loader from Termux .deb packages.
# Places them in jniLibs/<abi>/lib*.so so Android auto-extracts
# them to nativeLibraryDir with execute permission (bypasses W^X).
#
# At runtime, BootstrapManager copies libtalloc.so → libtalloc.so.2
# (matching the SONAME proot expects) in a writable directory.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
JNILIBS_DIR="$SCRIPT_DIR/../flutter_app/android/app/src/main/jniLibs"
TMP_DIR=$(mktemp -d)

trap 'rm -rf "$TMP_DIR"' EXIT

TERMUX_REPO="https://packages.termux.dev/apt/termux-main"

# Fetch a Termux package and extract binaries
fetch_termux_pkg() {
    local pkg_name="$1"
    local deb_arch="$2"
    local extract_dir="$3"

    echo "    Fetching $pkg_name for $deb_arch..."

    # Get package filename from repo index
    local pkg_url
    pkg_url=$(curl -fsSL "${TERMUX_REPO}/dists/stable/main/binary-${deb_arch}/Packages" \
        | grep -A 20 "^Package: ${pkg_name}$" \
        | grep "^Filename:" \
        | head -1 \
        | awk '{print $2}')

    if [ -z "$pkg_url" ]; then
        echo "    WARN: $pkg_name not found in Termux repo for $deb_arch"
        return 1
    fi

    local deb_file="$TMP_DIR/${pkg_name}-${deb_arch}.deb"
    curl -fsSL "${TERMUX_REPO}/${pkg_url}" -o "$deb_file"

    mkdir -p "$extract_dir"
    cd "$extract_dir"
    # macOS 自带的是 BSD ar，它把 `data.tar.xz/` 当成目录名，直接报
    # "ar: data.tar.xz/: No such file or directory" 而解不出任何成员。
    # 先试 ar（Linux 上是 GNU ar），没解出 data.tar.* 就退回 bsdtar，
    # libarchive 能直接读 deb 容器。
    ar x "$deb_file" 2>/dev/null || true
    if [ ! -f data.tar.xz ] && [ ! -f data.tar.gz ] && [ ! -f data.tar.zst ]; then
        rm -rf "${extract_dir:?}"/*
        tar xf "$deb_file" -C "$extract_dir"
    fi
    # Handle different compression formats
    if [ -f data.tar.xz ]; then
        tar xf data.tar.xz
    elif [ -f data.tar.gz ]; then
        tar xf data.tar.gz
    elif [ -f data.tar.zst ]; then
        if command -v zstd >/dev/null 2>&1; then
            zstd -d data.tar.zst -o data.tar && tar xf data.tar
        else
            tar --zstd -xf data.tar.zst
        fi
    else
        tar xf data.tar.* 2>/dev/null
    fi
    cd "$SCRIPT_DIR"
}

fetch_for_abi() {
    local jni_abi="$1"
    local deb_arch="$2"
    local out_dir="$JNILIBS_DIR/$jni_abi"
    local extract_base="$TMP_DIR/extract-$jni_abi"

    mkdir -p "$out_dir"
    echo "  [$jni_abi]"

    # Fetch proot package (includes proot binary + loader)
    local proot_dir="$extract_base/proot"
    if ! fetch_termux_pkg "proot" "$deb_arch" "$proot_dir"; then
        return 1
    fi

    # Fetch libtalloc package
    local talloc_dir="$extract_base/talloc"
    if ! fetch_termux_pkg "libtalloc" "$deb_arch" "$talloc_dir"; then
        return 1
    fi

    # Copy proot binary
    local proot_bin
    proot_bin=$(find "$proot_dir" -name "proot" -path "*/bin/*" -type f | head -1)
    if [ -z "$proot_bin" ]; then
        echo "  [$jni_abi] ERROR: proot binary not found"
        return 1
    fi
    cp "$proot_bin" "$out_dir/libproot.so"
    chmod 755 "$out_dir/libproot.so"

    # Copy loader (64-bit or matching arch)
    local loader
    loader=$(find "$proot_dir" -name "loader" -not -name "loader32" -path "*/proot/*" -type f | head -1)
    if [ -n "$loader" ]; then
        cp "$loader" "$out_dir/libprootloader.so"
        chmod 755 "$out_dir/libprootloader.so"
    fi

    # Copy loader32 (for 32-bit compat)
    local loader32
    loader32=$(find "$proot_dir" -name "loader32" -path "*/proot/*" -type f | head -1)
    if [ -n "$loader32" ]; then
        cp "$loader32" "$out_dir/libprootloader32.so"
        chmod 755 "$out_dir/libprootloader32.so"
    fi

    # Copy libtalloc (renamed to lib*.so for Android packaging)
    local talloc_lib
    talloc_lib=$(find "$talloc_dir" -name "libtalloc.so.*" -not -name "*.py" -type f | head -1)
    if [ -z "$talloc_lib" ]; then
        # Try the symlink target
        talloc_lib=$(find "$talloc_dir" -name "libtalloc.so" -type f -o -name "libtalloc.so" -type l | head -1)
    fi
    if [ -n "$talloc_lib" ]; then
        # Resolve symlink and copy actual file
        cp -L "$talloc_lib" "$out_dir/libtalloc.so"
        chmod 755 "$out_dir/libtalloc.so"
    else
        echo "  [$jni_abi] WARN: libtalloc not found"
    fi

    echo "  [$jni_abi] OK — $(ls "$out_dir"/ | tr '\n' ' ')"
}

echo "=== Fetching PRoot + libtalloc from Termux packages ==="
echo ""

SUCCESS=0
FAILED=0

for entry in "arm64-v8a:aarch64" "armeabi-v7a:arm" "x86_64:x86_64"; do
    IFS=':' read -r abi deb_arch <<< "$entry"

    if fetch_for_abi "$abi" "$deb_arch"; then
        SUCCESS=$((SUCCESS + 1))
    else
        echo "  [$abi] FAILED"
        FAILED=$((FAILED + 1))
    fi
    echo ""
done

echo "=== Summary ==="
echo "Success: $SUCCESS / 3"
if [ "$FAILED" -gt 0 ]; then
    echo "Failed: $FAILED"
fi

echo ""
echo "Files:"
ls -la "$JNILIBS_DIR"/*/lib*.so 2>/dev/null || echo "  (none)"

# ── 16KB 页对齐校验 ──────────────────────────────────────────────
# Android 15 起，支持 16KB 内存页的 64 位设备要求所有已加载的 .so 满足
# PT_LOAD 段 p_align >= 16384。不满足的库在这类设备上 dlopen 直接失败，
# 表现为 PRoot 起不来、初始化卡在某个百分比。
#
# 注意：只约束 64 位 ABI。armeabi-v7a 永远是 4KB 页，不需要也不应该改。
#
# 这里在抓取后立即校验，避免上游哪天换回 4KB 对齐的包而我们毫无察觉 ——
# 那种情况在 4KB 页设备上一切正常，只在 16KB 设备上炸，很难定位。
if command -v python3 >/dev/null 2>&1; then
    echo ""
    echo "=== Checking 16KB page alignment (64-bit ABIs) ==="
    python3 - "$JNILIBS_DIR" <<'PYEOF'
import struct, sys, os, glob

root = sys.argv[1]
failed = []

def alignments(path):
    with open(path, 'rb') as fh:
        d = fh.read()
    if d[:4] != b'\x7fELF':
        return None
    is64 = d[4] == 2
    if is64:
        phoff, = struct.unpack_from('<Q', d, 0x20)
        phentsize, phnum = struct.unpack_from('<HH', d, 0x36)
        align_off = 0x30
    else:
        phoff, = struct.unpack_from('<I', d, 0x1C)
        phentsize, phnum = struct.unpack_from('<HH', d, 0x2A)
        align_off = 0x1C
    out = []
    for i in range(phnum):
        base = phoff + i * phentsize
        ptype, = struct.unpack_from('<I', d, base)
        if ptype != 1:  # PT_LOAD
            continue
        fmt = '<Q' if is64 else '<I'
        val, = struct.unpack_from(fmt, d, base + align_off)
        out.append(val)
    return is64, out

for abi in ('arm64-v8a', 'x86_64'):
    for path in sorted(glob.glob(os.path.join(root, abi, '*.so'))):
        parsed = alignments(path)
        if parsed is None:
            print(f"  SKIP {abi}/{os.path.basename(path)} (not an ELF file)")
            continue
        is64, aligns = parsed
        if not is64:
            continue
        bad = [a for a in aligns if a < 16384]
        name = f"{abi}/{os.path.basename(path)}"
        if bad:
            print(f"  FAIL {name}: p_align={aligns} (< 16384)")
            failed.append(name)
        else:
            print(f"  OK   {name}: p_align={aligns}")

if failed:
    print("")
    print("ERROR: the following 64-bit libraries are not 16KB-aligned:")
    for n in failed:
        print(f"  - {n}")
    print("These would fail to load on Android 15+ devices with 16KB pages.")
    sys.exit(1)
print("")
print("All 64-bit libraries are 16KB-aligned.")
PYEOF
    if [ $? -ne 0 ]; then
        echo ""
        echo "Aborting: fix the alignment issue before building."
        exit 1
    fi
else
    echo ""
    echo "WARN: python3 not found, skipping 16KB alignment check."
fi

#!/bin/bash
# 构建 OpenClaw Flutter APK（本地出包，供真机安装验证）
#
# 签名密钥的唯一来源是私有仓库 openclaw-termux-zh-secrets 里的
# openclaw-release.keystore。脚本在构建前校验 keystore 本身的证书指纹、
# 构建后再校验 APK 的实际签名指纹，任一不符立即失败。
#
# 为什么构建前也要校验：app/build.gradle 判断签名可用性的条件是
# 「key.properties 里配的 storeFile 存在」，只看存在、不看是不是原来那把钥匙。
# 一旦密钥文件被删，Android 工具链会自动生成一把新的 debug keystore，
# 判断重新变真、构建也不报错，但签出来是另一个证书，装不上已有设备。
# 构建前校验就是为了堵掉这个静默失败。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
FLUTTER_DIR="$PROJECT_DIR/flutter_app"
ANDROID_DIR="$FLUTTER_DIR/android"
EXPECTED_FILE="$PROJECT_DIR/signing/expected-cert-sha256.txt"

# keystore 路径。默认指向私有仓库的本地克隆，可用 OPENCLAW_KEYSTORE 覆盖，
# 但覆盖后的证书指纹必须与 signing/expected-cert-sha256.txt 一致。
KEYSTORE_PATH="${OPENCLAW_KEYSTORE:-$HOME/studyspace/openclaw-signing-repo/openclaw-release.keystore}"
KEY_ALIAS="${OPENCLAW_KEY_ALIAS:-androiddebugkey}"
STORE_PASSWORD="${OPENCLAW_STORE_PASSWORD:-android}"
KEY_PASSWORD="${OPENCLAW_KEY_PASSWORD:-android}"

echo "=== OpenClaw APK Build ==="
echo ""

# ---------- Step 0: 定位工具链 ----------
# 先找 JDK。macOS 自带的 /usr/bin/keytool 与 /usr/libexec/java_home 在未安装
# 全局 Java 时都是空壳：前者打印 "Unable to locate a Java Runtime" 却仍返回
# 退出码 0，后者直接失败。所以既不能用退出码判断，也不能只看 PATH，
# 必须逐个候选目录验证 bin/java 真的能跑，然后导出 JAVA_HOME —— Gradle 与
# apksigner 都依赖它。
JDK_HOME=""
for cand in \
    "${JAVA_HOME:-}" \
    "$(/usr/libexec/java_home 2>/dev/null || true)" \
    "/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
    /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
    /opt/homebrew/opt/openjdk/libexec/openjdk.jdk/Contents/Home \
    /usr/local/opt/openjdk/libexec/openjdk.jdk/Contents/Home; do
    if [ -n "$cand" ] && [ -x "$cand/bin/java" ] && "$cand/bin/java" -version >/dev/null 2>&1; then
        JDK_HOME="$cand"
        break
    fi
done
if [ -z "$JDK_HOME" ]; then
    echo "ERROR: 找不到可用的 JDK（Gradle 与 apksigner 都需要）。" >&2
    echo "       macOS: brew install openjdk@21，或安装 Android Studio（自带 JBR）。" >&2
    exit 1
fi
export JAVA_HOME="$JDK_HOME"
export PATH="$JAVA_HOME/bin:$PATH"
KEYTOOL_BIN="$JAVA_HOME/bin/keytool"
echo "[0/5] JDK: $JDK_HOME"

FLUTTER_BIN="$(command -v flutter || true)"
if [ -z "$FLUTTER_BIN" ] && [ -f "$ANDROID_DIR/local.properties" ]; then
    SDK_FROM_PROPS=$(grep -E '^flutter\.sdk=' "$ANDROID_DIR/local.properties" | cut -d= -f2- || true)
    if [ -n "${SDK_FROM_PROPS:-}" ] && [ -x "$SDK_FROM_PROPS/bin/flutter" ]; then
        FLUTTER_BIN="$SDK_FROM_PROPS/bin/flutter"
    fi
fi
if [ -z "$FLUTTER_BIN" ]; then
    echo "ERROR: 找不到 flutter 命令，android/local.properties 里也没有可用的 flutter.sdk" >&2
    exit 1
fi
echo "      Flutter: $FLUTTER_BIN"

if [ ! -f "$EXPECTED_FILE" ]; then
    echo "ERROR: 缺少 $EXPECTED_FILE，无法校验签名指纹" >&2
    exit 1
fi
EXPECTED_SHA256=$(tr -d ' \t\r\n' < "$EXPECTED_FILE" | tr 'A-Z' 'a-z')
if [ -z "$EXPECTED_SHA256" ]; then
    echo "ERROR: $EXPECTED_FILE 内容为空" >&2
    exit 1
fi
echo "      期望证书指纹: $EXPECTED_SHA256"
echo ""

# ---------- Step 1: 构建前校验密钥本体 ----------
echo "[1/5] 校验签名密钥..."
if [ ! -f "$KEYSTORE_PATH" ]; then
    cat >&2 <<EOF
ERROR: 找不到签名密钥 $KEYSTORE_PATH

发布签名密钥只允许来自私有仓库，不要用 ~/.android/debug.keystore 顶替：
  git clone git@github.com:xushankun/openclaw-termux-zh-secrets.git \\
      ~/studyspace/openclaw-signing-repo
或设置 OPENCLAW_KEYSTORE 指向正确文件。
EOF
    exit 1
fi

# 末尾的 || true 是必需的：keytool 读不出指纹时 grep 返回非零，
# 在 set -e + pipefail 下整个赋值会直接终止脚本，连下面的报错都打不出来。
KEYSTORE_SHA256=$("$KEYTOOL_BIN" -list -v \
    -keystore "$KEYSTORE_PATH" \
    -alias "$KEY_ALIAS" \
    -storepass "$STORE_PASSWORD" 2>/dev/null \
    | grep -m1 'SHA256:' | sed 's/.*SHA256: *//' | tr -d ':' | tr 'A-Z' 'a-z' || true)

if [ -z "$KEYSTORE_SHA256" ]; then
    echo "ERROR: 无法从 $KEYSTORE_PATH 读出证书指纹（口令或别名不对？）" >&2
    exit 1
fi
echo "      密钥实际指纹: $KEYSTORE_SHA256"
if [ "$KEYSTORE_SHA256" != "$EXPECTED_SHA256" ]; then
    cat >&2 <<EOF
ERROR: 签名密钥不是发布用的那一把。

  $KEYSTORE_PATH
  实际: $KEYSTORE_SHA256
  期望: $EXPECTED_SHA256

用错密钥签出的包无法覆盖安装到已有设备上，已中止构建。
EOF
    exit 1
fi
echo "      OK: 密钥与发布证书一致"
echo ""

# ---------- Step 2: 让 key.properties 指向这把密钥 ----------
KEY_PROPERTIES="$ANDROID_DIR/key.properties"
CURRENT_STORE_FILE=""
if [ -f "$KEY_PROPERTIES" ]; then
    CURRENT_STORE_FILE=$(grep -E '^storeFile=' "$KEY_PROPERTIES" | cut -d= -f2- || true)
fi
if [ "$CURRENT_STORE_FILE" != "$KEYSTORE_PATH" ]; then
    echo "[2/5] 重新生成 key.properties，指向私有库密钥..."
    cat > "$KEY_PROPERTIES" <<EOF
storePassword=$STORE_PASSWORD
keyPassword=$KEY_PASSWORD
keyAlias=$KEY_ALIAS
storeFile=$KEYSTORE_PATH
EOF
else
    echo "[2/5] key.properties 已指向私有库密钥"
fi
echo ""

# ---------- Step 3: 准备依赖 ----------
# 路径必须与 fetch-proot-binaries.sh 里的 JNILIBS_DIR 一致：
# 是 android/app/src/main/jniLibs，不是 android/app/jniLibs。原先少了
# src/main 这一层，判断永远为假，于是每次构建都重新下载一遍二进制。
if [ ! -f "$ANDROID_DIR/app/src/main/jniLibs/arm64-v8a/libproot.so" ]; then
    echo "[3/5] 下载 PRoot 二进制..."
    bash "$SCRIPT_DIR/fetch-proot-binaries.sh"
else
    echo "[3/5] PRoot 二进制已存在"
fi
cd "$FLUTTER_DIR"
"$FLUTTER_BIN" pub get
echo ""

# ---------- Step 4: 出包 ----------
# 必须带 --split-per-abi：ABI 分包会把 versionCode 抬到 base+2000（arm64），
# 与 CI 产物保持同一套编号。若打成通用包，versionCode 只有 base 值，
# 比手机上已装的发布版小，adb install -r 会 INSTALL_FAILED_VERSION_DOWNGRADE。
echo "[4/5] 构建 ARM64 release APK..."
"$FLUTTER_BIN" build apk --release --split-per-abi --target-platform android-arm64
echo ""

APK_PATH="$FLUTTER_DIR/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
if [ ! -f "$APK_PATH" ]; then
    echo "=== Build Failed ===" >&2
    echo "未找到预期产物 $APK_PATH" >&2
    exit 1
fi

# ---------- Step 5: 出包后校验 APK 指纹 ----------
SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
APKSIGNER=""
if [ -d "$SDK_ROOT/build-tools" ]; then
    APKSIGNER=$(find "$SDK_ROOT/build-tools" -name apksigner -type f 2>/dev/null | sort -V | tail -1)
fi
if [ -z "$APKSIGNER" ]; then
    echo "ERROR: 找不到 apksigner（$SDK_ROOT/build-tools 下），无法校验 APK 签名" >&2
    exit 1
fi

APK_SHA256=$("$APKSIGNER" verify --print-certs "$APK_PATH" \
    | grep -m1 'SHA-256 digest' | sed 's/.*digest: *//' | tr -d ':' | tr 'A-Z' 'a-z')
echo "[5/5] APK 签名指纹: $APK_SHA256"
if [ "$APK_SHA256" != "$EXPECTED_SHA256" ]; then
    cat >&2 <<EOF
ERROR: APK 签名证书与发布证书不一致，这个包装不到已有设备上。

  实际: $APK_SHA256
  期望: $EXPECTED_SHA256
EOF
    exit 1
fi

echo ""
echo "=== Build Successful ==="
echo "APK:  $APK_PATH"
echo "Size: $(du -h "$APK_PATH" | cut -f1)"
echo "签名: $(echo "$APK_SHA256" | cut -c1-16)… 匹配发布证书"
echo ""
echo "Install: adb install -r \"$APK_PATH\""

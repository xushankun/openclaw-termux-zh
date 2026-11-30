import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import '../models/runtime_manifest.dart';

class BundledRuntimeService {
  BundledRuntimeService({AssetBundle? assetBundle})
      : _assetBundle = assetBundle ?? rootBundle;

  static const manifestAsset = 'assets/runtime/runtime-manifest.json';
  static const runtimeAssetDirectory = 'assets/runtime';

  /// 内置运行环境的探测结果缓存。
  ///
  /// 不再用 `const bool` 硬编码开关：那要求「改开关」和「放文件」必须严格
  /// 同步，任何一边漏了都会在启动时抛 `assets/runtime/runtime-manifest.json`
  /// 读取失败。改成探测 asset 是否真的在包里，缺了就自动回退到在线安装，
  /// 两条路径永远自洽。
  static bool? _hasBundledRuntimeCache;

  /// 当前 APK 是否真的带了离线运行环境。
  ///
  /// 以 `assets/runtime/runtime-manifest.json` 能否加载为准，而不是看配置。
  static Future<bool> hasBundledRuntime({AssetBundle? assetBundle}) async {
    final cached = _hasBundledRuntimeCache;
    if (cached != null) return cached;

    final bundle = assetBundle ?? rootBundle;
    var available = false;
    try {
      final raw = await bundle.loadString(manifestAsset);
      available = raw.trim().isNotEmpty;
    } catch (_) {
      // 轻量包里没有这个 asset，属于正常情况。
      available = false;
    }
    _hasBundledRuntimeCache = available;
    return available;
  }

  /// 仅供测试重置探测缓存。
  static void resetBundledRuntimeProbe() {
    _hasBundledRuntimeCache = null;
  }

  final AssetBundle _assetBundle;

  Future<RuntimeManifest> loadManifest() async {
    final raw = await _assetBundle.loadString(manifestAsset);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const RuntimeManifestException('manifest root must be an object');
    }
    return RuntimeManifest.fromJson(decoded);
  }

  String assetPathFor(RuntimeManifest manifest) =>
      '$runtimeAssetDirectory/${manifest.archive}';

  Future<String> sha256OfFile(File file) async {
    final sink = Sha256().newHashSink();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    final hash = await sink.hash();
    return hash.bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<void> verifyArchive(RuntimeManifest manifest, File archive) async {
    if (!archive.existsSync() || archive.lengthSync() <= 0) {
      throw const RuntimeManifestException(
          'runtime archive is missing or empty');
    }
    final actual = await sha256OfFile(archive);
    if (actual != manifest.archiveSha256) {
      throw RuntimeManifestException(
        'runtime archive SHA-256 mismatch: expected '
        '${manifest.archiveSha256}, actual $actual',
      );
    }
  }

  Future<bool> isUpgradeRequired(String filesDir) async {
    final current = File('$filesDir/runtime/current.json');
    if (!current.existsSync()) return false;
    final manifest = await loadManifest();
    final decoded = jsonDecode(await current.readAsString());
    if (decoded is! Map<String, dynamic>) return true;
    final installedRevision = decoded['runtimeRevision'];
    final installedArchitecture = decoded['architecture'];
    final installedArchiveSha256 = decoded['archiveSha256'];
    if (installedRevision is! int || installedArchitecture is! String) {
      return true;
    }
    return installedArchitecture != manifest.architecture ||
        installedRevision < manifest.runtimeRevision ||
        installedArchiveSha256 != manifest.archiveSha256;
  }
}

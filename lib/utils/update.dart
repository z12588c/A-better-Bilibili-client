import 'dart:io' show File, Platform;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

abstract final class Update {
  static const _updaterChannel = MethodChannel('com.example.piliplus/updater');

  static const _mirrorHosts = <String>[
    'gh-proxy.org',
    'gh-proxy.com',
    'hk.gh-proxy.org',
    '',
  ];

  static int _parseReleaseTime(Map<dynamic, dynamic> release) {
    final raw = (release['published_at'] ?? release['created_at'])?.toString();
    if (raw == null || raw.isEmpty) return 0;
    return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
  }

  static bool _hasApkAsset(Map<dynamic, dynamic> release) {
    final assets = release['assets'];
    if (assets is! List) return false;
    return assets.any(
      (a) =>
          a is Map &&
          (a['name']?.toString().toLowerCase().endsWith('.apk') ?? false),
    );
  }

  static bool _isAlreadyLatest(Map<dynamic, dynamic> data) {
    final assets = data['assets'];
    final assetNames = assets is List
        ? assets
            .whereType<Map>()
            .map((e) => e['name']?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final localHash = BuildConfig.commitHash.trim().toLowerCase();
    if (localHash.length >= 7 && localHash != 'n/a') {
      final shortHash = localHash.substring(0, 7);
      if (assetNames.any((n) => n.toLowerCase().contains('-$shortHash'))) {
        return true;
      }
      final target = data['target_commitish']?.toString().toLowerCase() ?? '';
      if (target.startsWith(shortHash)) {
        return true;
      }
    }

    int maxRemoteCode = 0;
    final codeReg = RegExp(r'\+(\d+)');
    for (final name in assetNames) {
      final isCurrentPlatform = Platform.isAndroid
          ? name.toLowerCase().endsWith('.apk')
          : true;
      if (!isCurrentPlatform) continue;
      final match = codeReg.firstMatch(name);
      if (match != null) {
        final code = int.tryParse(match.group(1)!) ?? 0;
        if (code > maxRemoteCode) {
          maxRemoteCode = code;
        }
      }
    }
    if (maxRemoteCode > 0) {
      return BuildConfig.versionCode >= maxRemoteCode;
    }

    final int latest = _parseReleaseTime(data) ~/ 1000;
    return latest == 0 || BuildConfig.buildTime + 1800 >= latest;
  }

  // 检查更新
  static Future<void> checkUpdate([bool isAuto = true]) async {
    if (kDebugMode) return;
    SmartDialog.dismiss();
    try {
      final res = await Request().get(
        Api.latestApp,
        options: Options(
          headers: {'user-agent': BrowserUa.mob},
          extra: {'account': const NoAccount()},
        ),
      );
      if (res.data is! List || (res.data as List).isEmpty) {
        if (!isAuto) {
          SmartDialog.showToast('检查更新失败，GitHub接口未返回数据，请检查网络');
        }
        return;
      }

      final releases = (res.data as List)
          .whereType<Map>()
          .where((e) => e['draft'] != true)
          .toList()
        ..sort((a, b) => _parseReleaseTime(b).compareTo(_parseReleaseTime(a)));

      if (releases.isEmpty) {
        if (!isAuto) {
          SmartDialog.showToast('已是最新版本');
        }
        return;
      }

      final Map data = Platform.isAndroid
          ? releases.firstWhere(_hasApkAsset, orElse: () => releases.first)
          : releases.first;

      if (_isAlreadyLatest(data)) {
        if (!isAuto) {
          SmartDialog.showToast('已是最新版本');
        }
      } else {
        SmartDialog.show(
          animationType: SmartAnimationType.centerFade_otherSlide,
          builder: (context) {
            final colorScheme = ColorScheme.of(context);
            Widget downloadBtn(String text, {String? ext}) => TextButton(
              onPressed: () => onDownload(data, ext: ext),
              child: Text(text),
            );
            return AlertDialog(
              title: const Text('🎉 发现新版本 '),
              content: SizedBox(
                height: 280,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${data['tag_name']}',
                        style: const TextStyle(fontSize: 20),
                      ),
                      const SizedBox(height: 8),
                      Text('${data['body'] ?? ''}'),
                      TextButton(
                        onPressed: () => PageUtils.launchURL(
                          '${Constants.sourceCodeUrl}/commits/main',
                        ),
                        child: Text(
                          '点此查看完整更新(即commit)内容',
                          style: TextStyle(color: colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                if (isAuto)
                  TextButton(
                    onPressed: () {
                      SmartDialog.dismiss();
                      GStorage.setting.put(SettingBoxKey.autoUpdate, false);
                    },
                    child: Text(
                      '不再提醒',
                      style: TextStyle(color: colorScheme.outline),
                    ),
                  ),
                TextButton(
                  onPressed: SmartDialog.dismiss,
                  child: Text(
                    '取消',
                    style: TextStyle(color: colorScheme.outline),
                  ),
                ),
                if (Platform.isAndroid)
                  FilledButton(
                    onPressed: () => onDownload(data),
                    child: const Text('应用内更新'),
                  )
                else if (Platform.isWindows) ...[
                  downloadBtn('zip', ext: 'zip'),
                  downloadBtn('exe', ext: 'exe'),
                ] else if (Platform.isLinux) ...[
                  downloadBtn('rpm', ext: 'rpm'),
                  downloadBtn('deb', ext: 'deb'),
                  downloadBtn('targz', ext: 'tar.gz'),
                ] else
                  downloadBtn('Github'),
              ],
            );
          },
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to check update: $e');
      if (!isAuto) {
        SmartDialog.showToast('检查更新失败，请检查网络连接');
      }
    }
  }

  static Map<String, dynamic>? _pickAsset(
    Map data,
    String plat, {
    String? ext,
  }) {
    final assets = data['assets'];
    if (assets is! List || assets.isEmpty) return null;
    for (final item in assets) {
      if (item is! Map) continue;
      final name = item['name']?.toString() ?? '';
      if (name.contains(plat) &&
          (ext == null || ext.isEmpty || name.endsWith(ext))) {
        return Map<String, dynamic>.from(item);
      }
    }
    if (Platform.isAndroid) {
      for (final item in assets) {
        if (item is! Map) continue;
        final name = item['name']?.toString().toLowerCase() ?? '';
        if (name.endsWith('.apk')) {
          return Map<String, dynamic>.from(item);
        }
      }
    }
    return null;
  }

  static String _formatMb(int bytes) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static Future<String> _installApk(String filePath) async {
    final res = await _updaterChannel.invokeMethod<String>(
      'installApk',
      {'path': filePath},
    );
    return res ?? 'failed';
  }

  static Future<void> _downloadAndInstallAndroid(
    Map<String, dynamic> asset,
  ) async {
    final rawUrl = asset['browser_download_url']?.toString() ?? '';
    final fileName = asset['name']?.toString() ?? 'piliplus_update.apk';
    if (rawUrl.isEmpty) {
      SmartDialog.showToast('未找到可用的安装包链接');
      return;
    }

    final tempDir = await getTemporaryDirectory();
    final savePath = '${tempDir.path}/$fileName';
    final cancelToken = CancelToken();
    final progress = ValueNotifier<double?>(null);
    final statusText = ValueNotifier<String>('正在连接下载节点...');
    final readyFilePath = ValueNotifier<String?>(null);
    final errorText = ValueNotifier<String?>(null);

    SmartDialog.show(
      backType: SmartBackType.block,
      clickMaskDismiss: false,
      builder: (context) {
        final colorScheme = ColorScheme.of(context);
        return AlertDialog(
          title: const Text('应用内更新'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                fileName,
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              ValueListenableBuilder<double?>(
                valueListenable: progress,
                builder: (_, val, _) => LinearProgressIndicator(value: val),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<String>(
                valueListenable: statusText,
                builder: (_, text, _) => Text(
                  text,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          actions: [
            ValueListenableBuilder<String?>(
              valueListenable: readyFilePath,
              builder: (_, path, _) {
                if (path != null) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: SmartDialog.dismiss,
                        child: Text(
                          '关闭',
                          style: TextStyle(color: colorScheme.outline),
                        ),
                      ),
                      FilledButton(
                        onPressed: () async {
                          try {
                            final res = await _installApk(path);
                            if (res == 'ok') {
                              SmartDialog.dismiss();
                            } else if (res == 'need_permission') {
                              SmartDialog.showToast(
                                '请允许「安装未知应用」权限后，再点立即安装',
                              );
                            }
                          } catch (e) {
                            SmartDialog.showToast('拉起安装失败: $e');
                          }
                        },
                        child: const Text('立即安装'),
                      ),
                    ],
                  );
                }
                return ValueListenableBuilder<String?>(
                  valueListenable: errorText,
                  builder: (_, err, _) {
                    if (err != null) {
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: SmartDialog.dismiss,
                            child: Text(
                              '关闭',
                              style: TextStyle(color: colorScheme.outline),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              SmartDialog.dismiss();
                              _downloadAndInstallAndroid(asset);
                            },
                            child: const Text('重试'),
                          ),
                        ],
                      );
                    }
                    return TextButton(
                      onPressed: () {
                        if (!cancelToken.isCancelled) {
                          cancelToken.cancel('user_cancelled');
                        }
                        SmartDialog.dismiss();
                      },
                      child: Text(
                        '取消下载',
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        );
      },
    );

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        followRedirects: true,
        headers: {'user-agent': BrowserUa.mob},
      ),
    );

    bool downloaded = false;
    try {
      for (int idx = 0; idx < _mirrorHosts.length; idx++) {
        if (cancelToken.isCancelled) return;
        final host = _mirrorHosts[idx];
        final url = host.isEmpty ? rawUrl : 'https' '://' '$host/$rawUrl';
        final label = host.isEmpty ? 'GitHub 直连' : '加速节点 ${idx + 1}';
        statusText.value = '正在通过 $label 下载...';
        progress.value = null;

        final file = File(savePath);
        if (file.existsSync()) {
          try {
            file.deleteSync();
          } catch (_) {}
        }

        try {
          await dio.download(
            url,
            savePath,
            cancelToken: cancelToken,
            onReceiveProgress: (received, total) {
              if (total > 0) {
                final p = (received / total).clamp(0.0, 1.0);
                progress.value = p;
                statusText.value =
                    '$label：${_formatMb(received)} / ${_formatMb(total)} (${(p * 100).toStringAsFixed(0)}%)';
              } else {
                statusText.value = '$label：已下载 ${_formatMb(received)}';
              }
            },
          );
          final downloadedFile = File(savePath);
          if (downloadedFile.existsSync() &&
              downloadedFile.lengthSync() > 1024 * 1024) {
            downloaded = true;
            break;
          }
        } on DioException catch (e) {
          if (e.type == DioExceptionType.cancel || cancelToken.isCancelled) {
            return;
          }
          if (kDebugMode) debugPrint('update mirror $label failed: $e');
        } catch (e) {
          if (kDebugMode) debugPrint('update mirror $label failed: $e');
        }
      }

      if (!downloaded) {
        progress.value = 0;
        statusText.value = '所有下载节点均失败，请检查网络或稍后重试';
        errorText.value = 'download_failed';
        return;
      }

      progress.value = 1.0;
      readyFilePath.value = savePath;
      statusText.value = '下载完成，正在拉起系统安装器...';

      final installRes = await _installApk(savePath);
      if (installRes == 'ok') {
        SmartDialog.dismiss();
      } else if (installRes == 'need_permission') {
        statusText.value = '请在系统设置中允许「安装未知应用」，返回后点击「立即安装」';
        SmartDialog.showToast('请先允许「安装未知应用」权限');
      } else {
        statusText.value = '下载已完成，请点击「立即安装」';
      }
    } catch (e) {
      if (!cancelToken.isCancelled) {
        statusText.value = '更新出错：$e';
        errorText.value = e.toString();
      }
    } finally {
      dio.close();
    }
  }

  // 下载适用于当前系统的安装包
  static Future<void> onDownload(Map data, {String? ext}) async {
    SmartDialog.dismiss();
    try {
      if (Platform.isAndroid) {
        final AndroidDeviceInfo androidInfo =
            await DeviceInfoPlugin().androidInfo;
        final abi = androidInfo.supportedAbis.isNotEmpty
            ? androidInfo.supportedAbis.first
            : 'arm64-v8a';
        final asset = _pickAsset(data, abi, ext: 'apk');
        if (asset != null) {
          await _downloadAndInstallAndroid(asset);
          return;
        }
        SmartDialog.showToast('当前版本未包含安卓安装包');
        return;
      }

      final asset = _pickAsset(data, Platform.operatingSystem, ext: ext);
      if (asset != null) {
        PageUtils.launchURL(asset['browser_download_url']);
        return;
      }
      throw UnsupportedError('platform not found: ${Platform.operatingSystem}');
    } catch (e) {
      if (kDebugMode) debugPrint('download error: $e');
      PageUtils.launchURL('${Constants.sourceCodeUrl}/releases/latest');
    }
  }
}

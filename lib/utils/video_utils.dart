import 'dart:async' show unawaited;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

(String userAgent, String? referer) playerHeaders(bool grpc) {
  if (grpc) return const (Constants.userAgentApp, null);
  return const (BrowserUa.pc, HttpString.baseUrl);
}

abstract final class VideoUtils {
  static CDNService cdnService = Pref.defaultCDNService;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static CDNService? _resolvedAutoCdn;
   static List<CDNService> _rankedAutoCdns = const [];
    static final Map<CDNService, int> _cdnFailureCount = {};
  static String? _lastAutoSpeedDesc;
  static DateTime? _lastAutoProbeAt;
  static Future<CDNService>? _autoProbeFuture;

  static CDNService? get resolvedAutoCdn => _resolvedAutoCdn;

    static CDNService get activeCdn => cdnService == CDNService.auto
      ? (_resolvedAutoCdn ?? CDNService.backupUrl)
      : cdnService;

  /// 获取当前线路加载失败时的候选回退线路列表（按测速排序 + 备用/基础/主流节点去重）
  static List<CDNService> getFallbackCdns({CDNService? exclude}) {
    final primary = exclude ?? activeCdn;
    final candidates = <CDNService>[
      if (cdnService == CDNService.auto) ..._rankedAutoCdns,
      CDNService.backupUrl,
      CDNService.baseUrl,
      CDNService.ali,
      CDNService.cos,
      CDNService.hw,
    ];
    final seen = <CDNService>{primary, CDNService.auto};
    return [
      for (final c in candidates)
        if (seen.add(c)) c,
    ];
  }

  /// 上报某条 CDN 线路加载失败：连续失败 2 次时自动将智能测速首选降级到次优节点
  static void reportCdnFailure(CDNService failedCdn) {
    if (cdnService != CDNService.auto) return;
    final count = (_cdnFailureCount[failedCdn] ?? 0) + 1;
    _cdnFailureCount[failedCdn] = count;
    if (failedCdn == _resolvedAutoCdn && count >= 2) {
      CDNService? next;
      for (final c in _rankedAutoCdns) {
        if (c != failedCdn && (_cdnFailureCount[c] ?? 0) < 2) {
          next = c;
          break;
        }
      }
      _resolvedAutoCdn = next ?? CDNService.backupUrl;
      _lastAutoSpeedDesc = null;
    }
  }

  static String get currentCdnDesc {
    if (cdnService == CDNService.auto) {
      if (_resolvedAutoCdn != null) {
        final speed = _lastAutoSpeedDesc != null ? ' · $_lastAutoSpeedDesc' : '';
        return '自动选取最佳URL（当前：${_resolvedAutoCdn!.desc}$speed）';
      }
      return '自动选取最佳URL（待测速，暂用备用URL）';
    }
    return cdnService.desc;
  }

  static const List<CDNService> _autoProbeCandidates = [
    CDNService.backupUrl,
    CDNService.ali,
    CDNService.cos,
    CDNService.hw,
    CDNService.tf_hw,
    CDNService.tf_tx,
    CDNService.alib,
    CDNService.cosb,
    CDNService.hwb,
  ];

  static Future<CDNService> probeBestCdn({
    Iterable<String>? sampleUrls,
    bool force = false,
  }) {
    if (!force &&
        _resolvedAutoCdn != null &&
        _lastAutoProbeAt != null &&
        DateTime.now().difference(_lastAutoProbeAt!) <
            const Duration(minutes: 30)) {
      return Future.value(_resolvedAutoCdn!);
    }
    if (_autoProbeFuture != null) {
      return _autoProbeFuture!;
    }
    final future = _runAutoProbe(sampleUrls: sampleUrls);
    _autoProbeFuture = future;
    future.whenComplete(() {
      if (identical(_autoProbeFuture, future)) {
        _autoProbeFuture = null;
      }
    });
    return future;
  }

  static Future<CDNService> _runAutoProbe({
    Iterable<String>? sampleUrls,
  }) async {
    List<String> urls = sampleUrls?.where((e) => e.isNotEmpty).toList() ?? [];
    if (urls.isEmpty) {
      try {
        final result = await VideoHttp.videoUrl(
          cid: 196018899,
          bvid: 'BV1fK4y1t7hj',
          qn: VideoQuality.high1080.code,
          tryLook: false,
          videoType: VideoType.ugc,
        );
        urls = result.dataOrNull?.dash?.video?.first.playUrls.toList() ?? [];
      } catch (_) {}
    }
    if (urls.isEmpty) {
      _resolvedAutoCdn ??= CDNService.backupUrl;
      return _resolvedAutoCdn!;
    }

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        headers: {
          'user-agent': BrowserUa.pc,
          'referer': HttpString.baseUrl,
        },
      ),
    );

    try {
      final results = await Future.wait(
        _autoProbeCandidates.map((candidate) async {
          try {
            final url = getCdnUrl(urls, defaultCDNService: candidate);
            final start = DateTime.now().microsecondsSinceEpoch;
            final res = await dio.get<List<int>>(
              url,
              options: Options(
                responseType: ResponseType.bytes,
                headers: const {'Range': 'bytes=0-524287'},
                validateStatus: (code) =>
                    code != null && code >= 200 && code < 300,
              ),
            );
             final contentType =
                res.headers.value(Headers.contentTypeHeader)?.toLowerCase() ??
                '';
            if (contentType.contains('text/html') ||
                contentType.contains('text/plain') ||
                contentType.contains('application/json')) {
              return null;
            }
            final bytes = res.data?.length ?? 0;
            final elapsedUs = DateTime.now().microsecondsSinceEpoch - start;
            if (bytes < 4096 || elapsedUs <= 0) return null;
            return (candidate, bytes / elapsedUs);
          } catch (_) {
            return null;
          }
        }),
      );

      final valid = results.whereType<(CDNService, double)>().toList()
        ..sort((a, b) => b.$2.compareTo(a.$2));
      _rankedAutoCdns = valid.map((e) => e.$1).toList();
      _cdnFailureCount.clear();
      final CDNService best =
          valid.isNotEmpty ? valid.first.$1 : CDNService.backupUrl;
      final double bestSpeed = valid.isNotEmpty ? valid.first.$2 : -1;
      _resolvedAutoCdn = best;
      _lastAutoProbeAt = DateTime.now();
      _lastAutoSpeedDesc =
          bestSpeed > 0 ? '${bestSpeed.toStringAsPrecision(3)}MB/s' : null;
      return best;
    } finally {
      dio.close(force: true);
    }
  }

  static const _proxyTf = 'proxy-tf-all-ws.bilivideo.com';

  static final _mirrorRegex = RegExp(
    r'^https?://(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[^/]+)\.(?:bilivideo|akamaized)\.(?:com|net)/upgcxcode',
  );

  static final _mCdnTfRegex = RegExp(
    r'^https?://(?:(?:(?:\d{1,3}\.){3}\d{1,3}|[^/]+\.mcdn\.bilivideo\.(?:com|cn|net))(?:\:\d{1,5})?/v\d/resource)',
  );

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    defaultCDNService ??= cdnService;

    if (defaultCDNService == CDNService.auto) {
      if (_resolvedAutoCdn == null ||
          _lastAutoProbeAt == null ||
          DateTime.now().difference(_lastAutoProbeAt!) >
              const Duration(minutes: 30)) {
        unawaited(probeBestCdn(sampleUrls: urls));
      }
      defaultCDNService = _resolvedAutoCdn ?? CDNService.backupUrl;
    }

    if (defaultCDNService == CDNService.baseUrl) {
      return urls.first;
    }

    if (defaultCDNService == CDNService.akamai &&
        !(isAudio && disableAudioCDN)) {
      // Akamai URLs have their own signature (e.g. hdnts). Replacing another
      // CDN's host preserves the wrong signature and results in HTTP 403.
      // Keep the API-provided URL intact, including its encoded query string.
      return urls.firstWhere(
        (url) => Uri.tryParse(url)?.host == CDNService.akamai.host,
        orElse: () => urls.first,
      );
    }

    String? mcdnTf;
    String? mcdnUpgcxcode;

    String last = '';
    for (final url in urls) {
      last = url;
      if (_mirrorRegex.hasMatch(url)) {
        final uri = Uri.parse(url);
        if (uri.queryParameters['os'] == 'mcdn') {
          // upos-sz-mirrorcoso1.bilivideo.com os=mcdn
          mcdnUpgcxcode = url;
        } else {
          if (defaultCDNService == CDNService.backupUrl ||
              (isAudio && disableAudioCDN)) {
            return url;
          }
          return uri.replace(host: defaultCDNService.host).toString();
        }
      }

      if (_mCdnTfRegex.hasMatch(url)) {
        mcdnTf = url;
        continue;
      }

      // upos-\w*-302.* & bcache & mcdn host but upgcxcode path
      if (url.contains('/upgcxcode/')) {
        mcdnUpgcxcode = url;
        continue;
      }

      // may be deprecated
      if (url.contains('szbdyd.com')) {
        final uri = Uri.parse(url);
        final hostname =
            uri.queryParameters['xy_usource'] ?? defaultCDNService.host;
        return uri
            .replace(scheme: 'https', host: hostname, port: 443)
            .toString();
      }

      if (kDebugMode) {
        debugPrint('unknown cdn type: $url');
      }
    }

    return mcdnUpgcxcode == null
        ? mcdnTf == null
              ? last
              : Uri(
                  scheme: 'https',
                  host: _proxyTf,
                  queryParameters: {'url': mcdnTf},
                ).toString()
        : Uri.parse(mcdnUpgcxcode)
              .replace(host: defaultCDNService.host ?? CDNService.ali.host)
              .toString();
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      return acceptQuality.findTargetMedia((e) => e, preferQuality);
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).quality.code;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.first,
    );

    final targetDecode = VideoUtils.selectCodec(
      targetFormat.codecs!,
      preferCodecs,
    );

    final targetQaVideoList = videoList
        .where((e) => e.id == targetQuality)
        .toList();

    final targetVideo = targetQaVideoList.firstWhere(
      (e) => targetDecode.codes.any(e.codecs!.startsWith),
      orElse: () => targetQaVideoList.first,
    );

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}

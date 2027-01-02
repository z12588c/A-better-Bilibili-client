
import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/data.dart';
import 'package:PiliPlus/models_new/search/search_rcmd/data.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_progress_store.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 双槽位播放器池中的单个槽位：前台播放 1 个，后台预热解码下一条 1 个。
class _StoryPlayerSlot {
  _StoryPlayerSlot({
    required this.slotId,
    required this.player,
    required this.videoController,
  });

  final int slotId;
  final Player player;
  final VideoController videoController;

  int? boundIndex;
  String? boundBvid;
  bool isPreloaded = false;
  bool hasError = false;
  final List<StreamSubscription<dynamic>> subs = [];

  void resetBinding() {
    boundIndex = null;
    boundBvid = null;
    isPreloaded = false;
    hasError = false;
  }

  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    subs.clear();
    player.dispose();
  }
}

/// 独立竖屏刷视频模块控制器（双播放器预热秒切 + 观看历史心跳上报 + 屏蔽过滤 + 分屏评论）。
class StoryFeedController extends GetxController {
  // 刷视频专属设置持久化键名（带独立前缀，与原设置完全隔离）
  static const _kAutoNext = 'storyFeed_autoNext';
  static const _kDefaultSpeed = 'storyFeed_defaultSpeed';
  static const _kLongPressSpeed = 'storyFeed_longPressSpeed';
  static const _kFitMode = 'storyFeed_fitMode';
  static const _kBgMode = 'storyFeed_bgMode';
  static const _kMaxQuality = 'storyFeed_maxQuality';
  static const _kCleanMode = 'storyFeed_cleanMode';
  static const _kMuted = 'storyFeed_muted';
  static const _kShowDanmaku = 'storyFeed_showDanmaku';
  static const _kBlockedMids = 'storyFeed_blockedMids';
  static const _kDataSaver = 'storyFeed_dataSaver';
  static const _kFocusKeywords = 'storyFeed_focusKeywords';
  static const _kExcludeKeywords = 'storyFeed_excludeKeywords';

  final PageController pageController = PageController();

  final RxList<StoryFeedItem> items = <StoryFeedItem>[].obs;
  final RxInt currentIndex = 0.obs;
  final RxBool isLoadingFeed = false.obs;
  final RxBool isLoadingMore = false.obs;
  final RxnString feedError = RxnString();

  // 双槽位播放器池
  final List<_StoryPlayerSlot> _slots = <_StoryPlayerSlot>[];
  int _activeSlotId = 0;

  final Rxn<VideoController> videoController = Rxn<VideoController>();
  final RxBool isPlaying = false.obs;
  final RxBool isBuffering = true.obs;
  final RxBool isLongPressSpeed = false.obs;
  final Rx<Duration> position = Duration.zero.obs;
  final Rx<Duration> duration = Duration.zero.obs;
  final RxnString playError = RxnString();

  // 分屏评论面板开关（观看不中断）
  final RxBool showSplitComments = false.obs;
  final RxnInt currentCid = RxnInt();

  // 刷视频专属设置（可实时调整并持久化）
  late final RxBool autoNext = RxBool(
    GStorage.setting.get(_kAutoNext, defaultValue: true) as bool,
  );
  late final RxDouble defaultSpeed = RxDouble(
    (GStorage.setting.get(_kDefaultSpeed, defaultValue: 1.0) as num).toDouble(),
  );
  late final RxDouble longPressSpeed = RxDouble(
    (GStorage.setting.get(_kLongPressSpeed, defaultValue: 2.0) as num)
        .toDouble(),
  );
  // 0: 智能适配（竖屏铺满、横屏完整）  1: 全部铺满  2: 完整显示
  late final RxInt fitMode = RxInt(
    GStorage.setting.get(_kFitMode, defaultValue: 0) as int,
  );
  // 0: 纯黑背景  1: 呼吸动态光晕
  late final RxInt bgMode = RxInt(
    GStorage.setting.get(_kBgMode, defaultValue: 0) as int,
  );
  // 64: 720P  80: 1080P  120: 跟随最高画质
  late final RxInt maxQuality = RxInt(
    GStorage.setting.get(_kMaxQuality, defaultValue: 80) as int,
  );
  late final RxBool cleanMode = RxBool(
    GStorage.setting.get(_kCleanMode, defaultValue: false) as bool,
  );
  late final RxBool isMuted = RxBool(
    GStorage.setting.get(_kMuted, defaultValue: false) as bool,
  );
  late final RxBool showDanmaku = RxBool(
    GStorage.setting.get(_kShowDanmaku, defaultValue: true) as bool,
  );
  late final RxBool dataSaver = RxBool(
    GStorage.setting.get(_kDataSaver, defaultValue: false) as bool,
  );

  // 本地屏蔽的 UP 主 mid 集合
  late final RxSet<int> blockedMids = RxSet<int>(
    ((GStorage.setting.get(_kBlockedMids, defaultValue: <dynamic>[]) as List?) ??
            const <dynamic>[])
        .whereType<num>()
        .map((e) => e.toInt()).toSet(),
  );

  // 定向刷视频关键词 & 排除关键词
  late final RxList<String> focusKeywords = RxList<String>(
    ((GStorage.setting.get(_kFocusKeywords, defaultValue: <dynamic>[]) as List?) ??
            const <dynamic>[])
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList(),
  );
  late final RxList<String> excludeKeywords = RxList<String>(
    ((GStorage.setting.get(_kExcludeKeywords, defaultValue: <dynamic>[]) as List?) ??
            const <dynamic>[])
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList(),
  );

  // 推荐关键词（融合关联联想词、视频标签、搜索历史、搜索发现与热搜）
  final RxList<String> recommendedKeywords = <String>[].obs;
  final RxBool isLoadingKeywords = false.obs;
  final Map<String, int> _keywordPages = <String, int>{};
  final List<String> _harvestedTags = <String>[];
  int _keywordCursor = 0;

  // 触发单条互动按钮局部刷新
  final RxInt interactionVersion = 0.obs;

  final Set<String> _seenBvids = <String>{};
  final Map<String, Future<bool>> _resolvingMap = <String, Future<bool>>{};

  // 全局拖动缩略图预览缓存（遵循设置中的 Pref.showSeekPreview）
  final Map<String, ui.Image?> previewCache = <String, ui.Image?>{};
  final Map<String, LoadingState<VideoShotData>> _videoShotMap =
      <String, LoadingState<VideoShotData>>{};
  final RxInt previewVersion = 0.obs;

  VideoShotData? getVideoShotData(String bvid) {
    final state = _videoShotMap[bvid];
    if (state case Success(:final response)) {
      return response;
    }
    return null;
  }

  Future<void> ensureVideoShot(StoryFeedItem item) async {
    if (!Pref.showSeekPreview) return;
    if (_videoShotMap.containsKey(item.bvid)) return;
    _videoShotMap[item.bvid] = LoadingState.loading();
    try {
      final cid = item.cid ?? await SearchHttp.ab2c(aid: item.aid, bvid: item.bvid);
      if (cid == null) {
        _videoShotMap.remove(item.bvid);
        return;
      }
      item.cid = cid;
      final res = await VideoHttp.videoshot(bvid: item.bvid, cid: cid);
      _videoShotMap[item.bvid] = res;
      if (res is Success<VideoShotData>) {
        previewVersion.value++;
      }
    } catch (_) {
      _videoShotMap.remove(item.bvid);
    }
  }

  StoryFeedItem? _lastPlayingItem;
  int _freshIdx = 0;
  int _playEpoch = 0;
  int _preloadEpoch = 0;
  int _autoRetryCount = 0;
  Timer? _stallTimer;
  bool _isDisposed = false;
  bool _pausedForRoute = false;
  bool _pausedForBackground = false;

  _StoryPlayerSlot? get _activeSlot =>
      _slots.isEmpty ? null : _slots[_activeSlotId];

  _StoryPlayerSlot? get _standbySlot =>
      _slots.length < 2 ? null : _slots[1 - _activeSlotId];

  Player? get _player => _activeSlot?.player;

  StoryFeedItem? get currentItem {
    final idx = currentIndex.value;
    if (idx >= 0 && idx < items.length) return items[idx];
    return null;
  }

  @override
  void onInit() {
    super.onInit();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _initPlayerPool();
    await loadInitialFeed();
  }

  Future<_StoryPlayerSlot?> _createSlot(int slotId) async {
    final opt = <String, String>{
      // 刷视频场景优先使用 audio 同步 + vo 丢帧，避免双播放器争抢渲染帧导致硬件卡顿
      'video-sync': 'audio',
      'framedrop': 'vo',
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
      if (Platform.isAndroid) 'vd-lavc-threads': '4',
      'cache': 'yes',
      'demuxer-max-bytes': '8MiB',
      'demuxer-max-back-bytes': '2MiB',
      'demuxer-readahead-secs': '6',
      'hr-seek': 'no',
    };

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );
    if (_isDisposed) {
      await player.dispose();
      return null;
    }

    final hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;
    final vc = await VideoController.create(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: hwdec != null,
        androidAttachSurfaceAfterVideoParameters: false,
        hwdec: hwdec,
      ),
    );
    if (_isDisposed) {
      await player.dispose();
      return null;
    }

    if (Platform.isAndroid) {
      player.setProperty('force-window', 'no');
    }

    player.setMediaHeader(
      userAgent: BrowserUa.pc,
      referer: HttpString.baseUrl,
    );
    player.setProperty('mute', isMuted.value ? 'yes' : 'no');

    final slot = _StoryPlayerSlot(
      slotId: slotId,
      player: player,
      videoController: vc,
    );
    _attachSlotListeners(slot);
    return slot;
  }

  Future<void> _initPlayerPool() async {
     final slot = await _createSlot(0);
    if (_isDisposed) {
      slot?.dispose();
      return;
    }
    if (slot != null) {
      _slots.add(slot);
      _activeSlotId = 0;
      videoController.value = slot.videoController;
    }
  }

  void _attachSlotListeners(_StoryPlayerSlot slot) {
    final stream = slot.player.stream;
    slot.subs.addAll([
      stream.playing.listen((playing) {
        if (slot.slotId != _activeSlotId) return;
        isPlaying.value = playing;
        if (playing) {
          if (playError.value != null) {
            playError.value = null;
          }
          WakelockPlus.enable();
        } else {
          WakelockPlus.disable();
        }
      }),
      stream.buffering.listen((buffering) {
        if (slot.slotId != _activeSlotId) return;
        isBuffering.value = buffering;
      }),
      stream.position.listen((pos) {
        if (slot.slotId != _activeSlotId) return;
        position.value = pos;
        if (slot.boundBvid != null) {
          VideoProgressStore.set(
            slot.boundBvid,
            pos,
            totalDuration: duration.value,
          );
        }
        if (pos > Duration.zero) {
          if (playError.value != null) {
            playError.value = null;
          }
          if (isPlaying.value) {
            _cancelStallWatchdog();
          }
        }
      }),
      stream.duration.listen((dur) {
        if (slot.slotId != _activeSlotId) return;
        duration.value = dur;
      }),
      stream.completed.listen((completed) {
        if (slot.slotId != _activeSlotId || !completed || _isDisposed) return;
        _onVideoCompleted();
      }),
      stream.error.listen((err) {
        if (err.isEmpty) return;
        final isFatal =
            err.startsWith('Failed to open') ||
            err.startsWith('Can not open external file') ||
            err.startsWith('Failed to recognize file format') ||
            err.contains('HTTP error') ||
            err.contains('403 Forbidden') ||
            err.contains('Connection timed out') ||
            err.contains('Could not open');
        if (!isFatal) return;

        if (slot.slotId != _activeSlotId) {
          slot
            ..hasError = true
            ..isPreloaded = false;
          return;
        }
        if (isPlaying.value || position.value > Duration.zero) {
          return;
        }
        _cancelStallWatchdog();
        final cur = currentItem;
        if (cur != null && _autoRetryCount < 2 && !_isDisposed) {
          unawaited(
            playIndex(
              currentIndex.value,
              forceReloadStream: true,
              skipStandby: true,
              useFallbackCdn: true,
              isAutoRetry: true,
            ),
          );
          return;
        }
        isBuffering.value = false;
        playError.value = '视频加载失败，点击重试或上滑切换下一条';
      }),
    ]);
  }

  void _onVideoCompleted() {
    final cur = currentItem;
    if (cur != null) {
      VideoProgressStore.clear(cur.bvid);
      unawaited(_reportWatchHistory(cur, progressSec: cur.duration));
    }
    if (autoNext.value && currentIndex.value + 1 < items.length) {
      pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _player?.seek(Duration.zero);
      _player?.play();
    }
  }

  /// 上报 B 站观看历史记录（使用 heartBeat 接口携带 bvid + cid + 播放秒数，确保写入历史记录）
  Future<void> _reportWatchHistory(
    StoryFeedItem item, {
    int? progressSec,
  }) async {
    if (!Accounts.heartbeat.isLogin) return;
    try {
      final cid = item.cid ?? await SearchHttp.ab2c(aid: item.aid, bvid: item.bvid);
      if (cid == null) return;
      item.cid = cid;
      final prog = (progressSec ?? position.value.inSeconds).clamp(0, 1 << 30);
      await VideoHttp.heartBeat(
        aid: item.aid,
        bvid: item.bvid,
        cid: cid,
        progress: prog,
        videoType: VideoType.ugc,
      );
    } catch (_) {}
  }

  /// 首次加载或刷新视频流
  Future<void> loadInitialFeed({bool refresh = false}) async {
    if (isLoadingFeed.value) return;
    isLoadingFeed.value = true;
    feedError.value = null;

    if (refresh) {
      if (_lastPlayingItem != null) {
        unawaited(_reportWatchHistory(_lastPlayingItem!));
        _lastPlayingItem = null;
      }
      for (final slot in _slots) {
        await slot.player.pause();
        slot
          ..boundIndex = null
          ..boundBvid = null
          ..isPreloaded = false;
      }
      _seenBvids.clear();
      _resolvingMap.clear();
      _keywordPages.clear();
      _keywordCursor = 0;
      items.clear();
      currentIndex.value = 0;
      _freshIdx++;
    }

    final fetched = await _fetchBatch();
    isLoadingFeed.value = false;

    if (fetched.isEmpty) {
      feedError.value = focusKeywords.isNotEmpty
          ? '未找到符合当前关键词的视频，可调整关键词或排除词后重试'
          : '暂时没有拉取到可播放的推荐视频，请下拉或点击重试';
      return;
    }

    items.addAll(fetched);
    if (refresh && pageController.hasClients) {
      pageController.jumpToPage(0);
    }
    await playIndex(0);
  }

  /// 上滑接近底部时自动加载更多
  Future<void> loadMoreFeed() async {
    if (isLoadingMore.value || isLoadingFeed.value) return;
    isLoadingMore.value = true;
    final fetched = await _fetchBatch();
    isLoadingMore.value = false;
    if (fetched.isNotEmpty) {
      items.addAll(fetched);
      _schedulePreload(currentIndex.value + 1);
    }
  }

  bool _matchesExcludeKeywords(String title, String ownerName, [String? tag]) {
    if (excludeKeywords.isEmpty) return false;
    final combined = '$title $ownerName ${tag ?? ''}'.toLowerCase();
    for (final ex in excludeKeywords) {
      final lower = ex.toLowerCase();
      if (lower.isNotEmpty && combined.contains(lower)) {
        return true;
      }
    }
    return false;
  }

  void _harvestVideoTags(String? rawTag) {
    if (rawTag == null || rawTag.trim().isEmpty) return;
    final existing = _harvestedTags.map((e) => e.toLowerCase()).toSet();
    for (final part in rawTag.split(RegExp(r'[,，/]'))) {
      final t = part.trim();
      if (t.length < 2 || t.length > 14) continue;
      if (existing.add(t.toLowerCase())) {
        _harvestedTags.insert(0, t);
        if (_harvestedTags.length > 40) {
          _harvestedTags.removeLast();
        }
      }
    }
  }

  /// 刷新刷视频推荐关键词（关联联想词 + 已刷视频标签 + 搜索历史 + 搜索发现 + 热搜）。
  Future<void> refreshRecommendedKeywords({
    List<String>? seedKeywords,
    List<String>? excludeList,
  }) async {
    if (isLoadingKeywords.value) return;
    isLoadingKeywords.value = true;
    try {
      final seeds = seedKeywords ?? focusKeywords.toList();
      final excluded = <String>{
        ...seeds.map((e) => e.toLowerCase()),
        ...(excludeList ?? excludeKeywords).map((e) => e.toLowerCase()),
      };
      final candidates = <String>[];
      final seen = <String>{};

      void addWord(String? raw) {
        final w = raw?.trim() ?? '';
        if (w.isEmpty || w.length > 18) return;
        final lower = w.toLowerCase();
        if (excluded.contains(lower) || !seen.add(lower)) return;
        candidates.add(w);
      }

      // 1. 基于当前已选关键词获取 B 站搜索联想词
      final activeSeeds = seeds.take(2).toList();
      if (activeSeeds.isNotEmpty) {
        final suggestList = await Future.wait(
          activeSeeds.map((kw) => SearchHttp.searchSuggest(term: kw)),
        );
        for (final res in suggestList) {
          if (res case Success(:final response)) {
            for (final item in response.tag ?? const []) {
              addWord(item.term);
            }
          }
        }
      }

      // 2. 近期拉取视频的相关标签
      for (final t in _harvestedTags.take(12)) {
        addWord(t);
      }

      // 3. 本地搜索历史
      final history =
          (GStorage.historyWord.get('cacheList') as List?) ?? const [];
      for (final h in history.take(8)) {
        final raw = h?.toString().trim() ?? '';
        if (raw.isNotEmpty && !raw.contains(' -')) {
          addWord(raw);
        }
      }

      // 4. B 站搜索发现 + 热门榜单
      final extra = await Future.wait<LoadingState<SearchRcmdData>>([
        SearchHttp.searchRecommend(),
        SearchHttp.searchTrending(limit: 10),
      ]);
      for (final res in extra) {
        if (res case Success<SearchRcmdData>(:final response)) {
          for (final item in response.list ?? const []) {
            addWord(item.showName.isNotEmpty ? item.showName : item.keyword);
          }
        }
      }

      recommendedKeywords.assignAll(candidates.take(24));
    } catch (_) {
    } finally {
      isLoadingKeywords.value = false;
    }
  }

  /// 应用刷视频关键词 & 排除词配置，并立即刷新视频流。
  Future<void> applyKeywordConfig({
    required List<String> focus,
    required List<String> exclude,
  }) async {
    focusKeywords.assignAll(focus);
    excludeKeywords.assignAll(exclude);
    await GStorage.setting.put(_kFocusKeywords, focus);
    await GStorage.setting.put(_kExcludeKeywords, exclude);
    unawaited(refreshRecommendedKeywords(seedKeywords: focus, excludeList: exclude));
    await loadInitialFeed(refresh: true);
    if (focus.isNotEmpty) {
      SmartDialog.showToast('已围绕「${focus.take(2).join('、')}${focus.length > 2 ? '等' : ''}」定向刷视频');
    } else if (exclude.isNotEmpty) {
      SmartDialog.showToast('已更新排除词条并刷新视频流');
    } else {
      SmartDialog.showToast('已恢复默认推荐刷视频');
    }
  }

  Future<List<StoryFeedItem>> _fetchBatch() async {
    final result = <StoryFeedItem>[];

    bool shouldKeep(StoryFeedItem? item, [String? rawTag]) {
      if (item == null) return false;
      if (item.ownerMid != null && blockedMids.contains(item.ownerMid)) {
        return false;
      }
      if (_matchesExcludeKeywords(item.title, item.ownerName, rawTag)) {
        return false;
      }
      return _seenBvids.add(item.bvid);
    }

    // 若用户选定了定向关键词，则围绕这些关键词并发检索并交叉混排
    if (focusKeywords.isNotEmpty) {
      final kwList = focusKeywords.toList();
      final batchCount = kwList.length < 3 ? kwList.length : 3;
      final selected = <String>[];
      for (var i = 0; i < batchCount; i++) {
        selected.add(kwList[(_keywordCursor + i) % kwList.length]);
      }
      _keywordCursor = (_keywordCursor + batchCount) % kwList.length;

      final responses = await Future.wait(
        selected.map((kw) {
          final nextPage = (_keywordPages[kw] ?? 0) + 1;
          _keywordPages[kw] = nextPage;
          return SearchHttp.searchByType<SearchVideoData>(
            searchType: SearchType.video,
            keyword: kw,
            page: nextPage,
            order: 'totalrank',
            onSuccess: (_) {},
          );
        }),
      );

      final buckets = <List<StoryFeedItem>>[];
      for (var i = 0; i < responses.length; i++) {
        final kw = selected[i];
        final res = responses[i];
        final bucket = <StoryFeedItem>[];
        if (res case Success<SearchVideoData>(:final response)) {
          for (final raw in response.list ?? const <SearchVideoItemModel>[]) {
            _harvestVideoTags(raw.tag);
            final item = StoryFeedItem.fromSearchVideo(
              raw,
              matchedKeyword: kw,
            );
            if (shouldKeep(item, raw.tag)) {
              bucket.add(item!);
            }
          }
        }
        if (bucket.isNotEmpty) {
          buckets.add(bucket);
        }
      }

      // 多关键词交叉混排，避免连续十几条全是同一个词
      final maxLen = buckets.fold<int>(
        0,
        (m, b) => b.length > m ? b.length : m,
      );
      for (var idx = 0; idx < maxLen; idx++) {
        for (final b in buckets) {
          if (idx < b.length) {
            result.add(b[idx]);
          }
        }
      }
      return result;
    }

    final appRes = await VideoHttp.rcmdVideoListApp(freshIdx: _freshIdx++);
    if (appRes case Success(:final response)) {
      for (final raw in response) {
        final item = StoryFeedItem.fromAppRcmd(raw);
        if (shouldKeep(item)) {
          result.add(item!);
        }
      }
    }

    if (result.isEmpty) {
      final webRes = await VideoHttp.rcmdVideoList(
        ps: 12,
        freshIdx: _freshIdx++,
      );
      if (webRes case Success(:final response)) {
        for (final raw in response) {
          final item = StoryFeedItem.fromWebRcmd(raw);
          if (shouldKeep(item)) {
            result.add(item!);
          }
        }
      }
    }

    return result;
  }

  void onPageChanged(int index) {
    if (index == currentIndex.value) return;
    // 离开上一条视频前保存全局共享进度并上报历史记录
    if (_lastPlayingItem != null) {
      VideoProgressStore.set(
        _lastPlayingItem!.bvid,
        position.value,
        totalDuration: duration.value,
      );
      unawaited(
        _reportWatchHistory(
          _lastPlayingItem!,
          progressSec: position.value.inSeconds,
        ),
      );
    }
    currentIndex.value = index;
    playIndex(index);

    if (items.length - index <= 4) {
      loadMoreFeed();
    }
  }

  void _cancelStallWatchdog() {
    _stallTimer?.cancel();
    _stallTimer = null;
  }

  void _startStallWatchdog(
    int epoch,
    StoryFeedItem item,
    Duration startPos, {
    required bool fromStandby,
  }) {
    _cancelStallWatchdog();
    final timeout = fromStandby
        ? const Duration(milliseconds: 2800)
        : const Duration(seconds: 6);
    _stallTimer = Timer(timeout, () {
      if (_isDisposed ||
          epoch != _playEpoch ||
          _pausedForRoute ||
          _pausedForBackground) {
        return;
      }
      final progressed =
          (position.value - startPos).abs() >= const Duration(milliseconds: 200);
      if (isPlaying.value && !isBuffering.value && progressed) {
        return;
      }
      if (fromStandby) {
        unawaited(
          playIndex(
            currentIndex.value,
            forceReloadStream: false,
            skipStandby: true,
            isAutoRetry: true,
          ),
        );
        return;
      }
      if (_autoRetryCount < 2) {
        unawaited(
          playIndex(
            currentIndex.value,
            forceReloadStream: true,
            skipStandby: true,
            useFallbackCdn: true,
            isAutoRetry: true,
          ),
        );
        return;
      }
      isBuffering.value = false;
      playError.value = '视频加载超时，点击重试或上滑切换下一条';
    });
  }

  Future<void> playIndex(
    int index, {
    bool forceReloadStream = false,
    bool skipStandby = false,
    bool useFallbackCdn = false,
    bool isAutoRetry = false,
  }) async {
    if (_isDisposed || index < 0 || index >= items.length || _slots.isEmpty) {
      return;
    }
    _cancelStallWatchdog();
    _preloadEpoch++;
    if (isAutoRetry) {
      _autoRetryCount++;
    } else {
      _autoRetryCount = 0;
    }

    final epoch = ++_playEpoch;
    final item = items[index];
    _lastPlayingItem = item;

    if (forceReloadStream) {
      item.videoUrl = null;
      item.audioUrl = null;
      for (final slot in _slots) {
        if (slot.boundBvid == item.bvid) {
          slot.resetBinding();
        }
      }
    }

    final savedPos = forceReloadStream
        ? Duration.zero
        : (VideoProgressStore.get(item.bvid) ?? Duration.zero);

    playError.value = null;
    isPlaying.value = false;
    currentCid.value = item.cid;
    position.value = savedPos;
    duration.value = Duration(seconds: item.duration);

    unawaited(_syncRelation(item));

    final standby = _standbySlot;
    if (!forceReloadStream &&
        !skipStandby &&
        standby != null &&
        standby.isPreloaded &&
        !standby.hasError &&
        standby.boundBvid == item.bvid) {
      final oldSlot = _activeSlot;
      if (oldSlot != null) {
        oldSlot.player.setProperty('demuxer-readahead-secs', '0');
        oldSlot.player.setProperty('demuxer-max-bytes', '1MiB');
        await oldSlot.player.stop();
        oldSlot.resetBinding();
      }
      if (epoch != _playEpoch || _isDisposed) return;

      _activeSlotId = standby.slotId;
      videoController.value = standby.videoController;
      isPlaying.value = standby.player.state.playing;
      isBuffering.value = !standby.player.state.playing;

      _applyActiveBuffer(standby.player);
      standby.player.setProperty('mute', isMuted.value ? 'yes' : 'no');
      if (savedPos > Duration.zero &&
          (standby.player.state.position - savedPos).abs() >
              const Duration(seconds: 2)) {
        await standby.player.seek(savedPos);
      }
      await standby.player.setRate(defaultSpeed.value);
      await standby.player.play();
      if (epoch != _playEpoch || _isDisposed) return;

      _startStallWatchdog(epoch, item, savedPos, fromStandby: true);
      unawaited(_reportWatchHistory(item, progressSec: savedPos.inSeconds > 0 ? savedPos.inSeconds : 1));
      _schedulePreload(index + 1);
      return;
    }

    isBuffering.value = true;
    if (standby != null && (standby.boundBvid != null || standby.isPreloaded)) {
      standby.player.setProperty('demuxer-readahead-secs', '0');
      await standby.player.stop();
      standby.resetBinding();
    }
    final active = _activeSlot!;
        active.player.setProperty('demuxer-readahead-secs', '0');
    await active.player.stop();
    active.resetBinding();
    if (epoch != _playEpoch || _isDisposed) return;

    final ok = await _resolveStream(item, useFallbackCdn: useFallbackCdn);
    if (epoch != _playEpoch || _isDisposed) return;

    if (!ok || !item.hasResolvedStream) {
      isBuffering.value = false;
      playError.value = '视频流解析失败，点击重试或上滑切换下一条';
      return;
    }

    active
      ..boundIndex = index
      ..boundBvid = item.bvid
      ..isPreloaded = true
      ..hasError = false;

    final mediaUri = _buildMediaUri(item.videoUrl!, item.audioUrl);
    _applyActiveBuffer(active.player);
    active.player.setProperty('mute', isMuted.value ? 'yes' : 'no');
    await active.player.open(
      Media(mediaUri, start: savedPos > Duration.zero ? savedPos : null),
      play: true,
    );
    if (epoch != _playEpoch || _isDisposed) return;

    await active.player.setRate(defaultSpeed.value);
    _startStallWatchdog(epoch, item, savedPos, fromStandby: false);
    unawaited(_reportWatchHistory(item, progressSec: savedPos.inSeconds > 0 ? savedPos.inSeconds : 1));

    _schedulePreload(index + 1);
  }

  void _applyActiveBuffer(Player player) {
    if (dataSaver.value) {
      player.setProperty('demuxer-readahead-secs', '4');
      player.setProperty('demuxer-max-bytes', '4MiB');
    } else {
      player.setProperty('demuxer-readahead-secs', '6');
      player.setProperty('demuxer-max-bytes', '8MiB');
    }
  }

  void _schedulePreload(int nextIndex) {
    if (_isDisposed || nextIndex < 0 || nextIndex >= items.length) return;
    final preloadToken = ++_preloadEpoch;

    // 省流模式下完全关闭后台预加载，只加载当前正在看的视频
    if (dataSaver.value) {
      return;
    }

    // 延迟 800ms 再预加载下一条：快速连滑跳过不喜欢的视频时不触发下载，避免浪费流量
    Future.delayed(const Duration(milliseconds: 800), () {
      if (preloadToken != _preloadEpoch || _isDisposed || dataSaver.value) {
        return;
      }
      unawaited(_preloadIntoStandby(nextIndex, preloadToken));
    });
  }

  Future<void> _preloadIntoStandby(int targetIndex, int token) async {
    if (_isDisposed || dataSaver.value) return;
    if (targetIndex < 0 || targetIndex >= items.length) return;
    if (token != _preloadEpoch) return;

    final item = items[targetIndex];
    unawaited(_syncRelation(item));
    await _resolveStream(item);
  }

  Future<bool> _resolveStream(
    StoryFeedItem item, {
    bool useFallbackCdn = false,
  }) {
    if (item.hasResolvedStream && !useFallbackCdn) return Future.value(true);
    return _resolvingMap.putIfAbsent(item.bvid, () async {
      try {
        item.cid ??= await SearchHttp.ab2c(aid: item.aid, bvid: item.bvid);
        final cid = item.cid;
        if (cid == null) return false;
        if (currentItem?.bvid == item.bvid) {
          currentCid.value = cid;
        }

        final targetQn = dataSaver.value
            ? 64
            : (maxQuality.value >= 120
                ? Pref.defaultVideoQa
                : maxQuality.value);

        final res = await VideoHttp.videoUrl(
          avid: item.aid,
          bvid: item.bvid,
          cid: cid,
          qn: targetQn,
          tryLook: !Accounts.main.isLogin,
          videoType: VideoType.ugc,
        );

        if (res case Success(:final response)) {
        return _extractPlayUrls(item, response, useFallbackCdn: useFallbackCdn);
        }
        return false;
      } finally {
        _resolvingMap.remove(item.bvid);
      }
    });
  }

  bool _extractPlayUrls(
    StoryFeedItem item,
    PlayUrlModel data, {
    bool useFallbackCdn = false,
  }) {
    CDNService? overrideCdn;
    if (useFallbackCdn) {
      final fallbacks = VideoUtils.getFallbackCdns();
      if (fallbacks.isNotEmpty) {
        final idx = (_autoRetryCount - 1).clamp(0, fallbacks.length - 1);
        overrideCdn = fallbacks[idx];
      } else {
        overrideCdn = CDNService.baseUrl;
      }
    }
    final dashVideos = data.dash?.video;
    if (dashVideos != null && dashVideos.isNotEmpty) {
      final capQn = dataSaver.value ? 64 : maxQuality.value;
      final preferred = dashVideos.firstWhere(
        (v) => v.id <= capQn && (v.baseUrl?.isNotEmpty ?? false),
        orElse: () => dashVideos.first,
      );
      final videoCandidates = <String>[
        if (preferred.baseUrl != null && preferred.baseUrl!.isNotEmpty)
          preferred.baseUrl!,
        ...?preferred.backupUrl,
      ];
      if (videoCandidates.isEmpty) return false;

      item.videoUrl = VideoUtils.getCdnUrl(videoCandidates, defaultCDNService: overrideCdn);
      if (preferred.width != null &&
          preferred.height != null &&
          preferred.height! > preferred.width!) {
        item.isVertical = true;
      }

      final dashAudios = data.dash?.audio;
      if (dashAudios != null && dashAudios.isNotEmpty) {
        final audio = dashAudios.first;
        final audioCandidates = <String>[
          if (audio.baseUrl != null && audio.baseUrl!.isNotEmpty)
            audio.baseUrl!,
          ...?audio.backupUrl,
        ];
        if (audioCandidates.isNotEmpty) {
          item.audioUrl = VideoUtils.getCdnUrl(
            audioCandidates,
            isAudio: true,
            defaultCDNService: overrideCdn,
          );
        }
      }
      return true;
    }

    final durls = data.durl;
    if (durls != null && durls.isNotEmpty) {
      final first = durls.first;
      final candidates = <String>[
        if (first.url != null && first.url!.isNotEmpty) first.url!,
        ...?first.backupUrl,
      ];
      if (candidates.isNotEmpty) {
        item.videoUrl = VideoUtils.getCdnUrl(candidates, defaultCDNService: overrideCdn);
        return true;
      }
    }

    return false;
  }

  String _buildMediaUri(String videoUrl, String? audioUrl) {
    if (audioUrl == null || audioUrl.isEmpty) {
      return videoUrl;
    }
    return 'edl://!no_chapters;'
        '%${videoUrl.length}%$videoUrl;'
        '!new_stream;!no_chapters;'
        '%${audioUrl.length}%$audioUrl';
  }

  Future<void> _syncRelation(StoryFeedItem item) async {
    if (item.relationLoaded) return;
    item.relationLoaded = true;

    if (item.ownerFace == null || item.ownerFace!.isEmpty) {
      final introRes = await VideoHttp.videoIntro(bvid: item.bvid);
      if (introRes case Success(:final response)) {
        item
          ..ownerFace = response.owner?.face ?? item.ownerFace
          ..cid ??= response.cid
          ..likeCount = response.stat?.like ?? item.likeCount
          ..favCount = response.stat?.favorite ?? item.favCount
          ..viewCount = response.stat?.view ?? item.viewCount
          ..replyCount = response.stat?.reply ?? item.replyCount;
        interactionVersion.value++;
      }
    }

    if (!Accounts.main.isLogin) return;
    final res = await VideoHttp.videoRelation(bvid: item.bvid);
    if (res case Success(:final response)) {
      item
        ..isLiked = response.like ?? false
        ..isCoined = (response.coin ?? 0) > 0
        ..isFaved = response.favorite ?? false
        ..isFollowed = response.attention ?? item.isFollowed;
      interactionVersion.value++;
    }
  }

  // ===== 屏蔽 / 不感兴趣 =====

  Future<void> dislikeItem(StoryFeedItem item) async {
    feedBack();
    // 尝试 B 站推荐流不感兴趣接口；未拿到 app key 时兜底点踩接口
    final res = await VideoHttp.feedDislike(
      goto: 'av',
      id: item.aid,
      reasonId: 1,
    );
    if (!res.isSuccess && Accounts.main.isLogin) {
      await VideoHttp.dislikeVideo(bvid: item.bvid, type: false);
    }
    _removeItemAndAdvance(item.bvid);
    SmartDialog.showToast('已标记不感兴趣，将减少此类推荐');
  }

  Future<void> blockAuthor(StoryFeedItem item) async {
    final mid = item.ownerMid;
    if (mid == null) {
      await dislikeItem(item);
      return;
    }
    feedBack();
    blockedMids.add(mid);
    GStorage.setting.put(_kBlockedMids, blockedMids.toList());

    unawaited(
      VideoHttp.feedDislike(goto: 'av', id: item.aid, reasonId: 1),
    );
    _removeAuthorAndAdvance(mid);
    SmartDialog.showToast('已屏蔽 UP 主「${item.ownerName}」');
  }

  void clearBlockedAuthors() {
    blockedMids.clear();
    GStorage.setting.put(_kBlockedMids, <int>[]);
    SmartDialog.showToast('已清空刷视频屏蔽名单');
  }

  void _removeItemAndAdvance(String bvid) {
    final removeIdx = items.indexWhere((e) => e.bvid == bvid);
    if (removeIdx == -1) return;
    items.removeAt(removeIdx);
    _reconcileAfterRemove(removeIdx);
  }

  void _removeAuthorAndAdvance(int mid) {
    final curIdx = currentIndex.value;
    items.removeWhere((e) => e.ownerMid == mid);
    _reconcileAfterRemove(curIdx);
  }

  void _reconcileAfterRemove(int fallbackIdx) {
    for (final slot in _slots) {
      slot
        ..boundIndex = null
        ..boundBvid = null
        ..isPreloaded = false;
    }
    if (items.isEmpty) {
      unawaited(loadInitialFeed(refresh: true));
      return;
    }
    final nextIdx = fallbackIdx.clamp(0, items.length - 1);
    currentIndex.value = nextIdx;
    if (pageController.hasClients) {
      pageController.jumpToPage(nextIdx);
    }
    unawaited(playIndex(nextIdx));
    if (items.length - nextIdx <= 4) {
      unawaited(loadMoreFeed());
    }
  }

  // ===== 分屏评论开关 =====

  void toggleSplitComments() {
    feedBack();
    showSplitComments.value = !showSplitComments.value;
  }

  void closeSplitComments() {
    if (showSplitComments.value) {
      showSplitComments.value = false;
    }
  }

  // ===== 刷视频专属设置调整 =====

  void setAutoNext(bool value) {
    autoNext.value = value;
    GStorage.setting.put(_kAutoNext, value);
  }

  void toggleAutoNext() {
    setAutoNext(!autoNext.value);
    SmartDialog.showToast(autoNext.value ? '已开启：播完自动下一条' : '已切换：单集循环播放');
  }

  Future<void> setDefaultSpeed(double speed) async {
    defaultSpeed.value = speed;
    GStorage.setting.put(_kDefaultSpeed, speed);
    if (!isLongPressSpeed.value) {
      await _player?.setRate(speed);
    }
  }

  void setLongPressSpeed(double speed) {
    longPressSpeed.value = speed;
    GStorage.setting.put(_kLongPressSpeed, speed);
  }

  void setFitMode(int mode) {
    fitMode.value = mode;
    GStorage.setting.put(_kFitMode, mode);
  }

  void setBgMode(int mode) {
    bgMode.value = mode;
    GStorage.setting.put(_kBgMode, mode);
  }

  Future<void> setMaxQuality(int qn) async {
    if (maxQuality.value == qn) return;
    maxQuality.value = qn;
    GStorage.setting.put(_kMaxQuality, qn);
    for (final item in items) {
      item.videoUrl = null;
      item.audioUrl = null;
    }
    for (final slot in _slots) {
      slot
        ..boundIndex = null
        ..boundBvid = null
        ..isPreloaded = false;
    }
    await playIndex(currentIndex.value, forceReloadStream: true);
  }

  void setCleanMode(bool value) {
    cleanMode.value = value;
    GStorage.setting.put(_kCleanMode, value);
  }

  void setMuted(bool value) {
    isMuted.value = value;
    GStorage.setting.put(_kMuted, value);
    _player?.setProperty('mute', value ? 'yes' : 'no');
  }

  void setShowDanmaku(bool value) {
    showDanmaku.value = value;
    GStorage.setting.put(_kShowDanmaku, value);
  }

  void toggleDanmaku() {
    setShowDanmaku(!showDanmaku.value);
    SmartDialog.showToast(showDanmaku.value ? '已开启弹幕' : '已关闭弹幕');
  }

  BoxFit resolveBoxFit(StoryFeedItem item) {
    return switch (fitMode.value) {
      1 => BoxFit.cover,
      2 => BoxFit.contain,
      _ => item.isVertical ? BoxFit.cover : BoxFit.contain,
    };
  }

  // ===== 播放控制 =====

  Future<void> togglePlayPause() async {
    if (_player == null) return;
    if (isPlaying.value) {
      _cancelStallWatchdog();
      await _player!.pause();
    } else {
      await _player!.play();
    }
  }

  Future<void> seekTo(Duration target) async {
    await _player?.seek(target);
    position.value = target;
    final cur = currentItem;
    if (cur != null) {
      VideoProgressStore.set(
        cur.bvid,
        target,
        totalDuration: duration.value,
      );
    }
  }

  Future<void> startLongPressSpeed() async {
    if (_player == null) return;
    feedBack();
    isLongPressSpeed.value = true;
    await _player!.setRate(longPressSpeed.value);
  }

  Future<void> endLongPressSpeed() async {
    if (_player == null) return;
    isLongPressSpeed.value = false;
    await _player!.setRate(defaultSpeed.value);
  }

  void nextVideo() {
    if (currentIndex.value + 1 < items.length && pageController.hasClients) {
      pageController.nextPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void prevVideo() {
    if (currentIndex.value > 0 && pageController.hasClients) {
      pageController.previousPage(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // ===== 互动操作 =====

  Future<void> toggleLike(StoryFeedItem item, {bool onlyLike = false}) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    if (onlyLike && item.isLiked) return;
    feedBack();
    final cancel = item.isLiked;
    final res = await VideoHttp.likeVideo(bvid: item.bvid, type: !cancel);
    if (res.isSuccess) {
      item.isLiked = !cancel;
      item.likeCount = (item.likeCount + (cancel ? -1 : 1)).clamp(0, 1 << 30);
      interactionVersion.value++;
      SmartDialog.showToast(cancel ? '已取消点赞' : '点赞成功');
    } else {
      res.toast();
    }
  }

  Future<void> coinOne(StoryFeedItem item) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    if (item.isCoined) {
      SmartDialog.showToast('已投过币啦');
      return;
    }
    feedBack();
    final res = await VideoHttp.coinVideo(bvid: item.bvid, multiply: 1);
    if (res.isSuccess) {
      item.isCoined = true;
      interactionVersion.value++;
      SmartDialog.showToast('投币成功');
    } else {
      res.toast();
    }
  }

  Future<void> tripleAction(StoryFeedItem item) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    feedBack();
    final res = await VideoHttp.ugcTriple(bvid: item.bvid);
    if (res case Success(:final response)) {
      if (response.like == true && !item.isLiked) {
        item.isLiked = true;
        item.likeCount++;
      }
      if (response.coin == true) item.isCoined = true;
      if (response.fav == true && !item.isFaved) {
        item.isFaved = true;
        item.favCount++;
      }
      interactionVersion.value++;
      SmartDialog.showToast('三连成功');
    } else {
      res.toast();
    }
  }

  Future<LoadingState<FavFolderData>> fetchFavFolders(StoryFeedItem item) {
    return FavHttp.videoInFolder(
      mid: Accounts.main.mid,
      rid: item.aid,
      type: 2,
    );
  }

  Future<void> quickToggleFav(StoryFeedItem item) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    feedBack();
    if (item.isFaved) {
      SmartDialog.showLoading(msg: '请求中');
      final res = await FavHttp.unfavAll(rid: item.aid, type: 2);
      SmartDialog.dismiss();
      if (res.isSuccess) {
        item.isFaved = false;
        item.favCount = (item.favCount - 1).clamp(0, 1 << 30);
        interactionVersion.value++;
        SmartDialog.showToast('已取消收藏');
      } else {
        res.toast();
      }
      return;
    }

    SmartDialog.showLoading(msg: '请求中');
    final folderRes = await fetchFavFolders(item);
    if (folderRes case Success(:final response)) {
      final list = response.list;
      if (list == null || list.isEmpty) {
        SmartDialog.dismiss();
        SmartDialog.showToast('未获取到收藏夹');
        return;
      }
      final quickId = Pref.quickFavId;
      final target = quickId != null
          ? list.firstWhere((e) => e.id == quickId, orElse: () => list.first)
          : list.first;
      final res = await FavHttp.favVideo(
        resources: '${item.aid}:2',
        addIds: target.id.toString(),
      );
      SmartDialog.dismiss();
      if (res.isSuccess) {
        item.isFaved = true;
        item.favCount++;
        interactionVersion.value++;
        SmartDialog.showToast('已收藏至「${target.title}」');
      } else {
        res.toast();
      }
    } else {
      SmartDialog.dismiss();
      folderRes.toast();
    }
  }

  Future<bool> submitFavFolders(
    StoryFeedItem item, {
    required List<int> addIds,
    required List<int> delIds,
    required bool hasAnyFaved,
  }) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return false;
    }
    if (addIds.isEmpty && delIds.isEmpty) {
      return true;
    }
    feedBack();
    SmartDialog.showLoading(msg: '请求中');
    final res = await FavHttp.favVideo(
      resources: '${item.aid}:2',
      addIds: addIds.join(','),
      delIds: delIds.join(','),
    );
    SmartDialog.dismiss();
    if (res.isSuccess) {
      if (item.isFaved != hasAnyFaved) {
        item.isFaved = hasAnyFaved;
        item.favCount =
            (item.favCount + (hasAnyFaved ? 1 : -1)).clamp(0, 1 << 30);
      }
      interactionVersion.value++;
      SmartDialog.showToast(hasAnyFaved ? '收藏成功' : '已取消收藏');
      return true;
    } else {
      res.toast();
      return false;
    }
  }

  Future<void> toggleWatchLater(StoryFeedItem item) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    feedBack();
    final willRemove = item.isWatchLater;
    final res = await (willRemove
        ? UserHttp.toViewDel(aids: item.aid)
        : UserHttp.toViewLater(bvid: item.bvid));
    if (res.isSuccess) {
      item.isWatchLater = !willRemove;
      interactionVersion.value++;
    }
  }

  Future<void> toggleFollow(StoryFeedItem item) async {
    final mid = item.ownerMid;
    if (mid == null) return;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    feedBack();
    final willFollow = !item.isFollowed;
    final res = await VideoHttp.relationMod(
      mid: mid,
      act: willFollow ? 1 : 2,
      reSrc: 11,
    );
    if (res.isSuccess) {
      item.isFollowed = willFollow;
      interactionVersion.value++;
      SmartDialog.showToast(willFollow ? '已关注 ${item.ownerName}' : '已取消关注');
    } else {
      res.toast();
    }
  }

  Future<void> openFullVideoPage(StoryFeedItem item) async {
    await _pauseForSubRoute();
    final cid = item.cid ?? await SearchHttp.ab2c(aid: item.aid, bvid: item.bvid);
    if (cid == null) {
      SmartDialog.showToast('未获取到视频分P信息');
      return;
    }
    PageUtils.toVideoPage(
      aid: item.aid,
      bvid: item.bvid,
      cid: cid,
      cover: item.cover,
      title: item.title,
      progress: (VideoProgressStore.get(item.bvid) ?? position.value).inMilliseconds,
      isVertical: item.isVertical,
    );
  }

  Future<void> openMemberSpace(StoryFeedItem item) async {
    final mid = item.ownerMid;
    if (mid == null) return;
    await _pauseForSubRoute();
    Get.toNamed('/member?mid=$mid');
  }

  void shareVideo(StoryFeedItem item) {
    ShareUtils.shareText('${item.title}\nhttps://www.bilibili.com/video/${item.bvid}');
  }

  Future<void> _pauseForSubRoute() async {
    if (isPlaying.value) {
      _pausedForRoute = true;
      await _player?.pause();
    }
  }

  Future<void> setDataSaver(bool value) async {
    dataSaver.value = value;
    GStorage.setting.put(_kDataSaver, value);
    final active = _activeSlot;
    if (active != null) {
      _applyActiveBuffer(active.player);
    }
    if (value) {
      _preloadEpoch++;
      final standby = _standbySlot;
      if (standby != null) {
        standby.player.setProperty('demuxer-readahead-secs', '0');
        await standby.player.stop();
        standby
          ..boundIndex = null
          ..boundBvid = null
          ..isPreloaded = false;
      }
    }
  }

  /// App 切到后台时立即停掉后台预加载并切断前台继续缓冲，彻底杜绝后台偷跑流量
  Future<void> onAppLifecycleChanged(AppLifecycleState state) async {
    if (_isDisposed) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _preloadEpoch++;
      final active = _activeSlot;
      if (active != null) {
        _pausedForBackground = isPlaying.value;
        active.player.setProperty('demuxer-readahead-secs', '0');
        await active.player.pause();
      }
      final standby = _standbySlot;
      if (standby != null) {
        standby.player.setProperty('demuxer-readahead-secs', '0');
        await standby.player.stop();
        standby
          ..boundIndex = null
          ..boundBvid = null
          ..isPreloaded = false;
      }
    } else if (state == AppLifecycleState.resumed) {
      final active = _activeSlot;
      if (active != null) {
        _applyActiveBuffer(active.player);
        if (_pausedForBackground && !_pausedForRoute) {
          _pausedForBackground = false;
          await active.player.play();
        }
      }
    }
  }

  Future<void> resumeAfterSubRoute() async {
    if (_pausedForRoute && !_isDisposed) {
      _pausedForRoute = false;
      await _player?.play();
    }
  }

  @override
  void onClose() {
    if (_lastPlayingItem != null) {
      VideoProgressStore.set(
        _lastPlayingItem!.bvid,
        position.value,
        totalDuration: duration.value,
      );
      unawaited(
        _reportWatchHistory(
          _lastPlayingItem!,
          progressSec: position.value.inSeconds,
        ),
      );
    }
    for (final img in previewCache.values) {
      img?.dispose();
    }
    previewCache.clear();
    _videoShotMap.clear();
    _cancelStallWatchdog();
    _isDisposed = true;
    WakelockPlus.disable();
    videoController.value = null;
    for (final slot in _slots) {
      slot.dispose();
    }
    _slots.clear();
    pageController.dispose();
    super.onClose();
  }
}

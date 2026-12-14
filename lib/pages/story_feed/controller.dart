import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/main_reply/view.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 独立竖屏刷视频模块控制器。
/// 自持单实例 [Player] 与 [VideoController]，不占用也不干扰原视频详情页的 PlPlayerController。
class StoryFeedController extends GetxController {
  // 刷视频专属设置持久化键名（带独立前缀，与原设置完全隔离）
  static const _kAutoNext = 'storyFeed_autoNext';
  static const _kDefaultSpeed = 'storyFeed_defaultSpeed';
  static const _kLongPressSpeed = 'storyFeed_longPressSpeed';
  static const _kFitMode = 'storyFeed_fitMode';
  static const _kMaxQuality = 'storyFeed_maxQuality';
  static const _kCleanMode = 'storyFeed_cleanMode';
  static const _kMuted = 'storyFeed_muted';

  final PageController pageController = PageController();

  final RxList<StoryFeedItem> items = <StoryFeedItem>[].obs;
  final RxInt currentIndex = 0.obs;
  final RxBool isLoadingFeed = false.obs;
  final RxBool isLoadingMore = false.obs;
  final RxnString feedError = RxnString();

  // 播放器状态
  Player? _player;
  final Rxn<VideoController> videoController = Rxn<VideoController>();
  final RxBool isPlaying = false.obs;
  final RxBool isBuffering = true.obs;
  final RxBool isLongPressSpeed = false.obs;
  final Rx<Duration> position = Duration.zero.obs;
  final Rx<Duration> duration = Duration.zero.obs;
  final RxnString playError = RxnString();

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

  // 触发单条互动按钮局部刷新
  final RxInt interactionVersion = 0.obs;

  final List<StreamSubscription<dynamic>> _subs = [];
  final Set<String> _seenBvids = <String>{};

  int _freshIdx = 0;
  int _playEpoch = 0;
  bool _isDisposed = false;
  bool _pausedForRoute = false;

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
    await _initPlayer();
    await loadInitialFeed();
  }

  Future<void> _initPlayer() async {
    final opt = <String, String>{
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );
    if (_isDisposed) {
      await player.dispose();
      return;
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
      return;
    }

    if (Platform.isAndroid) {
      player.setProperty('force-window', 'no');
    }

    player.setMediaHeader(
      userAgent: BrowserUa.pc,
      referer: HttpString.baseUrl,
    );
    player.setProperty('mute', isMuted.value ? 'yes' : 'no');

    _player = player;
    videoController.value = vc;

    final stream = player.stream;
    _subs.addAll([
      stream.playing.listen((playing) {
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
        isBuffering.value = buffering;
      }),
      stream.position.listen((pos) {
        position.value = pos;
        if (pos > Duration.zero && playError.value != null) {
          playError.value = null;
        }
      }),
      stream.duration.listen((dur) {
        duration.value = dur;
      }),
      stream.completed.listen((completed) {
        if (!completed || _isDisposed) return;
        _onVideoCompleted();
      }),
      stream.error.listen((err) {
        // 仅在确实未播放且属于致命流打开失败时才报错；
        // 忽略 FFmpeg/解码器非致命警告（如 missing picture in access unit），不打断正常播放。
        if (err.isEmpty || isPlaying.value || position.value > Duration.zero) {
          return;
        }
        final isFatal =
            err.startsWith('Failed to open') ||
            err.startsWith('Can not open external file') ||
            err.startsWith('Failed to recognize file format');
        if (isFatal) {
          playError.value = '视频加载失败，点击重试或上滑切换下一条';
        }
      }),
    ]);
  }

  void _onVideoCompleted() {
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

  /// 首次加载或刷新视频流
  Future<void> loadInitialFeed({bool refresh = false}) async {
    if (isLoadingFeed.value) return;
    isLoadingFeed.value = true;
    feedError.value = null;

    if (refresh) {
      await _player?.pause();
      _seenBvids.clear();
      items.clear();
      currentIndex.value = 0;
      _freshIdx++;
    }

    final fetched = await _fetchBatch();
    isLoadingFeed.value = false;

    if (fetched.isEmpty) {
      feedError.value = '暂时没有拉取到可播放的推荐视频，请下拉或点击重试';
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
    }
  }

  Future<List<StoryFeedItem>> _fetchBatch() async {
    final result = <StoryFeedItem>[];

    // 优先使用 App 端推荐流（更丰富且包含竖屏内容）
    final appRes = await VideoHttp.rcmdVideoListApp(freshIdx: _freshIdx++);
    if (appRes case Success(:final response)) {
      for (final raw in response) {
        final item = StoryFeedItem.fromAppRcmd(raw);
        if (item != null && _seenBvids.add(item.bvid)) {
          result.add(item);
        }
      }
    }

    // 若 App 端返回为空或受限，则自动回退到 Web 端推荐流
    if (result.isEmpty) {
      final webRes = await VideoHttp.rcmdVideoList(
        ps: 12,
        freshIdx: _freshIdx++,
      );
      if (webRes case Success(:final response)) {
        for (final raw in response) {
          final item = StoryFeedItem.fromWebRcmd(raw);
          if (item != null && _seenBvids.add(item.bvid)) {
            result.add(item);
          }
        }
      }
    }

    return result;
  }

  void onPageChanged(int index) {
    if (index == currentIndex.value) return;
    currentIndex.value = index;
    playIndex(index);

    if (items.length - index <= 3) {
      loadMoreFeed();
    }
  }

  Future<void> playIndex(int index, {bool forceReloadStream = false}) async {
    if (_isDisposed || index < 0 || index >= items.length) return;
    final epoch = ++_playEpoch;
    final item = items[index];

    if (forceReloadStream) {
      item.videoUrl = null;
      item.audioUrl = null;
    }

    playError.value = null;
    isBuffering.value = true;
    position.value = Duration.zero;
    duration.value = Duration(seconds: item.duration);

    await _player?.pause();
    if (epoch != _playEpoch || _isDisposed) return;

    // 并行同步互动关系与解析视频流
    unawaited(_syncRelation(item));

    final ok = await _resolveStream(item);
    if (epoch != _playEpoch || _isDisposed) return;

    if (!ok || !item.hasResolvedStream) {
      isBuffering.value = false;
      playError.value = '视频流解析失败，点击重试或上滑切换下一条';
      return;
    }

    final mediaUri = _buildMediaUri(item.videoUrl!, item.audioUrl);
    await _player?.open(Media(mediaUri), play: true);
    if (epoch != _playEpoch || _isDisposed) return;

    // 应用刷视频专属默认倍速与静音状态
    await _player?.setRate(defaultSpeed.value);
    _player?.setProperty('mute', isMuted.value ? 'yes' : 'no');

    // 预解析下一条视频的流地址以提升切换流畅度
    if (index + 1 < items.length) {
      unawaited(_resolveStream(items[index + 1]));
    }

    // 触发历史记录上报（仅在登录时）
    if (Accounts.heartbeat.isLogin) {
      unawaited(VideoHttp.historyReport(aid: item.aid, type: 3));
    }
  }

  Future<bool> _resolveStream(StoryFeedItem item) async {
    if (item.hasResolvedStream) return true;

    item.cid ??= await SearchHttp.ab2c(aid: item.aid, bvid: item.bvid);
    final cid = item.cid;
    if (cid == null) return false;

    final targetQn = maxQuality.value >= 120
        ? Pref.defaultVideoQa
        : maxQuality.value;

    final res = await VideoHttp.videoUrl(
      avid: item.aid,
      bvid: item.bvid,
      cid: cid,
      qn: targetQn,
      tryLook: !Accounts.main.isLogin,
      videoType: VideoType.ugc,
    );

    if (res case Success(:final response)) {
      return _extractPlayUrls(item, response);
    }
    return false;
  }

  bool _extractPlayUrls(StoryFeedItem item, PlayUrlModel data) {
    final dashVideos = data.dash?.video;
    if (dashVideos != null && dashVideos.isNotEmpty) {
      final capQn = maxQuality.value;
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

      item.videoUrl = VideoUtils.getCdnUrl(videoCandidates);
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
        item.videoUrl = VideoUtils.getCdnUrl(candidates);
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

    // 补充 UP 主头像与实时点赞/评论数（App 推荐流默认不带头像）
    if (item.ownerFace == null || item.ownerFace!.isEmpty) {
      final introRes = await VideoHttp.videoIntro(bvid: item.bvid);
      if (introRes case Success(:final response)) {
        item
          ..ownerFace = response.owner?.face ?? item.ownerFace
          ..cid ??= response.cid
          ..likeCount = response.stat?.like ?? item.likeCount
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

  Future<void> setMaxQuality(int qn) async {
    if (maxQuality.value == qn) return;
    maxQuality.value = qn;
    GStorage.setting.put(_kMaxQuality, qn);
    for (final item in items) {
      item.videoUrl = null;
      item.audioUrl = null;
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
      await _player!.pause();
    } else {
      await _player!.play();
    }
  }

  Future<void> seekTo(Duration target) async {
    await _player?.seek(target);
    position.value = target;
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
      if (response.fav == true) item.isFaved = true;
      interactionVersion.value++;
      SmartDialog.showToast('三连成功');
    } else {
      res.toast();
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

  Future<void> openComments(StoryFeedItem item) async {
    await _pauseForSubRoute();
    MainReplyPage.toMainReplyPage(oid: item.aid, replyType: 1);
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
      progress: position.value.inMilliseconds,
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

  Future<void> resumeAfterSubRoute() async {
    if (_pausedForRoute && !_isDisposed) {
      _pausedForRoute = false;
      await _player?.play();
    }
  }

  @override
  void onClose() {
    _isDisposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    WakelockPlus.disable();
    final player = _player;
    _player = null;
    videoController.value = null;
    player?.dispose();
    pageController.dispose();
    super.onClose();
  }
}

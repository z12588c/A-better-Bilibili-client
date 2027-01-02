
import 'dart:ui';

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/liquid_glass.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/pages/story_feed/controller.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/pages/story_feed/widgets/story_danmaku_overlay.dart';
import 'package:PiliPlus/pages/story_feed/widgets/story_split_reply_panel.dart';
import 'package:PiliPlus/pages/story_feed/widgets/story_video_overlay.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/simple_video_texture.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 独立竖屏刷视频页面（双播放器秒开 + 纯黑/呼吸背景 + 历史记录 + 屏蔽 + 分屏评论）。
/// 路由：`/storyFeed`，不修改任何原有页面逻辑。
class StoryFeedPage extends StatefulWidget {
  const StoryFeedPage({super.key});

  @override
  State<StoryFeedPage> createState() => _StoryFeedPageState();
}

class _StoryFeedPageState extends State<StoryFeedPage>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  late final StoryFeedController _controller;
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _videoStageKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = Get.put(StoryFeedController());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.onAppLifecycleChanged(state);
  }

  @override
  void didPopNext() {
    super.didPopNext();
    _controller.resumeAfterSubRoute();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    Get.delete<StoryFeedController>();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _controller.nextVideo();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _controller.prevVideo();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      _controller.togglePlayPause();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _controller.showSplitComments.value) {
      _controller.closeSplitComments();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlass.isEnabled
          ? Colors.transparent
          : const Color(0xFF1A1A1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _StorySettingsSheet(controller: _controller),
    );
  }

  void _openKeywordSheet() {
    _controller.refreshRecommendedKeywords();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlass.isEnabled
          ? Colors.transparent
          : const Color(0xFF1A1A1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _StoryKeywordSheet(controller: _controller),
    );
  }

  Widget _buildVideoStage(double topPadding) {
    return Stack(
      children: [
        // 主体竖向滑动视频流
        Obx(() {
          if (_controller.isLoadingFeed.value && _controller.items.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.white),
            );
          }

          if (_controller.items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _controller.feedError.value ?? '暂无视频',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () =>
                          _controller.loadInitialFeed(refresh: true),
                      icon: const Icon(Icons.refresh),
                      label: const Text('重新加载'),
                    ),
                  ],
                ),
              ),
            );
          }

          return PageView.builder(
            controller: _controller.pageController,
            scrollDirection: Axis.vertical,
            itemCount: _controller.items.length,
            onPageChanged: _controller.onPageChanged,
            itemBuilder: (context, index) {
              final item = _controller.items[index];
              return Obx(() {
                final isActive = _controller.currentIndex.value == index;
                return _StoryFeedSlide(
                  controller: _controller,
                  item: item,
                  isActive: isActive,
                );
              });
            },
          );
        }),

        // 顶部半透明导航栏
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(8, topPadding + 6, 8, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Colors.transparent],
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: Get.back,
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  tooltip: '返回',
                ),
                const Text(
                  '刷视频',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Obx(() {
                  final kws = _controller.focusKeywords;
                  final exs = _controller.excludeKeywords;
                  final active = kws.isNotEmpty || exs.isNotEmpty;
                  final label = kws.isNotEmpty
                      ? '# ${kws.first}${kws.length > 1 ? ' +${kws.length - 1}' : ''}'
                      : (exs.isNotEmpty ? '已排除 ${exs.length}' : '# 关键词');
                  return ActionChip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: active
                        ? const Color(0xCCFF6699)
                        : Colors.black45,
                    side: BorderSide(
                      color: active ? const Color(0xFFFF8CB3) : Colors.white24,
                    ),
                    label: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _openKeywordSheet,
                  );
                }),
                const Spacer(),
                Obx(
                  () => _controller.cleanMode.value
                      ? ActionChip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.black54,
                          side: const BorderSide(color: Colors.white30),
                          label: const Text(
                            '退出清屏',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          onPressed: () => _controller.setCleanMode(false),
                        )
                      : ActionChip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.black45,
                          side: const BorderSide(color: Colors.white24),
                          label: Text(
                            _controller.autoNext.value ? '自动连播' : '单集循环',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          onPressed: _controller.toggleAutoNext,
                        ),
                ),
                Obx(
                  () => IconButton(
                    onPressed: _controller.toggleDanmaku,
                    icon: Icon(
                      _controller.showDanmaku.value
                          ? Icons.subtitles_outlined
                          : Icons.subtitles_off_outlined,
                      color: _controller.showDanmaku.value
                          ? Colors.white
                          : Colors.white54,
                    ),
                    tooltip: _controller.showDanmaku.value ? '关闭弹幕' : '开启弹幕',
                  ),
                ),
                IconButton(
                  onPressed: () => _controller.loadInitialFeed(refresh: true),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                  ),
                  tooltip: '刷新推荐流',
                ),
                IconButton(
                  onPressed: _openSettingsSheet,
                  icon: const Icon(
                    Icons.tune_rounded,
                    color: Colors.white,
                  ),
                  tooltip: '刷视频设置',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Obx(() {
        final commentsOpen = _controller.showSplitComments.value;
        final current = _controller.currentItem;

        return PopScope(
          canPop: !commentsOpen,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && commentsOpen) {
              _controller.closeSplitComments();
            }
          },
          child: Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: _handleKeyEvent,
            child: Scaffold(
              backgroundColor: Colors.black,
              body: LayoutBuilder(
                builder: (context, constraints) {
                  // 使用 GlobalKey + 固定父级容器结构，开关分屏评论或旋转屏幕时
                  // PageView 与播放器纹理绝对不会重建或回跳到第 1 条视频。
                  final videoStage = KeyedSubtree(
                    key: _videoStageKey,
                    child: _buildVideoStage(topPadding),
                  );
                  final showPanel = commentsOpen && current != null;
                  final isLandscape = constraints.maxWidth >= 680;

                  if (isLandscape) {
                    final panelWidth = (constraints.maxWidth * 0.38)
                        .clamp(320.0, 440.0);
                    return Row(
                      children: [
                        Expanded(child: videoStage),
                        if (showPanel)
                          SizedBox(
                            width: panelWidth,
                            child: StorySplitReplyPanel(
                              key: ValueKey(current.aid),
                              oid: current.aid,
                              upMid: current.ownerMid,
                              isLandscape: true,
                              onClose: _controller.closeSplitComments,
                            ),
                          ),
                      ],
                    );
                  }

                  // 手机竖屏：始终保持 Column 结构，打开评论时上方 40% 继续播、下方 60% 分屏评论
                  return Column(
                    children: [
                      Expanded(flex: 4, child: videoStage),
                      if (showPanel)
                        Expanded(
                          flex: 6,
                          child: StorySplitReplyPanel(
                            key: ValueKey(current.aid),
                            oid: current.aid,
                            upMid: current.ownerMid,
                            isLandscape: false,
                            onClose: _controller.closeSplitComments,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// 呼吸动态光晕背景：对视频封面做超高斯模糊 + 暗化 + 柔和呼吸缩放，避免生硬的锐利封面穿帮。
class _BreathingCoverBackdrop extends StatefulWidget {
  const _BreathingCoverBackdrop({
    required this.coverUrl,
    required this.active,
  });

  final String coverUrl;
  final bool active;

  @override
  State<_BreathingCoverBackdrop> createState() =>
      _BreathingCoverBackdropState();
}

class _BreathingCoverBackdropState extends State<_BreathingCoverBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final CurvedAnimation _curved;
  late final Animation<double> _scaleAnim;
  late final Animation<double> _opacityAnim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    );
    _curved = CurvedAnimation(parent: _anim, curve: Curves.easeInOutSine);
    _scaleAnim = Tween<double>(begin: 1.12, end: 1.22).animate(_curved);
    _opacityAnim = Tween<double>(begin: 0.42, end: 0.66).animate(_curved);
    if (widget.active) {
      _anim.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _BreathingCoverBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        _anim.repeat(reverse: true);
      } else {
        _anim.stop();
      }
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ScaleTransition(
        scale: _scaleAnim,
        filterQuality: FilterQuality.low,
        child: FadeTransition(
          opacity: _opacityAnim,
          child: RepaintBoundary(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: 16,
                sigmaY: 16,
                tileMode: TileMode.clamp,
              ),
              child: NetworkImgLayer.adaptive(
                src: widget.coverUrl,
                fit: BoxFit.cover,
                borderRadius: BorderRadius.zero,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StoryFeedSlide extends StatelessWidget {
  const _StoryFeedSlide({
    required this.controller,
    required this.item,
    required this.isActive,
  });

  final StoryFeedController controller;
  final StoryFeedItem item;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isActive ? controller.togglePlayPause : null,
      onDoubleTap: isActive
          ? () => controller.toggleLike(item, onlyLike: true)
          : null,
      onLongPressStart: isActive
          ? (_) => controller.startLongPressSpeed()
          : null,
      onLongPressEnd: isActive ? (_) => controller.endLongPressSpeed() : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 背景层：纯黑背景 OR 呼吸动态光晕（不再露出锐利裁切封面）
          const ColoredBox(color: Colors.black),
          if (item.cover != null && item.cover!.isNotEmpty)
            Obx(() {
              if (controller.bgMode.value != 1) {
                return const SizedBox.shrink();
              }
              return _BreathingCoverBackdrop(coverUrl: item.cover!, active: isActive);
            }),

          // 首帧加载前的封面占位（严格按原比例居中显示，开始播放后淡出隐藏）
          if (item.cover != null && item.cover!.isNotEmpty)
            Obx(() {
              final hideCover = isActive && controller.isPlaying.value;
              return IgnorePointer(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: hideCover ? 0.0 : 1.0,
                  child: NetworkImgLayer.adaptive(
                    src: item.cover,
                    fit: BoxFit.contain,
                    borderRadius: BorderRadius.zero,
                  ),
                ),
              );
            }),

          // 视频纹理层（仅当前激活页挂载，切换时配合 ValueKey 瞬切双槽位）
          if (isActive)
            Obx(() {
              final vc = controller.videoController.value;
              final fit = controller.resolveBoxFit(item);
              if (vc == null) return const SizedBox.shrink();
              return RepaintBoundary(
                child: FittedBox(
                  fit: fit,
                  clipBehavior: Clip.hardEdge,
                  child: SimpleVideo(
                    key: ValueKey(vc),
                    controller: vc,
                  ),
                ),
              );
            }),

          // 弹幕层（仅当前激活页且开启弹幕时渲染）
          if (isActive)
            Obx(() {
              if (!controller.showDanmaku.value) {
                return const SizedBox.shrink();
              }
              final cid = controller.currentCid.value ?? item.cid;
              if (cid == null) return const SizedBox.shrink();
              return RepaintBoundary(
                child: StoryDanmakuOverlay(
                  key: ValueKey(cid),
                  controller: controller,
                  cid: cid,
                ),
              );
            }),

          // 缓冲 / 暂停 / 致命错误 / 倍速中心提示
          if (isActive)
            Obx(() {
              final err = controller.playError.value;
              if (err != null && !controller.isPlaying.value) {
                return Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          err,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: () => controller.playIndex(
                            controller.currentIndex.value,
                            forceReloadStream: true,
                          ),
                          child: const Text('重试播放'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (controller.isLongPressSpeed.value) {
                return Align(
                  alignment: const Alignment(0, -0.68),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.fast_forward_rounded,
                          color: Color(0xFFFF6699),
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${controller.longPressSpeed.value}x 倍速播放中',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              if (controller.isBuffering.value && !controller.isPlaying.value) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: Colors.white70,
                    strokeWidth: 2.5,
                  ),
                );
              }

              if (!controller.isPlaying.value && !controller.isBuffering.value) {
                return const Center(
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white70,
                    size: 72,
                  ),
                );
              }

              return const SizedBox.shrink();
            }),

          // 沉浸式互动浮层（清屏模式下自动隐藏）
          Obx(() {
            if (controller.cleanMode.value) {
              return const SizedBox.shrink();
            }
            return StoryVideoOverlay(
              controller: controller,
              item: item,
              isActive: isActive,
            );
          }),
        ],
      ),
    );
  }
}

class _StorySettingsSheet extends StatelessWidget {
  const _StorySettingsSheet({required this.controller});

  final StoryFeedController controller;

  static const _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
  static const _longPressSpeeds = [1.5, 2.0, 2.5, 3.0];

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    final body = SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomPadding),
        child: Obx(
          () => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                '刷视频专属设置',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '播完自动下一条',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                subtitle: const Text(
                  '关闭后将单集循环播放',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                value: controller.autoNext.value,
                onChanged: controller.setAutoNext,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '清屏模式',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                subtitle: const Text(
                  '隐藏标题、进度条与右侧互动按钮',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                value: controller.cleanMode.value,
                onChanged: controller.setCleanMode,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '显示弹幕',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                subtitle: const Text(
                  '跟随全局弹幕字体与屏蔽配置',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                value: controller.showDanmaku.value,
                onChanged: controller.setShowDanmaku,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '静音播放',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                value: controller.isMuted.value,
                onChanged: controller.setMuted,
              ),

              const SizedBox(height: 10),
              const Text(
                '背景样式',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChoice(
                    label: '纯黑背景',
                    selected: controller.bgMode.value == 0,
                    onTap: () => controller.setBgMode(0),
                  ),
                  _buildChoice(
                    label: '呼吸动态光晕',
                    selected: controller.bgMode.value == 1,
                    onTap: () => controller.setBgMode(1),
                  ),
                ],
              ),

              const SizedBox(height: 14),
              const Text(
                '画面填充模式',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChoice(
                    label: '智能适配',
                    selected: controller.fitMode.value == 0,
                    onTap: () => controller.setFitMode(0),
                  ),
                  _buildChoice(
                    label: '全部铺满',
                    selected: controller.fitMode.value == 1,
                    onTap: () => controller.setFitMode(1),
                  ),
                  _buildChoice(
                    label: '完整显示',
                    selected: controller.fitMode.value == 2,
                    onTap: () => controller.setFitMode(2),
                  ),
                ],
              ),

              const SizedBox(height: 14),
              const Text(
                '默认播放倍速',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _speeds
                    .map(
                      (s) => _buildChoice(
                        label: '${s}x',
                        selected: controller.defaultSpeed.value == s,
                        onTap: () => controller.setDefaultSpeed(s),
                      ),
                    )
                    .toList(),
              ),

              const SizedBox(height: 14),
              const Text(
                '长按快进倍速',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _longPressSpeeds
                    .map(
                      (s) => _buildChoice(
                        label: '${s}x',
                        selected: controller.longPressSpeed.value == s,
                        onTap: () => controller.setLongPressSpeed(s),
                      ),
                    )
                    .toList(),
              ),

              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  '省流模式',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                subtitle: const Text(
                  '关闭后台预加载、压缩缓冲上限并封顶 720P，出门用流量推荐开启',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                value: controller.dataSaver.value,
                onChanged: controller.setDataSaver,
              ),

              const SizedBox(height: 14),
              const Text(
                '优先画质上限',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChoice(
                    label: '720P 流畅',
                    selected: controller.maxQuality.value == 64,
                    onTap: () => controller.setMaxQuality(64),
                  ),
                  _buildChoice(
                    label: '1080P 高清',
                    selected: controller.maxQuality.value == 80,
                    onTap: () => controller.setMaxQuality(80),
                  ),
                  _buildChoice(
                    label: '最高画质',
                    selected: controller.maxQuality.value == 120,
                    onTap: () => controller.setMaxQuality(120),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (LiquidGlass.isEnabled) {
      return LiquidGlassContainer(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        darkSurface: true,
        blur: 14,
        child: body,
      );
    }
    return body;
  }

  Widget _buildChoice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontSize: 13,
        ),
      ),
      selected: selected,
      selectedColor: const Color(0xFFFF6699),
      backgroundColor: Colors.white12,
      side: BorderSide.none,
      onSelected: (_) => onTap(),
    );
  }
}

/// 刷视频定向关键词与推荐关键词弹窗。
class _StoryKeywordSheet extends StatefulWidget {
  const _StoryKeywordSheet({required this.controller});

  final StoryFeedController controller;

  @override
  State<_StoryKeywordSheet> createState() => _StoryKeywordSheetState();
}

class _StoryKeywordSheetState extends State<_StoryKeywordSheet> {
  final TextEditingController _focusInput = TextEditingController();
  final TextEditingController _excludeInput = TextEditingController();
  late List<String> _focusList;
  late List<String> _excludeList;

  @override
  void initState() {
    super.initState();
    _focusList = List<String>.from(widget.controller.focusKeywords);
    _excludeList = List<String>.from(widget.controller.excludeKeywords);
  }

  @override
  void dispose() {
    _focusInput.dispose();
    _excludeInput.dispose();
    super.dispose();
  }

  void _addFocusWords(String raw) {
    final words = SearchKeywordFilter.splitKeywords(raw);
    if (words.isEmpty) return;
    final seen = _focusList.map((e) => e.toLowerCase()).toSet();
    var added = false;
    for (final w in words) {
      if (seen.add(w.toLowerCase())) {
        _focusList.add(w);
        added = true;
      }
    }
    _focusInput.clear();
    if (added) {
      setState(() {});
      widget.controller.refreshRecommendedKeywords(
        seedKeywords: _focusList,
        excludeList: _excludeList,
      );
    }
  }

  void _addExcludeWords(String raw) {
    final words = SearchKeywordFilter.splitKeywords(raw);
    if (words.isEmpty) return;
    final seen = _excludeList.map((e) => e.toLowerCase()).toSet();
    var added = false;
    for (final w in words) {
      if (seen.add(w.toLowerCase())) {
        _excludeList.add(w);
        added = true;
      }
    }
    _excludeInput.clear();
    if (added) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final body = SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '关键词定向刷视频',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_focusList.isNotEmpty || _excludeList.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _focusList.clear();
                          _excludeList.clear();
                        });
                      },
                      child: const Text(
                        '清空全部',
                        style: TextStyle(color: Colors.white60, fontSize: 12.5),
                      ),
                    ),
                ],
              ),
              const Text(
                '选定关键词后，后续刷视频将围绕这些主题持续推荐，支持空格一次添加多个',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 14),

              // 1. 已选定向关键词输入
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _focusInput,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      textInputAction: TextInputAction.done,
                      onSubmitted: _addFocusWords,
                      decoration: InputDecoration(
                        hintText: '输入想刷的关键词（空格分隔）',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                        filled: true,
                        fillColor: Colors.white10,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF6699),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => _addFocusWords(_focusInput.text),
                    child: const Text('添加'),
                  ),
                ],
              ),
              if (_focusList.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _focusList
                      .map(
                        (kw) => InputChip(
                          label: Text(
                            '# $kw',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12.5,
                            ),
                          ),
                          backgroundColor: const Color(0x44FF6699),
                          side: const BorderSide(color: Color(0x99FF6699)),
                          deleteIconColor: Colors.white70,
                          onDeleted: () {
                            setState(() => _focusList.remove(kw));
                          },
                        ),
                      )
                      .toList(),
                ),
              ],

              const SizedBox(height: 16),
              // 2. 推荐关键词
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _focusList.isNotEmpty ? '为你推荐的关联关键词' : '推荐关键词（点击添加）',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Obx(
                    () => TextButton.icon(
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: widget.controller.isLoadingKeywords.value
                          ? null
                          : () => widget.controller.refreshRecommendedKeywords(
                                seedKeywords: _focusList,
                                excludeList: _excludeList,
                              ),
                      icon: widget.controller.isLoadingKeywords.value
                          ? const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: Colors.white60,
                              ),
                            )
                          : const Icon(
                              Icons.refresh_rounded,
                              size: 15,
                              color: Colors.white70,
                            ),
                      label: const Text(
                        '换一批',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Obx(() {
                final recs = widget.controller.recommendedKeywords
                    .where(
                      (w) => !_focusList.any(
                        (f) => f.toLowerCase() == w.toLowerCase(),
                      ),
                    )
                    .toList();
                if (recs.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '正在获取推荐关键词...',
                      style: TextStyle(color: Colors.white38, fontSize: 12.5),
                    ),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: recs
                      .map(
                        (kw) => ActionChip(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.white12,
                          side: BorderSide.none,
                          label: Text(
                            '+ $kw',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                          onPressed: () => _addFocusWords(kw),
                        ),
                      )
                      .toList(),
                );
              }),

              const SizedBox(height: 16),
              // 3. 排除关键词
              const Text(
                '不含有关键词（排除词条）',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _excludeInput,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      textInputAction: TextInputAction.done,
                      onSubmitted: _addExcludeWords,
                      decoration: InputDecoration(
                        hintText: '输入不想看到的词条（空格分隔）',
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                        filled: true,
                        fillColor: Colors.white10,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => _addExcludeWords(_excludeInput.text),
                    child: const Text('排除'),
                  ),
                ],
              ),
              if (_excludeList.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _excludeList
                      .map(
                        (ex) => InputChip(
                          label: Text(
                            '- $ex',
                            style: const TextStyle(
                              color: Color(0xFFFFB4AB),
                              fontSize: 12.5,
                            ),
                          ),
                          backgroundColor: const Color(0x33FF5252),
                          side: const BorderSide(color: Color(0x66FF5252)),
                          deleteIconColor: const Color(0xFFFFB4AB),
                          onDeleted: () {
                            setState(() => _excludeList.remove(ex));
                          },
                        ),
                      )
                      .toList(),
                ),
              ],

              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.controller.applyKeywordConfig(
                          focus: const <String>[],
                          exclude: _excludeList,
                        );
                      },
                      child: const Text('恢复默认推荐'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF6699),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        if (_focusInput.text.trim().isNotEmpty) {
                          _addFocusWords(_focusInput.text);
                        }
                        if (_excludeInput.text.trim().isNotEmpty) {
                          _addExcludeWords(_excludeInput.text);
                        }
                        Navigator.of(context).pop();
                        widget.controller.applyKeywordConfig(
                          focus: List<String>.from(_focusList),
                          exclude: List<String>.from(_excludeList),
                        );
                      },
                      child: const Text('应用并开始刷'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (LiquidGlass.isEnabled) {
      return LiquidGlassContainer(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        darkSurface: true,
        blur: 14,
        child: body,
      );
    }
    return body;
  }
}

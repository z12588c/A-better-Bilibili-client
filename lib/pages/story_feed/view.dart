```dart
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/liquid_glass.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/pages/story_feed/controller.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/pages/story_feed/widgets/story_video_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/simple_video_texture.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 独立竖屏刷视频页面（双播放器秒开 + 专属设置 + 液态玻璃联动）。
/// 路由：`/storyFeed`，不修改任何原有页面逻辑。
class StoryFeedPage extends StatefulWidget {
  const StoryFeedPage({super.key});

  @override
  State<StoryFeedPage> createState() => _StoryFeedPageState();
}

class _StoryFeedPageState extends State<StoryFeedPage>
    with RouteAware, RouteAwareMixin {
  late final StoryFeedController _controller;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = Get.put(StoryFeedController());
  }

  @override
  void didPopNext() {
    super.didPopNext();
    _controller.resumeAfterSubRoute();
  }

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              // 主体竖向滑动视频流
              Obx(() {
                if (_controller.isLoadingFeed.value &&
                    _controller.items.isEmpty) {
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
                                onPressed: () =>
                                    _controller.setCleanMode(false),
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
                      IconButton(
                        onPressed: () =>
                            _controller.loadInitialFeed(refresh: true),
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
          // 封面占位层，视频首帧渲染前避免黑屏闪烁
          if (item.cover != null && item.cover!.isNotEmpty)
            Obx(() {
              final fit = controller.resolveBoxFit(item);
              return NetworkImgLayer.adaptive(
                src: item.cover,
                fit: fit,
                borderRadius: BorderRadius.zero,
              );
            }),

          // 视频纹理层（仅当前激活页挂载，切换时配合 ValueKey 瞬切双槽位）
          if (isActive)
            Obx(() {
              final vc = controller.videoController.value;
              final fit = controller.resolveBoxFit(item);
              if (vc == null) return const SizedBox.shrink();
              return FittedBox(
                fit: fit,
                clipBehavior: Clip.hardEdge,
                child: SimpleVideo(
                  key: ValueKey(vc),
                  controller: vc,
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
                  '静音播放',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                value: controller.isMuted.value,
                onChanged: controller.setMuted,
              ),

              const SizedBox(height: 10),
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
        blur: 24,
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
```
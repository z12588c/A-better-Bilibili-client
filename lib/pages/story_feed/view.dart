import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/pages/story_feed/controller.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/pages/story_feed/widgets/story_video_overlay.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/simple_video_texture.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 独立竖屏刷视频页面（类似 B 站故事模式）。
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
                        () => ActionChip(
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
            NetworkImgLayer.adaptive(
              src: item.cover,
              fit: item.isVertical ? .cover : .contain,
              borderRadius: BorderRadius.zero,
            ),

          // 视频纹理层（仅当前激活页挂载）
          if (isActive)
            Obx(() {
              final vc = controller.videoController.value;
              if (vc == null) return const SizedBox.shrink();
              return FittedBox(
                fit: item.isVertical ? BoxFit.cover : BoxFit.contain,
                clipBehavior: Clip.hardEdge,
                child: SimpleVideo(controller: vc),
              );
            }),

          // 缓冲 / 暂停 / 错误 / 2x倍速中心提示
          if (isActive)
            Obx(() {
              final err = controller.playError.value;
              if (err != null) {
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
                          onPressed: () =>
                              controller.playIndex(controller.currentIndex.value),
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
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fast_forward_rounded,
                          color: Color(0xFFFF6699),
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '2.0x 倍速播放中',
                          style: TextStyle(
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

              if (controller.isBuffering.value) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: Colors.white70,
                    strokeWidth: 2.5,
                  ),
                );
              }

              if (!controller.isPlaying.value) {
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

          // 沉浸式互动浮层
          StoryVideoOverlay(
            controller: controller,
            item: item,
            isActive: isActive,
          ),
        ],
      ),
    );
  }
}

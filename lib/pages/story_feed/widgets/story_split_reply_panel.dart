
import 'package:PiliPlus/common/skeleton/video_reply.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/liquid_glass.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, MainListReply;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/fab_mixin.dart';
import 'package:PiliPlus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/pages/common/reply/reply_footer_mixin.dart';
import 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:PiliPlus/pages/video/reply_reply/view.dart';
import 'package:PiliPlus/utils/extension/widget_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _StorySplitReplyController extends ReplyController<MainListReply>
    with BaseReplyFoldMixin<MainListReply>, ReplyFoldMixin {
  _StorySplitReplyController({
    required this.oid,
    required this.replyType,
    int? initialUpMid,
  }) : _initialUpMid = initialUpMid;

  @override
  final int oid;

  @override
  final int replyType;

  final int? _initialUpMid;

  @override
  int get sourceId => oid;

  @override
  void onInit() {
    super.onInit();
    if (_initialUpMid != null) {
      upMid = Int64(_initialUpMid);
    }
    queryData();
  }

  @override
  Future<LoadingState<MainListReply>> customGetData() => ReplyGrpc.mainList(
    type: replyType,
    oid: oid,
    mode: mode,
    offset: nextOffset,
  );
}

/// 刷视频分屏评论面板：平板横屏右侧滑出、手机竖屏底部半屏，观看视频全程不中断。
class StorySplitReplyPanel extends StatefulWidget {
  const StorySplitReplyPanel({
    super.key,
    required this.oid,
    this.upMid,
    required this.onClose,
    this.isLandscape = true,
  });

  final int oid;
  final int? upMid;
  final VoidCallback onClose;
  final bool isLandscape;

  @override
  State<StorySplitReplyPanel> createState() => _StorySplitReplyPanelState();
}

class _StorySplitReplyPanelState extends State<StorySplitReplyPanel>
    with
        SingleTickerProviderStateMixin,
        BaseFabMixin,
        FabMixin,
        ReplyFooterMixin<StorySplitReplyPanel, MainListReply> {
  late final String _tag;
  @override
  late final _StorySplitReplyController controller;

  @override
  late ColorScheme colorScheme;

  @override
  void initState() {
    super.initState();
    _tag = 'story_reply_${widget.oid}_${Utils.generateRandomString(6)}';
    controller = Get.put(
      _StorySplitReplyController(
        oid: widget.oid,
        replyType: 1,
        initialUpMid: widget.upMid,
      ),
      tag: _tag,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  void dispose() {
    Get.delete<_StorySplitReplyController>(tag: _tag);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mqPadding = MediaQuery.paddingOf(context);
    final topPadding = widget.isLandscape ? mqPadding.top : 0.0;
    final rightPadding = widget.isLandscape ? mqPadding.right : 0.0;
    final bottomPadding = mqPadding.bottom;
    final panel = Material(
      color: LiquidGlass.isEnabled ? Colors.transparent : colorScheme.surface,
      child: Column(
        children: [
          // 顶部标题与关闭栏
          Container(
            padding: EdgeInsets.fromLTRB(14, topPadding + 8, 6 + rightPadding, 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.12),
                ),
              ),
            ),
            child: Row(
              children: [
                Obx(() {
                  final count = controller.count.value;
                  return Text(
                    count > 0
                        ? '评论 · ${NumUtils.numFormat(count)}'
                        : '评论区',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  );
                }),
                const Spacer(),
                TextButton.icon(
                  style: Style.buttonStyle,
                  onPressed: controller.queryBySort,
                  icon: Icon(
                    Icons.sort,
                    size: 16,
                    color: colorScheme.secondary,
                  ),
                  label: Obx(
                    () => Text(
                      controller.sortType.value.descShort,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.secondary,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭评论',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),

          // 评论列表主体 + 发评论悬浮按钮
          Expanded(
            child: Stack(
              children: [
                fabAnimWrapper(
                  child: refreshIndicator(
                    onRefresh: controller.onRefresh,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        Obx(() => _buildBody(controller.loadingState.value)),
                        SliverToBoxAdapter(
                          child: SizedBox(height: 76 + bottomPadding),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 16 + rightPadding,
                  bottom: 16 + bottomPadding,
                  child: AnimatedBuilder(
                    animation: fabAnimationCtr,
                    builder: (context, child) {
                      final t = 1.0 - fabAnimationCtr.value;
                      return IgnorePointer(
                        ignoring: t < 0.05,
                        child: Opacity(
                          opacity: t.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: 0.72 + 0.28 * t,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: FloatingActionButton.small(
                      heroTag: null,
                      tooltip: '发表评论',
                      onPressed: () {
                        try {
                          feedBack();
                          controller.onReply(
                            null,
                            oid: controller.oid,
                            replyType: controller.replyType,
                          );
                        } catch (_) {}
                      },
                      child: const Icon(Icons.reply),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (LiquidGlass.isEnabled) {
      return LiquidGlassContainer(
        borderRadius: widget.isLandscape
            ? const BorderRadius.horizontal(left: Radius.circular(20))
            : const BorderRadius.vertical(top: Radius.circular(20)),
        blur: 22,
        child: panel,
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: widget.isLandscape
            ? Border(
                left: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.14),
                ),
              )
            : Border(
                top: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.14),
                ),
              ),
      ),
      child: panel,
    );
  }

  Widget _buildBody(LoadingState<List<ReplyInfo>?> loadingState) {
    return switch (loadingState) {
      Loading() => const SliverPrototypeExtentList(
        prototypeItem: VideoReplySkeleton(),
        delegate: SliverSingleChildDelegate(
          count: 8,
          child: VideoReplySkeleton(),
        ),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverList.builder(
                itemCount: response.length + 1,
                itemBuilder: (context, index) {
                  if (index == response.length) {
                    return buildFooter();
                  }
                  return ReplyItemGrpc(
                    replyItem: response[index],
                    replyLevel: 1,
                    replyReply: _throttleReplyReply,
                    onReply: controller.onReply,
                    onDelete: (item, subIndex) =>
                        controller.onRemove(index, item, subIndex),
                    upMid: controller.upMid,
                    onCheckReply: controller.onCheckReply,
                    onToggleTop: (item) => controller.onToggleTop(
                      item,
                      index,
                      controller.oid,
                      controller.replyType,
                    ),
                  );
                },
              )
            : emptyWidget(),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  void _throttleReplyReply(ReplyInfo replyItem, int? id) {
    EasyThrottle.throttle(
      'storyReplyReply',
      const Duration(milliseconds: 500),
      () => _openReplyReply(replyItem, id),
    );
  }

  void _openReplyReply(ReplyInfo replyItem, int? id) {
    Get.to(
      SimpleScaffold(
        appBar: AppBar(
          title: const Text('评论详情'),
          shape: Border(
            bottom: BorderSide(
              color: colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
        ),
        body: ViewSafeArea.horizontal(
          child: VideoReplyReplyPanel(
            enableSlide: false,
            id: id,
            oid: replyItem.oid.toInt(),
            rpid: replyItem.id.toInt(),
            isVideoDetail: false,
            replyType: controller.replyType,
            firstFloor: replyItem,
            upMid: controller.upMid,
          ),
        ).constraintWidth(),
      ),
      routeName: 'storyReplyDetail',
    );
  }
}

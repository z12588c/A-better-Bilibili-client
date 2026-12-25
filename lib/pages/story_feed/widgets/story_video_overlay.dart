
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/data.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/story_feed/controller.dart';
import 'package:PiliPlus/pages/story_feed/models/story_feed_item.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart' show VideoShotImage;
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 竖屏刷视频的沉浸式交互浮层：右侧互动栏、左下作者与标题、底部进度条。
class StoryVideoOverlay extends StatefulWidget {
  const StoryVideoOverlay({
    super.key,
    required this.controller,
    required this.item,
    required this.isActive,
  });

  final StoryFeedController controller;
  final StoryFeedItem item;
  final bool isActive;

  @override
  State<StoryVideoOverlay> createState() => _StoryVideoOverlayState();
}

class _StoryVideoOverlayState extends State<StoryVideoOverlay> {
  bool _isDragging = false;
  double _dragValue = 0;

  void _openDislikeSheet(BuildContext context) {
    final ctr = widget.controller;
    final item = widget.item;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.not_interested_rounded,
                    color: Colors.white,
                  ),
                  title: const Text(
                    '不感兴趣',
                    style: TextStyle(color: Colors.white, fontSize: 15),
                  ),
                  subtitle: const Text(
                    '跳过当前视频并通知 B 站减少此类推荐',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ctr.dislikeItem(item);
                  },
                ),
                if (item.ownerMid != null)
                  ListTile(
                    leading: const Icon(
                      Icons.person_off_outlined,
                      color: Colors.redAccent,
                    ),
                    title: Text(
                      '屏蔽 UP 主：${item.ownerName.isEmpty ? '该作者' : item.ownerName}',
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 15,
                      ),
                    ),
                    subtitle: const Text(
                      '不再在刷视频流中出现该 UP 主的视频',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      ctr.blockAuthor(item);
                    },
                  ),
                Obx(() {
                  final blockedCount = ctr.blockedMids.length;
                  if (blockedCount == 0) return const SizedBox.shrink();
                  return ListTile(
                    leading: const Icon(
                      Icons.restore_rounded,
                      color: Colors.white70,
                    ),
                    title: Text(
                      '清空已屏蔽的 UP 主（共 $blockedCount 位）',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      ctr.clearBlockedAuthors();
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _handleFavTap(BuildContext context, {bool isLongPress = false}) {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('请先登录账号');
      return;
    }
    final useQuick = Pref.enableQuickFav ? !isLongPress : isLongPress;
    if (useQuick) {
      widget.controller.quickToggleFav(widget.item);
    } else {
      _openFavSheet(context);
    }
  }

  void _openFavSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => _StoryFavSheet(
        controller: widget.controller,
        item: widget.item,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final topPadding = padding.top;
    final bottomPadding = padding.bottom;
    final ctr = widget.controller;
    final item = widget.item;

    return IgnorePointer(
      ignoring: !widget.isActive,
      child: Stack(
        children: [
          // 底部渐变遮罩，保证白色文字与进度条在亮色画面下仍清晰可读
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 240 + bottomPadding,
            child: const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x55000000),
                      Color(0xCC000000),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 右侧互动操作列
          Positioned(
            top: topPadding + 56,
            right: 12,
            bottom: 42 + bottomPadding,
            child: Align(
              alignment: Alignment.bottomRight,
              child: SingleChildScrollView(
                reverse: true,
                physics: const ClampingScrollPhysics(),
                child: Obx(() {
                  ctr.interactionVersion.value;
                  final commentsOpen = ctr.showSplitComments.value;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _AvatarFollowButton(
                        item: item,
                        onTapAvatar: () => ctr.openMemberSpace(item),
                        onTapFollow: () => ctr.toggleFollow(item),
                      ),
                      const SizedBox(height: 12),
                      _ActionIcon(
                        icon: item.isLiked
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        label: item.likeCount > 0
                            ? NumUtils.numFormat(item.likeCount)
                            : '点赞',
                        color: item.isLiked
                            ? const Color(0xFFFF6699)
                            : Colors.white,
                        onTap: () => ctr.toggleLike(item),
                        onLongPress: () => ctr.tripleAction(item),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: item.isCoined
                            ? Icons.monetization_on_rounded
                            : Icons.monetization_on_outlined,
                        label: item.isCoined ? '已投币' : '投币',
                        color: item.isCoined
                            ? const Color(0xFFFF6699)
                            : Colors.white,
                        onTap: () => ctr.coinOne(item),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: item.isFaved
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        label: item.favCount > 0
                            ? NumUtils.numFormat(item.favCount)
                            : (item.isFaved ? '已收藏' : '收藏'),
                        color: item.isFaved
                            ? const Color(0xFFFF6699)
                            : Colors.white,
                        onTap: () => _handleFavTap(context),
                        onLongPress: () =>
                            _handleFavTap(context, isLongPress: true),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: commentsOpen
                            ? Icons.mode_comment_rounded
                            : Icons.mode_comment_outlined,
                        label: item.replyCount > 0
                            ? NumUtils.numFormat(item.replyCount)
                            : '评论',
                        color: commentsOpen
                            ? const Color(0xFFFF6699)
                            : Colors.white,
                        onTap: ctr.toggleSplitComments,
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: item.isWatchLater
                            ? Icons.watch_later_rounded
                            : Icons.watch_later_outlined,
                        label: item.isWatchLater ? '已添加' : '稍后再看',
                        color: item.isWatchLater
                            ? const Color(0xFFFF6699)
                            : Colors.white,
                        onTap: () => ctr.toggleWatchLater(item),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: Icons.not_interested_rounded,
                        label: '屏蔽',
                        onTap: () => _openDislikeSheet(context),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: Icons.open_in_full_rounded,
                        label: '详情',
                        onTap: () => ctr.openFullVideoPage(item),
                      ),
                      const SizedBox(height: 11),
                      _ActionIcon(
                        icon: Icons.share_outlined,
                        label: '分享',
                        onTap: () => ctr.shareVideo(item),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),

          // 左下角 UP主与视频标题信息
          Positioned(
            left: 16,
            right: 84,
            bottom: 42 + bottomPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.rcmdReason != null && item.rcmdReason!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x99FB7299),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      item.rcmdReason!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: () => ctr.openMemberSpace(item),
                  child: Text(
                    '@${item.ownerName.isEmpty ? 'UP主' : item.ownerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      shadows: [
                        Shadow(
                          color: Colors.black54,
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => ctr.openFullVideoPage(item),
                  child: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.35,
                      shadows: [
                        Shadow(
                          color: Colors.black54,
                          blurRadius: 4,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (item.viewCount > 0) ...[
                      const Icon(
                        Icons.play_arrow_outlined,
                        color: Colors.white70,
                        size: 14,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${NumUtils.numFormat(item.viewCount)} 播放',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    const Text(
                      '长按画面 2x · 长按点赞三连',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 底部可拖动进度条
          if (widget.isActive)
            Positioned(
              left: 12,
              right: 12,
              bottom: 6 + bottomPadding,
              child: Obx(() {
                final totalMs = ctr.duration.value.inMilliseconds;
                final posMs = ctr.position.value.inMilliseconds;
                final maxMs = totalMs > 0 ? totalMs.toDouble() : 1.0;
                final value = _isDragging
                    ? _dragValue.clamp(0.0, maxMs)
                    : posMs.toDouble().clamp(0.0, maxMs);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isDragging) ...[
                      Obx(() {
                        if (!Pref.showSeekPreview) {
                          return const SizedBox.shrink();
                        }
                        ctr.previewVersion.value;
                        final data = ctr.getVideoShotData(item.bvid);
                        if (data == null || data.image.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        final sec = value ~/ 1000;
                        final shotIndex = math.max(
                          0,
                          data.index.where((t) => t <= sec).length - 2,
                        );
                        final totalPerImg = data.totalPerImage;
                        final pageIndex = (shotIndex ~/ totalPerImg).clamp(
                          0,
                          data.image.length - 1,
                        );
                        final align = shotIndex % totalPerImg;
                        final x = align % data.imgXLen;
                        final y = align ~/ data.imgYLen;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: VideoShotImage(
                              url: data.image[pageIndex],
                              x: x,
                              y: y,
                              imgXSize: data.imgXSize,
                              imgYSize: data.imgYSize,
                              height: 92,
                              imageCache: ctr.previewCache,
                              onSetSize: (xSize, ySize) => data
                                ..imgXSize = xSize
                                ..imgYSize = ySize,
                              isMounted: () => mounted,
                              position: DurationUtils.formatDuration(sec),
                            ),
                          ),
                        );
                      }),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${DurationUtils.formatDuration(value ~/ 1000)} / ${DurationUtils.formatDuration(totalMs ~/ 1000)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: _isDragging ? 4.0 : 2.2,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: _isDragging ? 6.0 : 0.0,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                        activeTrackColor: const Color(0xFFFF6699),
                        inactiveTrackColor: Colors.white30,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        min: 0,
                        max: maxMs,
                        value: value,
                        onChangeStart: (v) {
                          ctr.ensureVideoShot(item);
                          setState(() {
                            _isDragging = true;
                            _dragValue = v;
                          });
                        },
                        onChanged: (v) {
                          setState(() => _dragValue = v);
                        },
                        onChangeEnd: (v) {
                          setState(() => _isDragging = false);
                          ctr.seekTo(Duration(milliseconds: v.round()));
                        },
                      ),
                    ),
                  ],
                );
              }),
            ),
        ],
      ),
    );
  }
}

class _AvatarFollowButton extends StatelessWidget {
  const _AvatarFollowButton({
    required this.item,
    required this.onTapAvatar,
    required this.onTapFollow,
  });

  final StoryFeedItem item;
  final VoidCallback onTapAvatar;
  final VoidCallback onTapFollow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 56,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          GestureDetector(
            onTap: onTapAvatar,
            child: Container(
              width: 46,
              height: 46,
              padding: const EdgeInsets.all(1.5),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                child: (item.ownerFace != null && item.ownerFace!.isNotEmpty)
                    ? NetworkImgLayer(
                        src: item.ownerFace,
                        width: 44,
                        height: 44,
                        type: .avatar,
                      )
                    : Container(
                        color: const Color(0xFF333333),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.person,
                          color: Colors.white70,
                          size: 24,
                        ),
                      ),
              ),
            ),
          ),
          if (!item.isFollowed && item.ownerMid != null)
            Positioned(
              bottom: 0,
              child: GestureDetector(
                onTap: onTapFollow,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFF6699),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: color,
            size: 26,
            shadows: const [
              Shadow(color: Colors.black54, blurRadius: 6),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              shadows: [
                Shadow(color: Colors.black54, blurRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StoryFavSheet extends StatefulWidget {
  const _StoryFavSheet({
    required this.controller,
    required this.item,
  });

  final StoryFeedController controller;
  final StoryFeedItem item;

  @override
  State<_StoryFavSheet> createState() => _StoryFavSheetState();
}

class _StoryFavSheetState extends State<_StoryFavSheet> {
  LoadingState<FavFolderData> _state = LoadingState.loading();
  final Set<int> _initialIds = <int>{};
  final Set<int> _selectedIds = <int>{};
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _state = LoadingState.loading());
    final res = await widget.controller.fetchFavFolders(widget.item);
    if (!mounted) return;
    _initialIds.clear();
    _selectedIds.clear();
    if (res case Success(:final response)) {
      for (final folder in response.list ?? const <FavFolderInfo>[]) {
        if (folder.favState == 1) {
          _initialIds.add(folder.id);
          _selectedIds.add(folder.id);
        }
      }
    }
    setState(() => _state = res);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final addIds = _selectedIds.difference(_initialIds).toList();
    final delIds = _initialIds.difference(_selectedIds).toList();
    setState(() => _submitting = true);
    final ok = await widget.controller.submitFavFolders(
      widget.item,
      addIds: addIds,
      delIds: delIds,
      hasAnyFaved: _selectedIds.isNotEmpty,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.62;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  const Text(
                    '选择收藏夹',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _submitting ? null : _submit,
                    child: const Text(
                      '完成',
                      style: TextStyle(
                        color: Color(0xFFFF6699),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Flexible(
                child: switch (_state) {
                  Loading() => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: CircularProgressIndicator(color: Colors.white70),
                  ),
                  Error(:final errMsg) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          errMsg ?? '加载收藏夹失败',
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                  Success(:final response) => () {
                    final list = response.list ?? const <FavFolderInfo>[];
                    if (list.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Text(
                          '暂无可用收藏夹',
                          style: TextStyle(color: Colors.white70),
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final folder = list[index];
                        final checked = _selectedIds.contains(folder.id);
                        return CheckboxListTile(
                          value: checked,
                          activeColor: const Color(0xFFFF6699),
                          checkColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          title: Text(
                            folder.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Text(
                            '${folder.mediaCount} 个内容 · ${BiliUtils.isPublicFavText(folder.attr)}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _selectedIds.add(folder.id);
                              } else {
                                _selectedIds.remove(folder.id);
                              }
                            });
                          },
                        );
                      },
                    );
                  }(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

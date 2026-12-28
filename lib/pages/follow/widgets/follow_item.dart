import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/share/view.dart' show UserModel;
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FollowItem extends StatelessWidget {
  final FollowItemModel item;
  final bool isOwner;
  final ValueChanged? afterMod;
  final ValueChanged<UserModel>? onSelect;
  final LiveUserItem? liveInfo;

  const FollowItem({
    super.key,
    required this.item,
    this.afterMod,
    bool? isOwner,
    this.onSelect,
    this.liveInfo,
  }) : isOwner = isOwner ?? false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final int? liveRoomId = liveInfo?.roomId;
    final bool isLiving = liveRoomId != null;

    Widget? followBtn;
    if (isOwner) {
      final isFollow = item.attribute != -1;
      followBtn = FilledButton.tonal(
        onPressed: () => RequestUtils.actionRelationMod(
          context: context,
          mid: item.mid,
          isFollow: isFollow,
          afterMod: afterMod,
        ),
        style: FilledButton.styleFrom(
          visualDensity: .compact,
          tapTargetSize: .shrinkWrap,
          padding: const .symmetric(horizontal: 15),
          foregroundColor: isFollow ? colorScheme.outline : null,
          backgroundColor: isFollow ? colorScheme.onInverseSurface : null,
        ),
        child: Text(
          '${isFollow ? '已' : ''}关注',
          style: const TextStyle(fontSize: 12),
        ),
      );
    }

    Widget avatar = PendantAvatar(
      size: 45,
      badgeSize: 14,
      item.face,
      officialType: item.officialVerify?.type,
    );
    if (isLiving) {
      avatar = Container(
        padding: const .all(1.8),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colorScheme.primary, width: 1.8),
        ),
        child: avatar,
      );
    }

    return Material(
      type: .transparency,
      child: InkWell(
        onTap: () {
          if (onSelect != null) {
            onSelect!.call(
              UserModel(
                mid: item.mid,
                name: item.uname!,
                avatar: item.face!,
                selected: true,
              ),
            );
          } else {
            feedBack();
            Get.toNamed('/member?mid=${item.mid}');
          }
        },
        child: Padding(
          padding: const .symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              avatar,
              if (isLiving) ...[
                const SizedBox(width: 8),
                Material(
                  color: colorScheme.primaryContainer,
                  borderRadius: const .all(.circular(16)),
                  child: InkWell(
                    borderRadius: const .all(.circular(16)),
                    onTap: () {
                      feedBack();
                      PageUtils.toLiveRoom(liveRoomId);
                    },
                    child: Padding(
                      padding: const .symmetric(horizontal: 8, vertical: 5),
                      child: Row(
                        mainAxisSize: .min,
                        spacing: 3,
                        children: [
                          Icon(
                            Icons.live_tv_rounded,
                            size: 14,
                            color: colorScheme.primary,
                          ),
                          Text(
                            '看直播',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: .w600,
                              color: colorScheme.primary,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  spacing: 3,
                  crossAxisAlignment: .start,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            item.uname!,
                            maxLines: 1,
                            overflow: .ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        if (isLiving)
                          Container(
                            padding: const .symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(alpha: 0.14),
                              borderRadius: const .all(.circular(4)),
                            ),
                            child: Text(
                              '直播中',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: .w600,
                                color: colorScheme.primary,
                                height: 1.2,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (isLiving && liveInfo!.title?.isNotEmpty == true)
                      Text(
                        liveInfo!.title!,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.primary,
                        ),
                      )
                    else if (item.sign != null)
                      Text(
                        item.sign!,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.outline,
                        ),
                      ),
                  ],
                ),
              ),
              ?followBtn,
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_video.dart';

abstract class BaseRcmdVideoItemModel extends BaseVideoItemModel {
  String? goto;
  String? uri;
  String? rcmdReason;

  // app推荐专属
  int? param;
  String? pgcBadge;
}

class RcmdVideoItemModel extends BaseRcmdVideoItemModel {
  RcmdVideoItemModel.fromJson(Map<String, dynamic> json) {
    final roomInfo = json["room_info"] as Map<String, dynamic>?;
    aid = json["id"] ?? roomInfo?["room_id"];
    param = roomInfo?["room_id"] ?? json["id"];
    bvid = json["bvid"];
    cid = json["cid"];
    goto = json["goto"];
    uri = json["uri"];
    cover = json["pic"] ?? roomInfo?["cover"] ?? '';
    title = json["title"] ?? roomInfo?["title"] ?? '';
    duration = json["duration"] ?? 0;
    pubdate = json["pubdate"];
    owner = json["owner"] != null
        ? Owner.fromJson(json["owner"])
        : Owner(
            mid: roomInfo?["uid"],
            name: roomInfo?["uname"] ?? '',
            face: roomInfo?["face"],
          );
    stat = Stat.fromJson(json["stat"] ?? const {});
    isFollowed = json["is_followed"] == 1;
    // rcmdReason = json["rcmd_reason"] != null
    //     ? RcmdReason.fromJson(json["rcmd_reason"])
    //     : RcmdReason(content: '');
    rcmdReason = json["rcmd_reason"]?['content'];
  }

  // @override
  // String? get desc => null;
}

// @HiveType(typeId: 2)
// class RcmdReason {
//   RcmdReason({
//     this.reasonType,
//     this.content,
//   });
// //   int? reasonType;
// //   String? content;
//
//   RcmdReason.fromJson(Map<String, dynamic> json) {
//     reasonType = json["reason_type"];
//     content = json["content"] ?? '';
//   }
// }

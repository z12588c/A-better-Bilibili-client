import 'package:PiliPlus/models/home/rcmd/result.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/utils/id_utils.dart';

/// 竖屏刷视频（Story Feed）单条视频数据模型，完全独立于原推荐页模型。
class StoryFeedItem {
  StoryFeedItem({
    required this.aid,
    required this.bvid,
    this.cid,
    required this.title,
    this.cover,
    this.duration = 0,
    this.ownerMid,
    this.ownerName = '',
    this.ownerFace,
    this.viewCount = 0,
    this.likeCount = 0,
    this.favCount = 0,
    this.replyCount = 0,
    this.rcmdReason,
    this.isFollowed = false,
  });

  final int aid;
  final String bvid;
  int? cid;
  final String title;
  final String? cover;
  final int duration;
  final int? ownerMid;
  final String ownerName;
  String? ownerFace;
  int viewCount;
  int likeCount;
  int favCount;
  int replyCount;
  final String? rcmdReason;

  // 实时互动状态（落地当前页后通过 VideoHttp.videoRelation 同步）
  bool isLiked = false;
  bool isCoined = false;
  bool isFaved = false;
  bool isWatchLater = false;
  bool isFollowed;
  bool relationLoaded = false;

  // 解析后的媒体流缓存
  String? videoUrl;
  String? audioUrl;
  bool isVertical = false;

  bool get hasResolvedStream => videoUrl != null && videoUrl!.isNotEmpty;

  static StoryFeedItem? fromAppRcmd(RcmdVideoItemAppModel item) {
    final aid = item.aid;
    final bvid = item.bvid ?? (aid != null ? IdUtils.av2bv(aid) : null);
    if (aid == null || bvid == null || bvid.isEmpty) return null;
    // 仅保留普通 UGC 视频投稿，跳过番剧/直播/广告等非标准视频卡片
    if (item.goto != null && item.goto != 'av' && item.goto != 'vertical_av') {
      return null;
    }
    return StoryFeedItem(
      aid: aid,
      bvid: bvid,
      cid: item.cid,
      title: item.title,
      cover: item.cover,
      duration: item.duration,
      ownerMid: item.owner.mid,
      ownerName: item.owner.name ?? '',
      ownerFace: item.owner is Owner ? (item.owner as Owner).face : null,
      viewCount: item.stat.view ?? 0,
      likeCount: item.stat.like ?? 0,
      replyCount: item.stat.danmu ?? 0,
      rcmdReason: item.rcmdReason,
      isFollowed: item.isFollowed,
    );
  }

  static StoryFeedItem? fromWebRcmd(RcmdVideoItemModel item) {
    final aid = item.aid;
    final bvid = item.bvid ?? (aid != null ? IdUtils.av2bv(aid) : null);
    if (aid == null || bvid == null || bvid.isEmpty) return null;
    return StoryFeedItem(
      aid: aid,
      bvid: bvid,
      cid: item.cid,
      title: item.title,
      cover: item.cover,
      duration: item.duration,
      ownerMid: item.owner.mid,
      ownerName: item.owner.name ?? '',
      ownerFace: item.owner is Owner ? (item.owner as Owner).face : null,
      viewCount: item.stat.view ?? 0,
      likeCount: item.stat.like ?? 0,
      replyCount: item.stat.danmu ?? 0,
      rcmdReason: item.rcmdReason,
      isFollowed: item.isFollowed,
    );
  }

  static StoryFeedItem? fromSearchVideo(
    SearchVideoItemModel item, {
    String? matchedKeyword,
  }) {
    if (item.isLive == true || item.isPugv == true) return null;
    final aid = item.aid ?? item.id;
    final bvid = item.bvid ?? (aid != null ? IdUtils.av2bv(aid) : null);
    if (aid == null || bvid == null || bvid.isEmpty) return null;
    var coverUrl = item.cover;
    if (coverUrl != null && coverUrl.startsWith('//')) {
      coverUrl = 'https:$coverUrl';
    }
    var faceUrl = item.owner is Owner ? (item.owner as Owner).face : null;
    if (faceUrl != null && faceUrl.startsWith('//')) {
      faceUrl = 'https:$faceUrl';
    }
    return StoryFeedItem(
      aid: aid,
      bvid: bvid,
      title: item.title,
      cover: coverUrl,
      duration: item.duration,
      ownerMid: item.owner.mid,
      ownerName: item.owner.name ?? '',
      ownerFace: faceUrl,
      viewCount: item.stat.view ?? 0,
      likeCount: item.stat.like ?? 0,
      replyCount: item.stat.danmu ?? 0,
      rcmdReason: matchedKeyword != null && matchedKeyword.isNotEmpty
          ? '关键词 · $matchedKeyword'
          : null,
    );
  }
}

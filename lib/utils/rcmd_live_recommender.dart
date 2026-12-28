import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models_new/live/live_feed_index/card_data_list_item.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

class _WatchedVideoProfile {
  final int? mid;
  final String? tname;
  final Set<String> keywords;

  const _WatchedVideoProfile({
    this.mid,
    this.tname,
    required this.keywords,
  });
}

class _ScoredLiveCandidate {
  final CardLiveItem item;
  final bool isFollowed;
  final double score;
  final String reason;
  final int order;

  const _ScoredLiveCandidate({
    required this.item,
    required this.isFollowed,
    required this.score,
    required this.reason,
    required this.order,
  });
}

/// 根据用户观看视频偏好，按设定密度向首页推荐流注入直播卡片
abstract final class RcmdLiveRecommender {
  static const int _maxWatchedRecords = 30;
  static const int _maxLivePagesPerSession = 5;

  static int density = Pref.rcmdLiveDensity;

  static final List<_WatchedVideoProfile> _watched = <_WatchedVideoProfile>[];
  static bool _historySeeded = false;
  static Future<void>? _seedingFuture;

  static final List<_ScoredLiveCandidate> _pool = <_ScoredLiveCandidate>[];
  static final Set<int> _shownRoomIds = <int>{};
  static int _livePage = 1;
  static bool _liveHasMore = true;
  static int _videosSinceLastLive = 0;

  static final RegExp _tokenSplitter = RegExp(
    r'[\s\p{P}\p{S}【】《》「」『』（）()\[\]｜|·•—–\-_/:：,，.。!！?？~～]+',
    unicode: true,
  );
  static final RegExp _watchedNumReg = RegExp(r'([\d.]+)\s*(万|亿)?');

  /// 记录用户观看过的视频信息（新记录置顶，保留最近 30 条）
  static void recordWatchedVideo({
    int? mid,
    String? title,
    String? tname,
  }) {
    final cleanTname = tname?.trim();
    final keywords = _extractKeywords(title, cleanTname);
    if (mid == null && (cleanTname == null || cleanTname.isEmpty) && keywords.isEmpty) {
      return;
    }
    _watched.insert(
      0,
      _WatchedVideoProfile(
        mid: mid,
        tname: cleanTname?.isNotEmpty == true ? cleanTname : null,
        keywords: keywords,
      ),
    );
    if (_watched.length > _maxWatchedRecords) {
      _watched.removeRange(_maxWatchedRecords, _watched.length);
    }
  }

  /// 首页下拉刷新或切换来源/密度时重置本次推荐会话状态
  static void resetSession() {
    _pool.clear();
    _shownRoomIds.clear();
    _livePage = 1;
    _liveHasMore = true;
    final d = density.clamp(4, 30);
    _videosSinceLastLive = d ~/ 2;
  }

  /// 向首页推荐列表按设定密度注入匹配观看偏好的直播卡片
  static Future<List<BaseRcmdVideoItemModel>> injectIntoRcmdList(
    List<BaseRcmdVideoItemModel> items, {
    required bool isRefresh,
  }) async {
    if (!Pref.enableRcmdLive || items.isEmpty) {
      return items;
    }

    final d = density.clamp(4, 30);
    if (isRefresh) {
      resetSession();
    }

    await _ensureHistorySeeded();

    // 估算本批大约需要多少条直播卡片，提前补足候选池
    final estimatedNeed = ((_videosSinceLastLive + items.length) ~/ d) + 1;
    if (_pool.length < estimatedNeed &&
        _liveHasMore &&
        _livePage <= _maxLivePagesPerSession) {
      await _fetchMoreLiveCandidates();
    }

    if (_pool.isEmpty) {
      return items;
    }

    final result = <BaseRcmdVideoItemModel>[];
    for (final item in items) {
      if (item.goto == 'live') {
        final rid = item.param ?? item.aid;
        if (rid != null) {
          _shownRoomIds.add(rid);
        }
        result.add(item);
        _videosSinceLastLive = 0;
        continue;
      }

      result.add(item);
      _videosSinceLastLive++;

      if (_videosSinceLastLive >= d && _pool.isNotEmpty) {
        final candidate = _pool.removeAt(0);
        final rid = candidate.item.roomid;
        if (rid != null) {
          _shownRoomIds.add(rid);
        }
        result.add(_toRcmdVideoItem(candidate));
        _videosSinceLastLive = 0;
      }
    }

    return result;
  }

  /// 冷启动时从账号最近观看历史拉取一次视频画像（仅拉取一次）
  static Future<void> _ensureHistorySeeded() async {
    if (_historySeeded || _watched.isNotEmpty || !Accounts.history.isLogin) {
      return;
    }
    _seedingFuture ??= _seedFromHistory();
    await _seedingFuture;
  }

  static Future<void> _seedFromHistory() async {
    try {
      final res = await UserHttp.historyList(type: 'archive', ps: 20);
      if (res case Success(:final response)) {
        final list = response.list;
        if (list != null && list.isNotEmpty) {
          for (final item in list.reversed) {
            recordWatchedVideo(
              mid: item.authorMid,
              title: item.title,
              tname: item.tagName,
            );
          }
        }
      }
    } catch (_) {
      // 忽略历史拉取异常，退化为直播推荐默认排序
    } finally {
      _historySeeded = true;
      _seedingFuture = null;
    }
  }

  static Future<void> _fetchMoreLiveCandidates() async {
    try {
      final res = await LiveHttp.liveFeedIndex(pn: _livePage);
      if (res case Success(:final response)) {
        _livePage++;
        _liveHasMore = response.hasMore == 1;

        final rawCandidates = <(CardLiveItem, bool)>[];
        final followedList = response.followItem?.cardData?.myIdolV1?.list;
        if (followedList != null) {
          for (final live in followedList) {
            rawCandidates.add((live, true));
          }
        }
        final cardList = response.cardList;
        if (cardList != null) {
          for (final card in cardList) {
            final live = card.cardData?.smallCardV1;
            if (live != null) {
              rawCandidates.add((live, false));
            }
          }
        }

        final existingPoolIds = _pool
            .map((e) => e.item.roomid)
            .whereType<int>()
            .toSet();
        final blackMids = GlobalData().blackMids;

        int order = 0;
        for (final (live, isFollowed) in rawCandidates) {
          final roomid = live.roomid;
          if (roomid == null ||
              _shownRoomIds.contains(roomid) ||
              existingPoolIds.contains(roomid) ||
              (live.title?.trim().isEmpty ?? true)) {
            continue;
          }
          if (live.uid != null && blackMids.contains(live.uid)) {
            continue;
          }
          existingPoolIds.add(roomid);
          _pool.add(_scoreCandidate(live, isFollowed: isFollowed, order: order++));
        }

        _pool.sort((a, b) {
          final cmp = b.score.compareTo(a.score);
          return cmp != 0 ? cmp : a.order.compareTo(b.order);
        });
      } else {
        _liveHasMore = false;
      }
    } catch (_) {
      _liveHasMore = false;
    }
  }

  static _ScoredLiveCandidate _scoreCandidate(
    CardLiveItem item, {
    required bool isFollowed,
    required int order,
  }) {
    double score = 0;
    bool matchedUp = false;
    bool matchedArea = false;
    int matchedKeywords = 0;

    final liveArea = item.areaName?.trim() ?? '';
    final liveAreaLower = liveArea.toLowerCase();
    final liveTitleLower = (item.title ?? '').toLowerCase();
    final liveKeywords = _extractKeywords(item.title, liveArea);

    if (isFollowed) {
      score += 40;
    }

    for (int i = 0; i < _watched.length; i++) {
      final w = _watched[i];
      // 越近观看的视频权重越高（1.0 ~ 0.4）
      final decay = 1.0 - (i / (_maxWatchedRecords * 1.6)).clamp(0.0, 0.6);

      if (w.mid != null && item.uid != null && w.mid == item.uid) {
        score += 100 * decay;
        matchedUp = true;
      }

      final wt = w.tname?.toLowerCase();
      if (wt != null && wt.isNotEmpty && liveAreaLower.isNotEmpty) {
        if (wt == liveAreaLower ||
            wt.contains(liveAreaLower) ||
            liveAreaLower.contains(wt)) {
          score += 35 * decay;
          matchedArea = true;
        }
      }

      if (liveAreaLower.length >= 2 &&
          w.keywords.any((k) => k.contains(liveAreaLower) || liveAreaLower.contains(k))) {
        score += 24 * decay;
        matchedArea = true;
      }

      if (w.keywords.isNotEmpty && liveKeywords.isNotEmpty) {
        int overlap = 0;
        for (final kw in liveKeywords) {
          if (w.keywords.contains(kw)) {
            overlap++;
            if (overlap >= 3) break;
          }
        }
        if (overlap > 0) {
          score += overlap * 12 * decay;
          matchedKeywords += overlap;
        }
      } else if (wt != null && wt.length >= 2 && liveTitleLower.contains(wt)) {
        score += 18 * decay;
        matchedArea = true;
      }
    }

    final String reason;
    if (matchedUp) {
      reason = '常看UP正在直播';
    } else if (matchedArea && liveArea.isNotEmpty) {
      reason = '$liveArea · 相关直播';
    } else if (matchedKeywords > 0) {
      reason = liveArea.isNotEmpty ? '$liveArea · 相关直播' : '根据观看推荐';
    } else if (isFollowed) {
      reason = '关注UP正在直播';
    } else if (liveArea.isNotEmpty) {
      reason = liveArea;
    } else {
      reason = '推荐直播';
    }

    return _ScoredLiveCandidate(
      item: item,
      isFollowed: isFollowed,
      score: score,
      reason: reason,
      order: order,
    );
  }

  static RcmdVideoItemModel _toRcmdVideoItem(_ScoredLiveCandidate candidate) {
    final live = candidate.item;
    final viewCount = _parseWatchedCount(live.watchedShow?.textLarge);
    return RcmdVideoItemModel.fromJson({
      'id': live.roomid,
      'goto': 'live',
      'pic': live.systemCover ?? live.cover ?? '',
      'title': live.title ?? '',
      'duration': 0,
      'is_followed': candidate.isFollowed ? 1 : 0,
      'room_info': {
        'room_id': live.roomid,
        'uid': live.uid,
        'uname': live.uname ?? '',
        'face': live.face,
        'cover': live.systemCover ?? live.cover ?? '',
        'title': live.title ?? '',
      },
      'stat': viewCount != null ? {'view': viewCount} : const <String, dynamic>{},
      'rcmd_reason': {'content': candidate.reason},
    });
  }

  static int? _parseWatchedCount(String? text) {
    if (text == null || text.isEmpty) return null;
    final m = _watchedNumReg.firstMatch(text);
    if (m == null) return null;
    final numVal = double.tryParse(m.group(1) ?? '');
    if (numVal == null) return null;
    return switch (m.group(2)) {
      '万' => (numVal * 10000).round(),
      '亿' => (numVal * 100000000).round(),
      _ => numVal.round(),
    };
  }

  static Set<String> _extractKeywords(String? title, String? tname) {
    final result = <String>{};
    void addTokens(String? raw) {
      if (raw == null || raw.isEmpty) return;
      for (final part in raw.toLowerCase().split(_tokenSplitter)) {
        final s = part.trim();
        if (s.length >= 2) {
          result.add(s);
          // 对较长中文连续片段补抽 2 字滑窗词根，提升与直播标题/分区名的匹配率
          if (s.length > 4 && s.length <= 16 && _isCjk(s.codeUnitAt(0))) {
            for (int i = 0; i <= s.length - 2 && result.length < 24; i += 2) {
              result.add(s.substring(i, i + 2));
            }
          }
        }
        if (result.length >= 24) break;
      }
    }

    addTokens(tname);
    addTokens(title);
    return result;
  }

  static bool _isCjk(int codeUnit) => codeUnit >= 0x4E00 && codeUnit <= 0x9FFF;
}

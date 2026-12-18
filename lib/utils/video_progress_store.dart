
import 'dart:collection';

/// 全局共享的视频播放进度表（按 bvid 索引）。
/// 让刷视频（划走再划回）、重复出现的同一视频以及全屏详情页共用同一个进度条与断点续播位置。
abstract final class VideoProgressStore {
  static const int _maxEntries = 300;
  static final LinkedHashMap<String, Duration> _map =
      LinkedHashMap<String, Duration>();

  static Duration? get(String? bvid) {
    if (bvid == null || bvid.isEmpty) return null;
    final val = _map[bvid];
    if (val != null) {
      // LRU 刷新热度
      _map
        ..remove(bvid)
        ..[bvid] = val;
    }
    return val;
  }

  static void set(
    String? bvid,
    Duration position, {
    Duration? totalDuration,
  }) {
    if (bvid == null || bvid.isEmpty) return;
    if (position < Duration.zero) return;

    // 已经接近播完（距结尾不足 2 秒）时清空进度，下次打开从头播放
    if (totalDuration != null &&
        totalDuration.inSeconds > 5 &&
        position >= totalDuration - const Duration(seconds: 2)) {
      _map.remove(bvid);
      return;
    }

    if (position.inMilliseconds < 500) {
      return;
    }

    _map
      ..remove(bvid)
      ..[bvid] = position;

    while (_map.length > _maxEntries) {
      _map.remove(_map.keys.first);
    }
  }

  static void clear(String? bvid) {
    if (bvid == null || bvid.isEmpty) return;
    _map.remove(bvid);
  }
}

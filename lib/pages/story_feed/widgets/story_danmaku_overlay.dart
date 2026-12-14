
import 'dart:collection';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/story_feed/controller.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 刷视频轻量弹幕层：复用 PiliPlus 原生 gRPC 弹幕接口与全局弹幕外观配置，
/// 自动随视频播放/暂停/切集同步，不拦截手势。
class StoryDanmakuOverlay extends StatefulWidget {
  const StoryDanmakuOverlay({
    super.key,
    required this.controller,
    required this.cid,
  });

  final StoryFeedController controller;
  final int cid;

  @override
  State<StoryDanmakuOverlay> createState() => _StoryDanmakuOverlayState();
}

class _StoryDanmakuOverlayState extends State<StoryDanmakuOverlay> {
  DanmakuController<DanmakuExtra>? _dmController;
  final Set<int> _requestedSegs = HashSet<int>();
  final Map<int, List<DanmakuElem>> _dmBuckets = HashMap<int, List<DanmakuElem>>();
  int _latestBucket = -1;
  bool _disposed = false;

  late final Worker _posWorker;
  late final Worker _playWorker;
  late final Worker _speedWorker;

  @override
  void initState() {
    super.initState();
    _querySegment(0);

    _posWorker = ever<Duration>(widget.controller.position, _onPosition);
    _playWorker = ever<bool>(widget.controller.isPlaying, (playing) {
      if (_dmController == null) return;
      if (playing) {
        _dmController!.resume();
      } else {
        _dmController!.pause();
      }
    });
    _speedWorker = ever<double>(widget.controller.defaultSpeed, (speed) {
      _dmController?.updateOption(
        DanmakuOptions.get(notFullscreen: false, speed: speed),
      );
    });
  }

  @override
  void didUpdateWidget(covariant StoryDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cid != widget.cid) {
      _dmBuckets.clear();
      _requestedSegs.clear();
      _latestBucket = -1;
      _dmController?.clear();
      _querySegment(0);
    }
  }

  Future<void> _querySegment(int segIdx) async {
    if (_disposed || !_requestedSegs.add(segIdx)) return;
    final currentCid = widget.cid;
    final res = await DmGrpc.dmSegMobile(
      cid: currentCid,
      segmentIndex: segIdx + 1,
    );
    if (_disposed || currentCid != widget.cid) return;

    if (res case Success(:final response)) {
      for (final elem in response.elems) {
        final bucket = elem.progress ~/ 100;
        (_dmBuckets[bucket] ??= <DanmakuElem>[]).add(elem);
      }
    } else {
      _requestedSegs.remove(segIdx);
    }
  }

  void _onPosition(Duration pos) {
    final dm = _dmController;
    if (dm == null ||
        !widget.controller.showDanmaku.value ||
        !widget.controller.isPlaying.value) {
      return;
    }

    final ms = pos.inMilliseconds;
    final bucket = ms ~/ 100;
    if (bucket == _latestBucket) return;

    // 发生大幅拖动或回跳时清空屏幕上旧弹幕
    if (_latestBucket != -1 && (bucket - _latestBucket).abs() > 25) {
      dm.clear();
    }
    _latestBucket = bucket;

    final segIdx = DmUtils.calcSegment(ms);
    if (!_requestedSegs.contains(segIdx)) {
      _querySegment(segIdx);
      return;
    }

    final list = _dmBuckets[bucket];
    if (list == null || list.isEmpty) return;

    final blockColorful = DanmakuOptions.blockColorful;
    final minWeight = DanmakuOptions.danmakuWeight;
    for (final e in list) {
      if (e.weight < minWeight || e.mode == 7) continue;
      dm.addDanmaku(
        DanmakuContentItem<DanmakuExtra>(
          e.content,
          color: blockColorful ? Colors.white : DmUtils.decimalToColor(e.color),
          type: DmUtils.getPosition(e.mode),
          isColorful: e.colorful == DmColorfulType.VipGradualColor,
          count: e.count > 1 ? e.count : null,
          extra: VideoDanmaku(
            id: e.id.toInt(),
            mid: e.midHash,
            like: e.likeCount.toInt(),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _posWorker.dispose();
    _playWorker.dispose();
    _speedWorker.dispose();
    _dmBuckets.clear();
    _requestedSegs.clear();
    _dmController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.only(top: topPadding + 48, bottom: 130),
        child: DanmakuScreen<DanmakuExtra>(
          createdController: (e) {
            _dmController = e;
            if (!widget.controller.isPlaying.value) {
              e.pause();
            }
          },
          option: DanmakuOptions.get(
            notFullscreen: false,
            speed: widget.controller.defaultSpeed.value,
          ),
        ),
      ),
    );
  }
}

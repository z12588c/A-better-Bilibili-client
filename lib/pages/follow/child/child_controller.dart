import 'package:PiliPlus/http/follow.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models/common/follow_order_type.dart';
import 'package:PiliPlus/models_new/follow/data.dart';
import 'package:PiliPlus/models_new/follow/list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/follow/controller.dart';
import 'package:get/get.dart';

class FollowChildController
    extends CommonListController<FollowData, FollowItemModel> {
  FollowChildController(this.controller, this.mid, this.tagid);
  final FollowController? controller;
  final int? tagid;
  final int mid;
  int? total;

  final List<FollowItemModel> _rawItems = <FollowItemModel>[];
  bool _hasLoaded = false;

  late final loadSameFollow = controller?.isOwner == false;
  late final Rx<LoadingState<List<FollowItemModel>?>> sameState =
      LoadingState<List<FollowItemModel>?>.loading().obs;

  @override
  void onInit() {
    super.onInit();
    queryData();
    if (loadSameFollow) {
      _loadSameFollow();
    }
  }

  @override
  List<FollowItemModel>? getDataList(FollowData response) {
    total = response.total;
    return response.list;
  }

  @override
  void checkIsEnd(int length) {
    if (total != null && length >= total!) {
      isEnd = true;
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<FollowData> response) {
    final data = response.response;
    total = data.total ?? total;
    if (controller != null) {
      try {
        if (controller!.isOwner &&
            tagid == null &&
            isRefresh &&
            controller!.followState.value.isSuccess) {
          controller!.tabs
            ..[0].count = data.total
            ..refresh();
        }
      } catch (_) {}
    }

    final fetched = data.list;
    if (isRefresh) {
      _rawItems.clear();
      if (fetched != null && fetched.isNotEmpty) {
        _rawItems.addAll(fetched);
      }
    } else if (fetched != null && fetched.isNotEmpty) {
      final existing = _rawItems.map((e) => e.mid).toSet();
      for (final item in fetched) {
        if (existing.add(item.mid)) {
          _rawItems.add(item);
        }
      }
    }

    if (fetched == null || fetched.isEmpty) {
      isEnd = true;
    } else {
      checkIsEnd(_rawItems.length);
    }

    _hasLoaded = true;
    applySortAndPin();
    return true;
  }

  void applySortAndPin() {
    if (!_hasLoaded) return;
    final ctr = controller;
    if (ctr == null || !ctr.isOwner) {
      loadingState.value = Success(List<FollowItemModel>.of(_rawItems));
      return;
    }

    final orderType = ctr.orderType.value;
    final pinLive = ctr.pinLiveTop.value;
    final liveMap = ctr.liveMap;

    if (_rawItems.isEmpty && !(pinLive && tagid == null && liveMap.isNotEmpty)) {
      loadingState.value = const Success(<FollowItemModel>[]);
      return;
    }

    final liveItems = <FollowItemModel>[];
    final normalItems = <FollowItemModel>[];
    final seenMids = <int>{};

    for (final item in _rawItems) {
      seenMids.add(item.mid);
      if (pinLive && liveMap.containsKey(item.mid)) {
        liveItems.add(item);
      } else {
        normalItems.add(item);
      }
    }

    // 「全部关注」中将尚未翻页加载到的正在直播 UP 也一并置顶展示
    if (pinLive && tagid == null && liveMap.isNotEmpty) {
      for (final live in liveMap.values) {
        if (seenMids.add(live.mid)) {
          liveItems.add(
            FollowItemModel(
              mid: live.mid,
              uname: live.uname,
              face: live.face,
              attribute: 2,
              sign: live.title,
            ),
          );
        }
      }
    }

    _sortList(liveItems, orderType);
    _sortList(normalItems, orderType);

    loadingState.value = Success(<FollowItemModel>[
      ...liveItems,
      ...normalItems,
    ]);
  }

  static void _sortList(List<FollowItemModel> list, FollowOrderType orderType) {
    if (list.length <= 1) return;
    switch (orderType) {
      case FollowOrderType.def:
      case FollowOrderType.attention:
        return;
      case FollowOrderType.earliest:
        list.sort((a, b) {
          final am = a.mtime;
          final bm = b.mtime;
          if (am == null && bm == null) return 0;
          if (am == null) return 1;
          if (bm == null) return -1;
          return am.compareTo(bm);
        });
      case FollowOrderType.nameAsc:
        list.sort(
          (a, b) => (a.uname ?? '')
              .toLowerCase()
              .compareTo((b.uname ?? '').toLowerCase()),
        );
      case FollowOrderType.nameDesc:
        list.sort(
          (a, b) => (b.uname ?? '')
              .toLowerCase()
              .compareTo((a.uname ?? '').toLowerCase()),
        );
      case FollowOrderType.mutualFirst:
        list.sort((a, b) {
          final am = a.attribute == 6 ? 1 : 0;
          final bm = b.attribute == 6 ? 1 : 0;
          return bm.compareTo(am);
        });
    }
  }

  @override
  Future<LoadingState<FollowData>> customGetData() {
    if (tagid != null) {
      return MemberHttp.followUpGroup(
        mid: mid,
        tagid: tagid,
        pn: page,
        orderType: controller?.orderType.value.type ?? '',
      );
    }

    return FollowHttp.followings(
      vmid: mid,
      pn: page,
      orderType: controller?.orderType.value.type ?? '',
    );
  }

  @override
  Future<void> onRefresh() {
    controller?.queryLiveFollows();
    return super.onRefresh();
  }

  @override
  Future<void> onReload() {
    _hasLoaded = false;
    _rawItems.clear();
    return super.onReload();
  }

  Future<void> _loadSameFollow() async {
    final res = await UserHttp.sameFollowing(mid: mid);
    if (res case Success(:final response)) {
      sameState.value = Success(response.list);
    }
  }
}

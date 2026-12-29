import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/dynamics.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/follow_order_type.dart';
import 'package:PiliPlus/models/member/tags.dart';
import 'package:PiliPlus/pages/follow/child/child_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class FollowController extends GetxController with GetTickerProviderStateMixin {
  final String tag;
  FollowController(this.tag);

  late final int mid;
  late final RxnString name;
  late final bool isOwner;

  late final Rx<LoadingState> followState = LoadingState.loading().obs;
  late final RxList<MemberTagItemModel> tabs = <MemberTagItemModel>[].obs;
  TabController? tabController;

  late final Rx<FollowOrderType> orderType = Pref.followOrderType.obs;
  late final RxBool pinLiveTop = Pref.followPinLive.obs;
  final RxMap<int, LiveUserItem> liveMap = <int, LiveUserItem>{}.obs;

  void setOrderType(FollowOrderType type) {
    final prev = orderType.value;
    if (prev == type) return;
    orderType.value = type;
    GStorage.setting.put(SettingBoxKey.followOrderType, type.index);
    final needReload = prev.type != type.type;
    for (final e in tabs) {
      try {
        final child = Get.find<FollowChildController>(tag: '$tag${e.tagid}');
        if (needReload) {
          child.onReload();
        } else {
          child.applySortAndPin();
        }
      } catch (_) {}
    }
  }

  void togglePinLiveTop([bool? value]) {
    final next = value ?? !pinLiveTop.value;
    if (pinLiveTop.value == next) return;
    pinLiveTop.value = next;
    GStorage.setting.put(SettingBoxKey.followPinLive, next);
    resortAllTabs();
  }

  void resortAllTabs() {
    for (final e in tabs) {
      try {
        Get.find<FollowChildController>(tag: '$tag${e.tagid}').applySortAndPin();
      } catch (_) {}
    }
  }

  @override
  void onInit() {
    super.onInit();
    final Map? args = Get.arguments;
    final ownerMid = Accounts.main.mid;
    final int? mid = args?['mid'];
    this.mid = mid ?? ownerMid;
    isOwner = ownerMid == this.mid;
    if (isOwner) {
      queryFollowUpTags();
      queryLiveFollows();
    } else {
      final String? name = args?['name'];
      this.name = RxnString(name);
      if (name == null) {
        _queryUserName();
      }
    }
  }


  Future<void> queryLiveFollows() async {
    if (!isOwner) return;
    final res = await DynamicsHttp.followUp();
    if (isClosed) return;
    if (res case Success(:final response)) {
      final items = response.liveUsers?.items;
      liveMap.assignAll({
        if (items != null)
          for (final item in items)
            if (item.roomId != null) item.mid: item,
      });
      resortAllTabs();
    }
  }

  Future<void> _queryUserName() async {
    final res = await MemberHttp.memberCardInfo(mid: mid);
    name.value = res.dataOrNull?.card?.name;
  }

  Future<void> queryFollowUpTags() async {
    final res = await MemberHttp.followUpTags();
    if (res case Success(:final response)) {
      tabs
        ..assign(MemberTagItemModel(name: '全部关注'))
        ..addAll(response);
      onInitTab();
      followState.value = Success(tabs.hashCode);
    } else {
      followState.value = res;
    }
  }

  void onInitTab() {
    int initialIndex = 0;
    if (tabController != null) {
      initialIndex = tabController!.index.clamp(0, tabs.length - 1);
      tabController!.dispose();
    }
    tabController = TabController(
      initialIndex: initialIndex,
      length: tabs.length,
      vsync: this,
    );
  }

  void onCreateFavTag(({int tagid, String tagName}) res) {
    if (isClosed) return;
    if (followState.value.isSuccess) {
      tabs.add(MemberTagItemModel.fromCreate(res));
      onInitTab();
      followState.refresh();
    } else {
      followState.value = LoadingState.loading();
      queryFollowUpTags();
    }
  }

  Future<void> onUpdateTag(MemberTagItemModel item, String tagName) async {
    final res = await MemberHttp.updateFollowTag(item.tagid!, tagName);
    if (res.isSuccess) {
      item.name = tagName;
      tabs.refresh();
      SmartDialog.showToast('修改成功');
    } else {
      res.toast();
    }
  }

  Future<void> onDelTag(int index, int tagid) async {
    final res = await MemberHttp.delFollowTag(tagid);
    if (res.isSuccess) {
      tabs.removeAt(index);
      onInitTab();
      followState.refresh();
      SmartDialog.showToast('删除成功');
    } else {
      res.toast();
    }
  }

  @override
  void onClose() {
    tabController?.dispose();
    tabController = null;
    super.onClose();
  }
}

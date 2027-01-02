import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/rcmd_live_recommender.dart';
import 'package:PiliPlus/utils/recommend_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

List<SettingsModel> get recommendSettings => [
  NormalModel(
    title: '应用官方 B 站默认推荐设置',
    subtitle: '一键恢复贴合原版 B 站的推荐来源、首页直播推送、刷新保留与零门槛过滤',
    leading: const Icon(Icons.restore_outlined),
    onTap: _applyOfficialBilibiliRcmdPreset,
  ),
  NormalModel(
    title: '首页推荐来源',
    getSubtitle: () => Pref.rcmdSource.label,
    leading: const Icon(Icons.swap_horiz_outlined),
    onTap: _showRcmdSourceDialog,
  ),
  SwitchModel(
    title: '首页推送直播',
    subtitle: '开启后首页推荐流按设定密度结合观看偏好推荐直播，关闭则过滤直播',
    leading: const Icon(Icons.live_tv_outlined),
    setKey: SettingBoxKey.enableRcmdLive,
    defaultVal: true,
    onChanged: (value) {
      VideoHttp.enableRcmdLive = value;
      RcmdLiveRecommender.resetSession();
      try {
        Get.find<RcmdController>()
          ..lastRefreshAt = null
          ..onReload();
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  NormalModel(
    title: '首页直播推荐密度',
    getSubtitle: () => '每 ${Pref.rcmdLiveDensity} 个视频推荐 1 个直播',
    leading: const Icon(Icons.tune_outlined),
    onTap: _showRcmdLiveDensityDialog,
  ),
  SwitchModel(
    title: '保留首页推荐刷新',
    subtitle: '下拉刷新时保留上次内容',
    leading: const Icon(Icons.refresh),
    setKey: SettingBoxKey.enableSaveLastData,
    defaultVal: true,
    onChanged: (value) {
      try {
        Get.find<RcmdController>()
          ..enableSaveLastData = value
          ..lastRefreshAt = null;
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  SwitchModel(
    title: '显示上次看到位置提示',
    subtitle: '保留上次推荐时，在上次刷新位置显示提示',
    leading: const Icon(Icons.tips_and_updates_outlined),
    setKey: SettingBoxKey.savedRcmdTip,
    defaultVal: true,
    onChanged: (value) {
      try {
        Get.find<RcmdController>()
          ..savedRcmdTip = value
          ..lastRefreshAt = null;
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  getVideoFilterSelectModel(
    title: '点赞率',
    suffix: '%',
    key: SettingBoxKey.minLikeRatioForRecommend,
    values: [0, 1, 2, 3, 4],
    onChanged: (value) => RecommendFilter.minLikeRatioForRecommend = value,
    filterScope: 'Web推荐、热门、分区',
  ),
  getBanWordModel(
    title: '标题关键词过滤',
    key: SettingBoxKey.banWordForRecommend,
    onChanged: (value) {
      RecommendFilter.rcmdRegExp = value;
      RecommendFilter.enableFilter = value.pattern.isNotEmpty;
    },
    banScope: '推荐、热门、分区、相关视频',
  ),
  getBanWordModel(
    title: '分区关键词过滤',
    key: SettingBoxKey.banWordForZone,
    onChanged: (value) {
      VideoHttp.zoneRegExp = value;
      VideoHttp.enableFilter = value.pattern.isNotEmpty;
    },
    banScope: 'App推荐、热门、分区',
  ),
  getVideoFilterSelectModel(
    title: '视频时长',
    suffix: 's',
    key: SettingBoxKey.minDurationForRcmd,
    values: [0, 30, 60, 90, 120],
    onChanged: (value) => RecommendFilter.minDurationForRcmd = value,
    filterScope: '推荐、相关视频',
  ),
  getVideoFilterSelectModel(
    title: '播放量',
    key: SettingBoxKey.minPlayForRcmd,
    values: [0, 50, 100, 500, 1000],
    onChanged: (value) => RecommendFilter.minPlayForRcmd = value,
    filterScope: '推荐、热门、分区、相关视频',
  ),
  SwitchModel(
    title: '已关注UP豁免推荐过滤',
    subtitle: '推荐中已关注用户发布的内容不会被过滤',
    leading: const Icon(Icons.favorite_border_outlined),
    setKey: SettingBoxKey.exemptFilterForFollowed,
    defaultVal: true,
    onChanged: (value) => RecommendFilter.exemptFilterForFollowed = value,
  ),
  SwitchModel(
    title: '过滤器也应用于详情页相关视频',
    subtitle: '其它（如热门视频、搜索等）均不受过滤器影响，无法豁免相关视频中的已关注UP',
    leading: const Icon(Icons.explore_outlined),
    setKey: SettingBoxKey.applyFilterToRelatedVideos,
    defaultVal: false,
    onChanged: (value) => RecommendFilter.applyFilterToRelatedVideos = value,
  ),
];

Future<void> _showRcmdSourceDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<RcmdSource>(
    context: context,
    builder: (context) => SelectDialog<RcmdSource>(
      title: '首页推荐来源',
      value: Pref.rcmdSource,
      values: RcmdSource.values.map((e) => (e, e.label)).toList(),
      subtitleBuilder: (context, index, type) {
        if (type == .desktop) {
          return const Text(
            '沿用公开的网页推荐接口，按哔哩哔哩官方 Windows 客户端'
            '首页实际发送的参数组合请求，不涉及私有接口与设备指纹',
          );
        }
        return null;
      },
    ),
  );
  if (res != null) {
    _switchRcmdSource(res, setState);
  }
}

void _switchRcmdSource(RcmdSource value, VoidCallback setState) {
  // 同步旧键（旧版本只有 app / web 二选一），保证降级后语义一致
  GStorage.setting
      .put(SettingBoxKey.appRcmd, value == RcmdSource.app)
      .whenComplete(setState);
  GStorage.setting.put(SettingBoxKey.rcmdSource, value.index);
  try {
    Get.find<RcmdController>()
      ..rcmdSource = value
      ..lastRefreshAt = null
      // 用 onReload 而不是 onRefresh：切换来源后不应把旧来源的列表
      // 拼到新来源的数据前面（"保留上次内容"只在同一来源内生效）
      ..onReload();
  } catch (e) {
    if (kDebugMode) debugPrint('$e');
  }
  SmartDialog.showToast('已切换为${value.label}');
}
const List<int> _kRcmdLiveDensityOptions = [6, 8, 10, 12, 16, 20];

Future<void> _showRcmdLiveDensityDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<int>(
    context: context,
    builder: (context) => SelectDialog<int>(
      title: '首页直播推荐密度',
      value: Pref.rcmdLiveDensity,
      values: _kRcmdLiveDensityOptions
          .map((e) => (e, '每 $e 个视频 1 个直播'))
          .toList(),
    ),
  );
  if (res != null) {
    GStorage.setting
        .put(SettingBoxKey.rcmdLiveDensity, res)
        .whenComplete(setState);
    RcmdLiveRecommender.density = res;
    RcmdLiveRecommender.resetSession();
    if (Pref.enableRcmdLive) {
      try {
        Get.find<RcmdController>()
          ..lastRefreshAt = null
          ..onReload();
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    }
    SmartDialog.showToast('已设为每 $res 个视频推荐 1 个直播');
  }
}

Future<void> _applyOfficialBilibiliRcmdPreset(
  BuildContext context,
  VoidCallback setState,
) async {
  final source = Pref.defaultRcmdSource;
  await GStorage.setting.putAll(<String, dynamic>{
    SettingBoxKey.rcmdSource: source.index,
    SettingBoxKey.appRcmd: source == RcmdSource.app,
    SettingBoxKey.enableRcmdLive: true,
    SettingBoxKey.rcmdLiveDensity: 10,
    SettingBoxKey.enableSaveLastData: true,
    SettingBoxKey.savedRcmdTip: true,
    SettingBoxKey.showHotRcmd: true,
    SettingBoxKey.minLikeRatioForRecommend: 0,
    SettingBoxKey.minDurationForRcmd: 0,
    SettingBoxKey.minPlayForRcmd: 0,
    SettingBoxKey.banWordForRecommend: '',
    SettingBoxKey.banWordForZone: '',
    SettingBoxKey.exemptFilterForFollowed: true,
    SettingBoxKey.applyFilterToRelatedVideos: false,
  });

  VideoHttp.enableRcmdLive = true;
  VideoHttp.zoneRegExp = RegExp('', caseSensitive: false);
  VideoHttp.enableFilter = false;
  RcmdLiveRecommender.density = 10;
  RcmdLiveRecommender.resetSession();

  RecommendFilter.minLikeRatioForRecommend = 0;
  RecommendFilter.minDurationForRcmd = 0;
  RecommendFilter.minPlayForRcmd = 0;
  RecommendFilter.rcmdRegExp = RegExp('', caseSensitive: false);
  RecommendFilter.enableFilter = false;
  RecommendFilter.exemptFilterForFollowed = true;
  RecommendFilter.applyFilterToRelatedVideos = false;

  try {
    Get.find<RcmdController>()
      ..rcmdSource = source
      ..enableSaveLastData = true
      ..savedRcmdTip = true
      ..lastRefreshAt = null
      ..onReload();
  } catch (e) {
    if (kDebugMode) debugPrint('$e');
  }

  setState();
  SmartDialog.showToast('已恢复官方 B 站默认推荐设置（${source.label} · 开启直播推荐）');
}

import 'dart:async' show StreamSubscription, Timer;

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/search/article_search_type.dart';
import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/models/common/search/user_search_type.dart';
import 'package:PiliPlus/models/common/search/video_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/search_result/controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/search_ai_helper.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class SearchPanelController<R extends SearchNumData<T>, T>
    extends CommonListController<R, T> {
  SearchPanelController({
    required this.keyword,
    required this.searchType,
    required this.tag,
  });
  final String tag;
  final String keyword;
  final SearchType searchType;
  SearchType get searchType_ => searchType;

  // sort
  // common
  String order = '';

  // video
  VideoDurationType? videoDurationType; // int duration
  VideoZoneType? videoZoneType; // int? tids;
  int? pubBegin;
  int? pubEnd;

  // user
  Rx<UserOrderType>? userOrderType;
  Rx<UserType>? userType;

  // article
  Rx<ArticleZoneType>? articleZoneType; // int? categoryId;

  SearchResultController? searchResultController;

  void onSortSearch({
    bool getBack = true,
    String? label,
  }) {
    if (getBack) Get.back();
    SmartDialog.dismiss();
    if (label != null) {
      SmartDialog.showToast("「$label」的筛选结果");
    }
    SmartDialog.showLoading(msg: 'loading');
    onReload().whenComplete(SmartDialog.dismiss);
  }

  StreamSubscription? _listener;
  StreamSubscription? _filterListener;

  SearchKeywordFilter get activeKeywordFilter =>
      searchResultController?.keywordFilter.value ??
      SearchKeywordFilter.fromRawQuery(keyword);

  void cancelListener() {
    _listener?.cancel();
    _filterListener?.cancel();
  }

  @override
  void onInit() {
    super.onInit();
    try {
      searchResultController = Get.find<SearchResultController>(tag: tag);
      _listener = searchResultController!.toTopIndex.listen((index) {
        if (index == searchType.index) {
          scrollController.animToTop();
        }
      });
      _filterListener = searchResultController!.filterVersion.listen((_) {
        onReload();
      });
    } catch (_) {}
    queryData();
  }

  @override
  List<T>? getDataList(R response) {
    final list = response.list;
    if (list == null || list.isEmpty) return list;
    final filter = activeKeywordFilter;
     if (!filter.hasAdvancedRules) {
      return list;
    }
    return filter.filterList(list);
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<R> response) {
    if (isRefresh) {
      searchResultController?.count[searchType.index] =
          response.response.numResults ?? 0;
    }
    return false;
  }

  String? gaiaVtoken;

  Timer? _timer;
  void _stopTimer() {
    if (_timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  Future<LoadingState<R>> _querySingleKeyword(String queryKeyword) =>
      SearchHttp.searchByType<R>(
        searchType: searchType_,
        keyword: queryKeyword,
        page: page,
        order: order,
        duration: videoDurationType?.index,
        tids: videoZoneType?.tids,
        orderSort: userOrderType?.value.orderSort,
        userType: userType?.value.index,
        categoryId: articleZoneType?.value.categoryId,
        pubBegin: pubBegin,
        pubEnd: pubEnd,
        gaiaVtoken: gaiaVtoken,
        onSuccess: _onSuccess,
      );

   Future<LoadingState<R>> _applyAiFilterIfNeeded(
    LoadingState<R> result,
    SearchKeywordFilter filter,
  ) async {
    if (!filter.useAiFilter) {
      return result;
    }
    if (!SearchAiHelper.isConfigured) {
      searchResultController?.aiStatusError.value = true;
      searchResultController?.aiStatusText.value = 'AI 未配置 Key';
      return result;
    }
    if (result case Success<R>(:final response)) {
      final rawList = response.list;
      if (rawList != null && rawList.length > 1) {
        final preFiltered = filter.filterList(rawList);
        if (preFiltered.length > 1) {
          searchResultController?.aiStatusError.value = false;
          searchResultController?.aiStatusText.value =
              'AI 筛选中 (${SearchAiHelper.effectiveFilterModelLabel})...';
          final aiRes = await SearchAiHelper.filterAndRankItems(
            preFiltered,
            filter,
          );
          response.list = aiRes.items;
          if (aiRes.error != null) {
            searchResultController?.aiStatusError.value = !aiRes.usedAi;
            searchResultController?.aiStatusText.value = aiRes.usedAi
                ? 'AI 已核验 (${aiRes.error})'
                : 'AI 失败: ${aiRes.error}';
          } else if (aiRes.usedAi) {
            searchResultController?.aiStatusError.value = false;
            searchResultController?.aiStatusText.value =
                'AI 已过滤 ${aiRes.keptCount}/${aiRes.totalCount} (${aiRes.model})';
          }
        }
      }
    }
    return result;
  }

    @override
  Future<LoadingState<R>> customGetData() async {
     final filter = activeKeywordFilter;
      final queries = filter.toApiQueries();
    if (queries.isEmpty) {
       return _applyAiFilterIfNeeded(
        await _querySingleKeyword(keyword),
        filter,
      );
    }
    if (queries.length == 1) {
       return _applyAiFilterIfNeeded(
        await _querySingleKeyword(queries.first),
        filter,
      );
    }
     // 当存在多个「含有某个关键词」（OR）组合查询时，并发拉取并交叉去重合并结果
    final responses = await Future.wait(queries.map(_querySingleKeyword));
    R? base;
    final lists = <List<T>>[];
    int totalNum = 0;
    for (final res in responses) {
      if (res case Success<R>(:final response)) {
        base ??= response;
        totalNum += response.numResults ?? 0;
        if (response.list != null && response.list!.isNotEmpty) {
          lists.add(response.list!);
        }
      }
    }
    if (base == null) {
      return responses.first;
    }
    final merged = <T>[];
    final seen = <Object>{};
    final maxLen = lists.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    for (var i = 0; i < maxLen; i++) {
      for (final l in lists) {
        if (i >= l.length) continue;
        final item = l[i];
        final key = item is SearchVideoItemModel
            ? (item.bvid ?? item.aid ?? item)
            : (item is SearchUserItemModel
                ? (item.mid ?? item)
                : (item is SearchLiveItemModel
                    ? (item.roomid ?? item)
                    : (item is SearchArticleItemModel
                        ? (item.id ?? item)
                        : item)));
        if (key != null && seen.add(key)) {
          merged.add(item);
        }
      }
    }
    base
      ..list = merged
      ..numResults = totalNum;
    return _applyAiFilterIfNeeded(Success<R>(base), filter);
  }

  void _onSuccess(String gaiaVtoken) {
    this.gaiaVtoken = gaiaVtoken;
    SmartDialog.showLoading(onDismiss: _stopTimer);
    _timer = Timer(const Duration(milliseconds: 500), _onRequery);
  }

  void _onRequery() {
    _stopTimer();
    SmartDialog.dismiss(status: .loading);
    if (!isClosed) queryData(page == 1);
  }

  @override
  Future<void> onReload() {
    scrollController.jumpToTop();
    return super.onReload();
  }

  @override
  void onClose() {
    cancelListener();
    _stopTimer();
    super.onClose();
  }
}

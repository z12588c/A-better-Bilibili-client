import 'dart:async';

import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/search/suggest.dart';
import 'package:PiliPlus/models_new/search/search_rcmd/data.dart';
import 'package:PiliPlus/models_new/search/search_trending/data.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/pages/search/widgets/search_filter_dialog.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stream_transform/stream_transform.dart';

mixin DebounceStreamMixin<T> {
  final Duration duration = const Duration(milliseconds: 200);
  StreamController<T>? ctr;
  StreamSubscription<T>? _sub;
  void onValueChanged(T value);

  void subInit() {
    _sub = (ctr = StreamController<T>()).stream
        .debounce(duration, trailing: true)
        .listen(onValueChanged);
  }

  void subDispose() {
    _sub?.cancel();
    ctr?.close();
    _sub = null;
    ctr = null;
  }
}

abstract class DebounceStreamState<T extends StatefulWidget, S> extends State<T>
    with DebounceStreamMixin<S> {
  @override
  void dispose() {
    subDispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    subInit();
  }
}

class BaseSearchController extends GetxController {
  final historyList = List<String>.from(
    GStorage.historyWord.get('cacheList') ?? const <String>[],
  ).obs;

  late final Rx<LoadingState<SearchTrendingData>> trendingState;

  final recordSearchHistory = Pref.recordSearchHistory.obs;
  final searchSuggestion = Pref.searchSuggestion;
  final enableTrending = Pref.enableTrending;
  final enableSearchRcmd = Pref.enableSearchRcmd;

  @override
  void onInit() {
    super.onInit();

    if (enableTrending) {
      trendingState = LoadingState<SearchTrendingData>.loading().obs;
      queryTrendingList();
    }
  }

  // 获取热搜关键词
  Future<void> queryTrendingList() async {
    trendingState.value = await SearchHttp.searchTrending(limit: 10);
  }
}

class SSearchController extends GetxController
    with DebounceStreamMixin<String> {
  SSearchController(this.tag);
  final String tag;

  final searchFocusNode = FocusNode();
  final controller = TextEditingController();
  final _baseCtr = Get.putOrFind(BaseSearchController.new);

  String? hintText;

  int initIndex = 0;

  // uid
  final RxBool showUidBtn = false.obs;

  // 高级搜索条件（含全部 / 含某个 / 不含关键词）
  late final Rx<SearchKeywordFilter> keywordFilter =
      SearchKeywordFilter.loadDefault().obs;

  // history
  RxBool get recordSearchHistory => _baseCtr.recordSearchHistory;
  RxList<String> get historyList => _baseCtr.historyList;

  // suggestion
  bool get searchSuggestion => _baseCtr.searchSuggestion;
  late final RxList<SearchSuggestItem> searchSuggestList;

  // trending
  bool get enableTrending => _baseCtr.enableTrending;
  Rx<LoadingState<SearchTrendingData>> get trendingState =>
      _baseCtr.trendingState;

  // rcmd
  bool get enableSearchRcmd => _baseCtr.enableSearchRcmd;
  late final Rx<LoadingState<SearchRcmdData>> recommendData;

  Future<void> Function() get queryTrendingList => _baseCtr.queryTrendingList;

  @override
  void onInit() {
    super.onInit();
    final params = Get.parameters;
    hintText = params['hintText'];
    final text = params['text'];
    if (text != null) {
      controller.text = text;
    }

    if (searchSuggestion) {
      subInit();
      searchSuggestList = <SearchSuggestItem>[].obs;
      if (text != null) onValueChanged(text);
    }

    if (enableSearchRcmd) {
      recommendData = LoadingState<SearchRcmdData>.loading().obs;
      queryRecommendList();
    }
  }

  void validateUid() {
    showUidBtn.value = IdUtils.digitOnlyRegExp.hasMatch(controller.text);
  }

  void onChange(String value) {
    validateUid();
    if (searchSuggestion) {
      if (value.isEmpty) {
        searchSuggestList.clear();
      } else {
        ctr!.add(value);
      }
    }
  }

  void onClear() {
    if (controller.value.text != '') {
      controller.clear();
      if (searchSuggestion) searchSuggestList.clear();
      searchFocusNode.requestFocus();
      showUidBtn.value = false;
    } else {
      Get.back();
    }
  }

  SearchKeywordFilter buildEffectiveFilter() {
    final parsed = SearchKeywordFilter.fromRawQuery(controller.text);
    final saved = keywordFilter.value;
    return SearchKeywordFilter(
      allKeywords: parsed.allKeywords.isNotEmpty
          ? parsed.allKeywords
          : saved.allKeywords,
      anyKeywords: SearchKeywordFilter(
        anyKeywords: parsed.anyKeywords,
      ).mergeWith(SearchKeywordFilter(anyKeywords: saved.anyKeywords)).anyKeywords,
      excludeKeywords: SearchKeywordFilter(
        excludeKeywords: parsed.excludeKeywords,
      ).mergeWith(SearchKeywordFilter(excludeKeywords: saved.excludeKeywords)).excludeKeywords,
      onlyAuthors: SearchKeywordFilter(
        onlyAuthors: parsed.onlyAuthors,
      ).mergeWith(SearchKeywordFilter(onlyAuthors: saved.onlyAuthors)).onlyAuthors,
      excludeReposts: parsed.excludeReposts || saved.excludeReposts,
      naturalIntent: saved.naturalIntent,
      aiSummary: saved.aiSummary,
      useAiFilter: saved.useAiFilter,
    );
  }

  Future<void> openAdvancedFilter(BuildContext context) async {
    searchFocusNode.unfocus();
    final current = buildEffectiveFilter();
    final res = await showSearchKeywordFilterDialog(
      context,
      initialFilter: current,
    );
    if (res == null) return;
    keywordFilter.value = res;
    controller.text = res.allKeywords.join(' ');
    validateUid();
    if (res.hasPositiveKeywords) {
      await submit(overrideFilter: res);
    }
  }

  void clearAdvancedFilter() {
    keywordFilter.value = SearchKeywordFilter(
      allKeywords: keywordFilter.value.allKeywords,
    );
  }

  // 搜索
  Future<void> submit({SearchKeywordFilter? overrideFilter}) async {
    final baseFilter = overrideFilter ?? buildEffectiveFilter();
    if (controller.text.trim().isEmpty && !baseFilter.hasPositiveKeywords) {
      if (hintText.isNullOrEmpty) {
        if (baseFilter.excludeKeywords.isNotEmpty) {
          SmartDialog.showToast('请至少输入一个搜索关键词');
        }
        return;
      }
      controller.text = hintText!;
      validateUid();
    }

    final rawText = controller.text.trim();
    if (rawText.isNotEmpty &&
        await PiliScheme.routePushFromUrl(rawText, selfHandle: true)) {
      return;
    }

    final effectiveFilter = overrideFilter ?? buildEffectiveFilter();
    if (!effectiveFilter.hasPositiveKeywords) {
      SmartDialog.showToast('请至少输入一个搜索关键词');
      return;
    }

    final displayText = effectiveFilter.toDisplayExpression();

    if (recordSearchHistory.value && displayText.isNotEmpty) {
      final index = historyList.indexOf(displayText);
      if (index != 0) {
        if (index != -1) historyList.removeAt(index);
        historyList.insert(0, displayText);
        GStorage.historyWord.put('cacheList', historyList);
      }
    }

    searchFocusNode.unfocus();
    Get.toNamed(
      '/searchResult',
      parameters: {'tag': tag, 'keyword': displayText},
      arguments: {
        'initIndex': initIndex,
        'fromSearch': true,
        'keywordFilter': effectiveFilter,
      },
    )?.then((val) {
      searchFocusNode.requestFocus();
      if (val is bool && val && rawText.isNotEmpty) {
        onValueChanged(rawText);
      }
    });
  }

  Future<void> queryRecommendList() async {
    recommendData.value = await SearchHttp.searchRecommend();
  }

  void onClickKeyword(String keyword, {bool clearSuggest = true}) {
    controller.text = keyword;
    validateUid();

    if (searchSuggestion && clearSuggest) searchSuggestList.clear();
    submit();
  }

  @override
  Future<void> onValueChanged(String value) async {
    final res = await SearchHttp.searchSuggest(term: value);
    if (res case Success(:final response)) {
      if (response.tag?.isNotEmpty == true) {
        searchSuggestList.value = response.tag!;
      }
    }
  }

  void onLongSelect(String word) {
    historyList.remove(word);
    GStorage.historyWord.put('cacheList', historyList);
  }

  void onClearHistory() {
    showConfirmDialog(
      context: Get.context!,
      title: const Text('确定清空搜索历史？'),
      onConfirm: () {
        historyList.clear();
        GStorage.historyWord.delete('cacheList');
      },
    );
  }

  @override
  void onClose() {
    subDispose();
    searchFocusNode.dispose();
    controller.dispose();
    super.onClose();
  }
}

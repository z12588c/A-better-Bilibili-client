import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:get/get.dart';

class SearchResultController extends GetxController {
  String keyword = Get.parameters['keyword'] ?? '';

  late final Rx<SearchKeywordFilter> keywordFilter = Rx<SearchKeywordFilter>(
    _initFilter(),
  );

  final RxInt filterVersion = 0.obs;

  /// 实时反馈 AI 语义过滤调用状态（如「AI 筛选中...」「AI 已精排 6/20 · deepseek-chat」「AI 过滤失败: ...」）
  final RxString aiStatusText = ''.obs;
  final RxBool aiStatusError = false.obs;

  RxList<int> count = List.filled(SearchType.actives.length, -1).obs;

  RxInt toTopIndex = (-1).obs;

  SearchKeywordFilter _initFilter() {
    final argFilter = Get.arguments?['keywordFilter'];
    if (argFilter is SearchKeywordFilter) {
      return argFilter;
    }
    return SearchKeywordFilter.fromRawQuery(keyword)
        .mergeWith(SearchKeywordFilter.loadDefault());
  }

  void updateKeywordFilter(SearchKeywordFilter next) {
    if (!next.hasPositiveKeywords) return;
    keywordFilter.value = next;
    keyword = next.toDisplayExpression();
    aiStatusText.value = '';
    aiStatusError.value = false;
    count.fillRange(0, count.length, -1);
    filterVersion.value++;
  }

  @override
  void onClose() {
    toTopIndex.close();
    filterVersion.close();
    keywordFilter.close();
    aiStatusText.close();
    aiStatusError.close();
    super.onClose();
  }
}

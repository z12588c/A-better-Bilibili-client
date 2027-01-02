import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:get/get.dart';

class SearchResultController extends GetxController {
  String keyword = Get.parameters['keyword'] ?? '';

  late final Rx<SearchKeywordFilter> keywordFilter = Rx<SearchKeywordFilter>(
    _initFilter(),
  );

  final RxInt filterVersion = 0.obs;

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
    count.fillRange(0, count.length, -1);
    filterVersion.value++;
  }

  @override
  void onClose() {
    toTopIndex.close();
    filterVersion.close();
    keywordFilter.close();
    super.onClose();
  }
}

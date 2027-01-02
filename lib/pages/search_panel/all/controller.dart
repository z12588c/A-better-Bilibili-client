import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/models/search/search_esports.dart';
import 'package:PiliPlus/pages/search_panel/video/controller.dart';

class SearchAllController extends SearchVideoController with SearchVideoMixin {
  SearchAllController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  List<SearchUser>? searchUser;
  List<SearchPgcItemModel>? searchMedia;
  List<SearchActivity>? searchActivity;
  SearchEsports? searchEsports;

  @override
  bool customHandleResponse(bool isRefresh, Success<SearchVideoData> response) {
    final res = response.response;
    if (isRefresh) {
      searchType_ = .video;
      final filter = activeKeywordFilter;
      searchUser = res.searchUser
          ?.where((u) => filter.matchesItem(u))
          .toList();
      if (searchUser?.isEmpty == true) searchUser = null;
      searchMedia = res.searchMedia
          ?.where((m) => filter.matchesItem(m))
          .toList();
      if (searchMedia?.isEmpty == true) searchMedia = null;
      searchActivity = res.searchActivity
          ?.where((a) => filter.matchesItem(a))
          .toList();
      if (searchActivity?.isEmpty == true) searchActivity = null;
      searchEsports = res.searchEsports;
    }
    return super.customHandleResponse(isRefresh, response);
  }

  @override
  late var searchType_ = searchType;

  void _computeActualSearchType() {
    if (order.isNotEmpty ||
        videoDurationType != .all ||
        videoZoneType != .all ||
        pubBegin != null ||
        pubEnd != null) {
      searchType_ = .video;
      return;
    }
    searchType_ = .all;
  }

  @override
  Future<void> onRefresh() {
    _computeActualSearchType();
    searchUser = null;
    searchMedia = null;
    searchActivity = null;
    searchEsports = null;
    return super.onRefresh();
  }
}

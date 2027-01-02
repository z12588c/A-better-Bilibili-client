import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/models/common/search/search_type.dart';
import 'package:PiliPlus/pages/search/controller.dart';
import 'package:PiliPlus/pages/search/widgets/search_filter_dialog.dart';
import 'package:PiliPlus/pages/search_panel/all/view.dart';
import 'package:PiliPlus/pages/search_panel/article/view.dart';
import 'package:PiliPlus/pages/search_panel/live/view.dart';
import 'package:PiliPlus/pages/search_panel/pgc/view.dart';
import 'package:PiliPlus/pages/search_panel/user/view.dart';
import 'package:PiliPlus/pages/search_panel/video/view.dart';
import 'package:PiliPlus/pages/search_result/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchResultPage extends StatefulWidget {
  const SearchResultPage({super.key});

  @override
  State<SearchResultPage> createState() => _SearchResultPageState();
}

class _SearchResultPageState extends State<SearchResultPage>
    with SingleTickerProviderStateMixin {
  late SearchResultController _searchResultController;
  late TabController _tabController;
  final String _tag = DateTime.now().millisecondsSinceEpoch.toString();
  final bool _isFromSearch = Get.arguments?['fromSearch'] ?? false;
  SSearchController? sSearchController;

  @override
  void initState() {
    super.initState();
    _searchResultController = Get.put(
      SearchResultController(),
      tag: _tag,
    );

    _tabController = TabController(
      vsync: this,
      initialIndex: Get.arguments?['initIndex'] ?? 0,
      length: SearchType.actives.length,
    );

    if (_isFromSearch) {
      try {
        sSearchController = Get.find<SSearchController>(
          tag: Get.parameters['tag'],
        );
        _tabController.addListener(listener);
      } catch (_) {}
    }
  }

  void listener() {
    sSearchController?.initIndex = _tabController.index;
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(listener)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SimpleScaffold(
      appBar: AppBar(
        shape: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        title: GestureDetector(
          onTap: () {
            if (_isFromSearch) {
              Get.back(result: true);
            } else {
              Get.offNamed(
                '/search',
                parameters: {'text': _searchResultController.keyword},
              );
            }
          },
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: double.infinity,
            child: Obx(() {
              final text = _searchResultController.keywordFilter.value
                  .toDisplayExpression();
              return Text(
                text.isNotEmpty ? text : _searchResultController.keyword,
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              );
            }),
          ),
        ),
        actions: [
          Obx(() {
            final active =
                _searchResultController.keywordFilter.value.hasAdvancedRules;
            return IconButton(
              tooltip: '搜索条件（包含/排除关键词）',
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 21,
                    color: active ? theme.colorScheme.primary : null,
                  ),
                  if (active)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              onPressed: () async {
                final next = await showSearchKeywordFilterDialog(
                  context,
                  initialFilter: _searchResultController.keywordFilter.value,
                );
                if (next != null && next.hasPositiveKeywords) {
                  _searchResultController.updateKeywordFilter(next);
                }
              },
            );
          }),
          const SizedBox(width: 6),
        ],
      ),
      body: ViewSafeArea.horizontal(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TabBar(
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              splashFactory: NoSplash.splashFactory,
              padding: const EdgeInsets.only(top: 4, left: 8, right: 8),
              controller: _tabController,
              tabs: SearchType.actives
                  .map(
                    (item) => Obx(
                      () {
                        int count = _searchResultController.count[item.index];
                        return Tab(
                          text:
                              '${item.label}${count != -1 ? ' ${count > 99 ? '99+' : count}' : ''}',
                        );
                      },
                    ),
                  )
                  .toList(),
              isScrollable: true,
              indicatorWeight: 0,
              indicatorPadding: const EdgeInsets.symmetric(
                horizontal: 3,
                vertical: 8,
              ),
              indicator: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: const BorderRadius.all(Radius.circular(20)),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              labelColor: theme.colorScheme.onSecondaryContainer,
              labelStyle:
                  TabBarTheme.of(
                    context,
                  ).labelStyle?.copyWith(fontSize: 13) ??
                  const TextStyle(fontSize: 13),
              dividerColor: Colors.transparent,
              dividerHeight: 0,
              unselectedLabelColor: theme.colorScheme.outline,
              tabAlignment: TabAlignment.start,
              onTap: (index) {
                if (!_tabController.indexIsChanging) {
                  if (_searchResultController.toTopIndex.value == index) {
                    _searchResultController.toTopIndex.refresh();
                  } else {
                    _searchResultController.toTopIndex.value = index;
                  }
                }
              },
            ),
            Obx(() {
              final f = _searchResultController.keywordFilter.value;
              final statusText = _searchResultController.aiStatusText.value;
              final isErr = _searchResultController.aiStatusError.value;
              if (!f.hasAdvancedRules) return const SizedBox.shrink();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                child: Row(
                  children: [
                     if (f.useAiFilter) ...[
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          isErr
                              ? Icons.warning_amber_rounded
                              : Icons.auto_awesome_rounded,
                          size: 14,
                          color: isErr
                              ? theme.colorScheme.error
                              : theme.colorScheme.primary,
                        ),
                        backgroundColor: (isErr
                                ? theme.colorScheme.errorContainer
                                : theme.colorScheme.primaryContainer)
                            .withValues(alpha: 0.48),
                        label: Text(
                          statusText.isNotEmpty ? statusText : 'AI 语义过滤',
                          style: TextStyle(
                            fontSize: 12,
                            color: isErr
                                ? theme.colorScheme.onErrorContainer
                                : theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                   
                    if (f.onlyAuthors.isNotEmpty) ...[
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.person_outline_rounded, size: 14),
                        label: Text(
                          '仅看UP: ${f.onlyAuthors.join(' ')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (f.excludeReposts) ...[
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: theme.colorScheme.errorContainer
                            .withValues(alpha: 0.45),
                        label: Text(
                          '排除转载/切片',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                     if (f.allKeywords.isNotEmpty) ...[
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '含全部: ${f.allKeywords.join(' ')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (f.anyKeywords.isNotEmpty) ...[
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '含任一: ${f.anyKeywords.join(' / ')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (f.excludeKeywords.isNotEmpty)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: theme.colorScheme.errorContainer
                            .withValues(alpha: 0.45),
                        label: Text(
                          '排除: ${f.excludeKeywords.join(' ')}',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                        onPressed: () async {
                          final next = await showSearchKeywordFilterDialog(
                            context,
                            initialFilter: f,
                          );
                          if (next != null && next.hasPositiveKeywords) {
                            _searchResultController.updateKeywordFilter(next);
                          }
                        },
                      ),
                  ],
                ),
              );
            }),
            Expanded(
              child: tabBarView(
                controller: _tabController,
                children: SearchType.actives
                    .map(
                      (item) => switch (item) {
                        .all => SearchAllPanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                        .video => SearchVideoPanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                        .media_bangumi || .media_ft => SearchPgcPanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                        .live_room => SearchLivePanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                        .bili_user => SearchUserPanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                        .article => SearchArticlePanel(
                          tag: _tag,
                          searchType: item,
                          keyword: _searchResultController.keyword,
                        ),
                      },
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

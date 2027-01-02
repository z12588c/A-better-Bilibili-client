import 'dart:convert';

import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/utils/storage.dart';

/// 高级搜索关键词条件（含有全部关键词 / 含有某个关键词 / 不含有关键词 / AI 语义过滤）。
class SearchKeywordFilter {
  const SearchKeywordFilter({
    this.allKeywords = const <String>[],
    this.anyKeywords = const <String>[],
    this.excludeKeywords = const <String>[],
    this.naturalIntent,
    this.aiSummary,
    this.useAiFilter = false,
  });

  static const _kDefaultFilterKey = 'search_default_keyword_filter';

  static final RegExp _splitReg = RegExp(r'[\s,，、;；]+');

  final List<String> allKeywords;
  final List<String> anyKeywords;
  final List<String> excludeKeywords;
  final String? naturalIntent;
  final String? aiSummary;
  final bool useAiFilter;

  bool get isEmpty =>
      allKeywords.isEmpty &&
      anyKeywords.isEmpty &&
      excludeKeywords.isEmpty &&
      !useAiFilter;

  bool get hasPositiveKeywords =>
      allKeywords.isNotEmpty || anyKeywords.isNotEmpty;

  bool get hasAdvancedRules =>
      anyKeywords.isNotEmpty || excludeKeywords.isNotEmpty || useAiFilter;

  SearchKeywordFilter copyWith({
    List<String>? allKeywords,
    List<String>? anyKeywords,
    List<String>? excludeKeywords,
    String? naturalIntent,
    String? aiSummary,
    bool? useAiFilter,
  }) {
    return SearchKeywordFilter(
      allKeywords: allKeywords ?? this.allKeywords,
      anyKeywords: anyKeywords ?? this.anyKeywords,
      excludeKeywords: excludeKeywords ?? this.excludeKeywords,
      naturalIntent: naturalIntent ?? this.naturalIntent,
      aiSummary: aiSummary ?? this.aiSummary,
      useAiFilter: useAiFilter ?? this.useAiFilter,
    );
  }

  /// 将空格或逗号分隔的文本拆分为去重后的关键词列表。
  static List<String> splitKeywords(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const <String>[];
    final seen = <String>{};
    final out = <String>[];
    for (final part in trimmed.split(_splitReg)) {
      final token = part.trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      if (seen.add(lower)) {
        out.add(token);
      }
    }
    return out;
  }

  /// 解析搜索框输入的原始文本，支持内联语法：
  /// - `-排除词` / `－排除词` 解析为不含有关键词
  /// - `词A|词B` / `(词A | 词B)` 解析为含有某个关键词
  /// - 其余空格分词解析为含有全部关键词
  factory SearchKeywordFilter.fromRawQuery(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const SearchKeywordFilter();

    // 规范化全角符号、括号与 `|` 两侧空格，避免往返解析破坏词条
    final normalized = trimmed
        .replaceAll('｜', '|')
        .replaceAll('－', '-')
        .replaceAll('（', ' ')
        .replaceAll('）', ' ')
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .replaceAll(RegExp(r'\s*\|\s*'), '|');

    final all = <String>[];
    final any = <String>[];
    final exclude = <String>[];
    final seenAll = <String>{};
    final seenAny = <String>{};
    final seenEx = <String>{};

    for (final part in normalized.split(RegExp(r'\s+'))) {
      final token = part.trim();
      if (token.isEmpty) continue;
      if (token.startsWith('-') && token.length > 1) {
        final word = token.substring(1).trim();
        if (word.isNotEmpty && seenEx.add(word.toLowerCase())) {
          exclude.add(word);
        }
      } else if (token.contains('|')) {
        for (final sub in token.split('|')) {
          final w = sub.trim();
          if (w.isNotEmpty && seenAny.add(w.toLowerCase())) {
            any.add(w);
          }
        }
      } else {
        if (seenAll.add(token.toLowerCase())) {
          all.add(token);
        }
      }
    }

    return SearchKeywordFilter(
      allKeywords: all,
      anyKeywords: any,
      excludeKeywords: exclude,
    );
  }

  /// 合并附加条件（如默认排除词或弹窗中设置的条件），保留当前主关键词并去重。
  SearchKeywordFilter mergeWith(SearchKeywordFilter other) {
    return SearchKeywordFilter(
      allKeywords: _mergeLists(allKeywords, other.allKeywords),
      anyKeywords: _mergeLists(anyKeywords, other.anyKeywords),
      excludeKeywords: _mergeLists(excludeKeywords, other.excludeKeywords),
      naturalIntent: (naturalIntent != null && naturalIntent!.isNotEmpty)
          ? naturalIntent
          : other.naturalIntent,
      aiSummary: (aiSummary != null && aiSummary!.isNotEmpty)
          ? aiSummary
          : other.aiSummary,
      useAiFilter: useAiFilter || other.useAiFilter,
    );
  }

  static List<String> _mergeLists(List<String> primary, List<String> extra) {
    if (extra.isEmpty) return primary;
    if (primary.isEmpty) return extra;
    final seen = primary.map((e) => e.toLowerCase()).toSet();
    final out = List<String>.from(primary);
    for (final item in extra) {
      if (seen.add(item.toLowerCase())) {
        out.add(item);
      }
    }
    return out;
  }

  /// 生成用于请求 B 站搜索 API 的查询词列表。
  /// - 同时存在 `allKeywords` 与 `anyKeywords` 时，将 `all` 与每个 `any` 组合并发查询（最多 4 组），
  ///   避免只搜 `all` 导致本地按 `any` 过滤时结果全空。
  /// - 仅存在 `allKeywords` 时，以空格拼接发单次请求。
  /// - 仅存在 `anyKeywords` 时，拆分为最多 4 个独立查询词并发拉取后合并。
  List<String> toApiQueries() {
    if (allKeywords.isNotEmpty && anyKeywords.isNotEmpty) {
      final prefix = allKeywords.join(' ');
      return anyKeywords.take(4).map((w) => '$prefix $w').toList();
    }
    if (allKeywords.isNotEmpty) {
      return <String>[allKeywords.join(' ')];
    }
    if (anyKeywords.isNotEmpty) {
      return anyKeywords.take(4).toList();
    }
    return const <String>[];
  }

  /// 生成用于顶部搜索栏 / 历史记录展示的简洁表达式（与 [fromRawQuery] 无损往返）。
  String toDisplayExpression() {
    final parts = <String>[];
    if (allKeywords.isNotEmpty) {
      parts.add(allKeywords.join(' '));
    }
    if (anyKeywords.isNotEmpty) {
      parts.add(anyKeywords.join('|'));
    }
    for (final ex in excludeKeywords) {
      parts.add('-$ex');
    }
    return parts.join(' ');
  }

  bool _isExcluded(String lowerText) {
    for (final ex in excludeKeywords) {
      final exLower = ex.toLowerCase();
      if (exLower.isNotEmpty && lowerText.contains(exLower)) {
        return true;
      }
    }
    return false;
  }

  bool _matchesAny(String lowerText) {
    if (anyKeywords.isEmpty) return true;
    for (final kw in anyKeywords) {
      final kwLower = kw.toLowerCase();
      if (kwLower.isNotEmpty && lowerText.contains(kwLower)) {
        return true;
      }
    }
    return false;
  }

  /// 判断给定文本是否满足当前关键词规则。
  /// - `excludeKeywords` 始终严格排除
  /// - `anyKeywords` 要求至少命中其一
  /// - `allKeywords` 仅在显式要求 [enforceAll] 时严格检查（搜索结果页不强制字面命中全部词，避免误杀 B 站语义/拼音/隐含标签匹配）
  bool matchesText(String text, {bool enforceAll = false}) {
    if (isEmpty) return true;
    final lower = text.toLowerCase();

    if (_isExcluded(lower)) {
      return false;
    }

    if (!_matchesAny(lower)) {
      return false;
    }

    if (enforceAll && allKeywords.length > 1) {
      for (final kw in allKeywords) {
        final kwLower = kw.toLowerCase();
        if (kwLower.isNotEmpty && !lower.contains(kwLower)) {
          return false;
        }
      }
    }

    return true;
  }

  /// 判断任意搜索结果条目是否通过过滤。
  bool matchesItem(dynamic item, {bool enforceAll = false}) {
    if (isEmpty || item == null) return true;
    if (excludeKeywords.isEmpty &&
        anyKeywords.isEmpty &&
        !(enforceAll && allKeywords.length > 1)) {
      return true;
    }
    final text = extractSearchableText(item);
    return matchesText(text, enforceAll: enforceAll);
  }

  /// 对整页搜索结果执行安全过滤：
  /// 1. 严格剔除命中 `excludeKeywords` 的条目；
  /// 2. 优先保留命中 `anyKeywords` 的条目；若按字面匹配 `anyKeywords` 会把整页全部滤空，
  ///    则回退为仅保留排除过滤后的结果（因 API 查询已包含 `anyKeywords`），防止误报空列表。
  List<T> filterList<T>(List<T> items) {
    if (items.isEmpty || (excludeKeywords.isEmpty && anyKeywords.isEmpty)) {
      return items;
    }
    final afterExclude = excludeKeywords.isEmpty
        ? items
        : items
              .where(
                (item) => !_isExcluded(
                  extractSearchableText(item).toLowerCase(),
                ),
              )
              .toList();
    if (afterExclude.isEmpty || anyKeywords.isEmpty) {
      return afterExclude;
    }
    final anyMatched = afterExclude
        .where(
          (item) => _matchesAny(extractSearchableText(item).toLowerCase()),
        )
        .toList();
    return anyMatched.isNotEmpty ? anyMatched : afterExclude;
  }

  static String extractSearchableText(dynamic item) {
    if (item is SearchVideoItemModel) {
      return '${item.title} ${item.desc ?? ''} ${item.tag ?? ''} ${item.owner.name ?? ''}';
    }
    if (item is SearchLiveItemModel) {
      final t = item.title.map((e) => e.text).join();
      return '$t ${item.tags ?? ''} ${item.uname ?? ''} ${item.cateName ?? ''}';
    }
    if (item is SearchPgcItemModel) {
      final t = item.title.map((e) => e.text).join();
      return '$t ${item.orgTitle ?? ''} ${item.desc ?? ''} ${item.styles ?? ''} ${item.cv ?? ''} ${item.staff ?? ''}';
    }
    if (item is SearchUserItemModel) {
      return '${item.uname ?? ''} ${item.usign ?? ''} ${item.verifyInfo ?? ''}';
    }
    if (item is SearchUser) {
      return '${item.uname ?? ''} ${item.usign ?? ''} ${item.verifyInfo ?? ''}';
    }
    if (item is SearchArticleItemModel) {
      final t = item.subTitle ?? item.title.map((e) => e.text).join();
      return '$t ${item.desc ?? ''} ${item.categoryName ?? ''}';
    }
    if (item is SearchActivity) {
      return '${item.title ?? ''} ${item.desc ?? ''} ${item.author ?? ''}';
    }
    return item.toString();
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'all': allKeywords,
    'any': anyKeywords,
    'exclude': excludeKeywords,
    'useAiFilter': useAiFilter,
  };

  factory SearchKeywordFilter.fromJson(Map<String, dynamic> json) {
    List<String> readList(dynamic raw) {
      if (raw is! List) return const <String>[];
      return raw
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return SearchKeywordFilter(
      allKeywords: readList(json['all']),
      anyKeywords: readList(json['any']),
      excludeKeywords: readList(json['exclude']),
      useAiFilter: json['useAiFilter'] == true,
    );
  }

  static SearchKeywordFilter loadDefault() {
    try {
      final raw = GStorage.setting.get(_kDefaultFilterKey);
      if (raw is String && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return SearchKeywordFilter.fromJson(decoded);
        }
      }
    } catch (_) {}
    return const SearchKeywordFilter();
  }

  static Future<void> saveDefault(SearchKeywordFilter filter) async {
    if (filter.isEmpty) {
      await GStorage.setting.delete(_kDefaultFilterKey);
      return;
    }
    await GStorage.setting.put(_kDefaultFilterKey, jsonEncode(filter.toJson()));
  }

  static Future<void> clearDefault() async {
    await GStorage.setting.delete(_kDefaultFilterKey);
  }

  static bool hasDefault() => !loadDefault().isEmpty;
}

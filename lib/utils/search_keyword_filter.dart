import 'dart:convert';

import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/utils/storage.dart';

/// 高级搜索关键词条件（含全部 / 含任一 / 排除词 / 限定UP主 / 排除转载切片 / AI 语义过滤）。
class SearchKeywordFilter {
  const SearchKeywordFilter({
    this.allKeywords = const <String>[],
    this.anyKeywords = const <String>[],
    this.excludeKeywords = const <String>[],
    this.onlyAuthors = const <String>[],
    this.excludeReposts = false,
    this.naturalIntent,
    this.aiSummary,
    this.useAiFilter = false,
  });

  static const _kDefaultFilterKey = 'search_default_keyword_filter';

  static final RegExp _splitReg = RegExp(r'[\s,，、;；]+');

  /// 常见转载/搬运/切片/录播特征词（仅在开启 [excludeReposts] 时额外检测）
  static const List<String> _repostMarkers = <String>[
    '转载',
    '搬运',
    '切片',
    '录播',
    '代投',
    '非本人',
    '授权搬运',
    '熟肉搬运',
    '直播录像',
  ];

  final List<String> allKeywords;
  final List<String> anyKeywords;
  final List<String> excludeKeywords;
  final List<String> onlyAuthors;
  final bool excludeReposts;
  final String? naturalIntent;
  final String? aiSummary;
  final bool useAiFilter;

  bool get isEmpty =>
      allKeywords.isEmpty &&
      anyKeywords.isEmpty &&
      excludeKeywords.isEmpty &&
      onlyAuthors.isEmpty &&
      !excludeReposts &&
      !useAiFilter;

  bool get hasPositiveKeywords =>
      allKeywords.isNotEmpty ||
      anyKeywords.isNotEmpty ||
      onlyAuthors.isNotEmpty;

  bool get hasAdvancedRules =>
      anyKeywords.isNotEmpty ||
      excludeKeywords.isNotEmpty ||
      onlyAuthors.isNotEmpty ||
      excludeReposts ||
      useAiFilter;

  SearchKeywordFilter copyWith({
    List<String>? allKeywords,
    List<String>? anyKeywords,
    List<String>? excludeKeywords,
    List<String>? onlyAuthors,
    bool? excludeReposts,
    String? naturalIntent,
    String? aiSummary,
    bool? useAiFilter,
  }) {
    return SearchKeywordFilter(
      allKeywords: allKeywords ?? this.allKeywords,
      anyKeywords: anyKeywords ?? this.anyKeywords,
      excludeKeywords: excludeKeywords ?? this.excludeKeywords,
      onlyAuthors: onlyAuthors ?? this.onlyAuthors,
      excludeReposts: excludeReposts ?? this.excludeReposts,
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
  /// - `-排除词` / `－排除词` 解析为不含有关键词（若为 `-转载` / `-搬运` / `-切片` 会自动开启 [excludeReposts]）
  /// - `up:名称` / `@名称` 解析为限定 UP 主
  /// - `词A|词B` 解析为含有某个关键词
  /// - 其余空格分词解析为含有全部关键词
  factory SearchKeywordFilter.fromRawQuery(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return const SearchKeywordFilter();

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
    final authors = <String>[];
    var excludeReposts = false;
    final seenAll = <String>{};
    final seenAny = <String>{};
    final seenEx = <String>{};
    final seenAuthors = <String>{};

    for (final part in normalized.split(RegExp(r'\s+'))) {
      final token = part.trim();
      if (token.isEmpty) continue;
      if (token.startsWith('-') && token.length > 1) {
        final word = token.substring(1).trim();
        if (word.isNotEmpty) {
          if (word.contains('转载') ||
              word.contains('搬运') ||
              word.contains('切片') ||
              word.contains('录播')) {
            excludeReposts = true;
          }
          if (seenEx.add(word.toLowerCase())) {
            exclude.add(word);
          }
        }
      } else if ((token.toLowerCase().startsWith('up:') ||
              token.startsWith('up：') ||
              token.startsWith('@')) &&
          token.length > 1) {
        final name = token.startsWith('@')
            ? token.substring(1).trim()
            : token.substring(3).trim();
        if (name.isNotEmpty && seenAuthors.add(name.toLowerCase())) {
          authors.add(name);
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
      onlyAuthors: authors,
      excludeReposts: excludeReposts,
    );
  }

  /// 合并附加条件（如默认排除词或弹窗中设置的条件），保留当前主关键词并去重。
  SearchKeywordFilter mergeWith(SearchKeywordFilter other) {
    return SearchKeywordFilter(
      allKeywords: _mergeLists(allKeywords, other.allKeywords),
      anyKeywords: _mergeLists(anyKeywords, other.anyKeywords),
      excludeKeywords: _mergeLists(excludeKeywords, other.excludeKeywords),
      onlyAuthors: _mergeLists(onlyAuthors, other.onlyAuthors),
      excludeReposts: excludeReposts || other.excludeReposts,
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
  List<String> toApiQueries() {
    final baseParts = <String>[
      ...allKeywords,
      for (final a in onlyAuthors)
        if (!allKeywords.any((k) => k.toLowerCase() == a.toLowerCase())) a,
    ];
    if (baseParts.isNotEmpty && anyKeywords.isNotEmpty) {
      final prefix = baseParts.join(' ');
      return anyKeywords.take(4).map((w) => '$prefix $w').toList();
    }
    if (baseParts.isNotEmpty) {
      return <String>[baseParts.join(' ')];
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
    for (final a in onlyAuthors) {
      parts.add('up:$a');
    }
    for (final ex in excludeKeywords) {
      parts.add('-$ex');
    }
    if (excludeReposts &&
        !excludeKeywords.any(
          (e) => e.contains('转载') || e.contains('搬运') || e.contains('切片'),
        )) {
      parts.add('-转载');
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
    if (excludeReposts) {
      for (final marker in _repostMarkers) {
        if (lowerText.contains(marker)) {
          return true;
        }
      }
    }
    return false;
  }

  bool _matchesAuthor(dynamic item) {
    if (onlyAuthors.isEmpty) return true;
    final author = extractAuthorName(item).toLowerCase();
    if (author.isEmpty) return false;
    for (final target in onlyAuthors) {
      final t = target.toLowerCase();
      if (t.isNotEmpty && (author.contains(t) || t.contains(author))) {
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
    if (!_matchesAuthor(item)) return false;
    if (excludeKeywords.isEmpty &&
        !excludeReposts &&
        anyKeywords.isEmpty &&
        !(enforceAll && allKeywords.length > 1)) {
      return true;
    }
    final text = extractSearchableText(item);
    return matchesText(text, enforceAll: enforceAll);
  }

  /// 对整页搜索结果执行安全过滤：
  /// 1. 若设置了 `onlyAuthors`（限定 UP 主），严格只保留该 UP 主本人的投稿；
  /// 2. 严格剔除命中 `excludeKeywords` 或 `excludeReposts`（转载/搬运/切片/录播）的条目；
  /// 3. 优先保留命中 `anyKeywords` 的条目；若字面匹配 `anyKeywords` 会把整页全部滤空，
  ///    则回退为仅保留排除过滤后的结果。
  List<T> filterList<T>(List<T> items) {
    if (items.isEmpty ||
        (onlyAuthors.isEmpty &&
            excludeKeywords.isEmpty &&
            !excludeReposts &&
            anyKeywords.isEmpty)) {
      return items;
    }
    var current = items;
    if (onlyAuthors.isNotEmpty) {
      current = current.where(_matchesAuthor).toList();
    }
    if (current.isEmpty) return current;

    if (excludeKeywords.isNotEmpty || excludeReposts) {
      current = current
          .where(
            (item) => !_isExcluded(
              extractSearchableText(item).toLowerCase(),
            ),
          )
          .toList();
    }
    if (current.isEmpty || anyKeywords.isEmpty) {
      return current;
    }
    final anyMatched = current
        .where(
          (item) => _matchesAny(extractSearchableText(item).toLowerCase()),
        )
        .toList();
    return anyMatched.isNotEmpty ? anyMatched : current;
  }

  static String extractAuthorName(dynamic item) {
    if (item is SearchVideoItemModel) return item.owner.name ?? '';
    if (item is SearchLiveItemModel) return item.uname ?? '';
    if (item is SearchUserItemModel) return item.uname ?? '';
    if (item is SearchUser) return item.uname ?? '';
    if (item is SearchActivity) return item.author ?? '';
    return '';
  }

  /// 提取带明确字段标签的文本，供 AI 语义精排精确区分 UP主 / 标题 / 标签 / 简介。
  static String extractStructuredText(dynamic item) {
    if (item is SearchVideoItemModel) {
      final parts = <String>[
        if ((item.owner.name ?? '').isNotEmpty) 'UP主:${item.owner.name}',
        '标题:${item.title}',
        if ((item.tag ?? '').isNotEmpty) '标签:${item.tag}',
        if ((item.desc ?? '').isNotEmpty) '简介:${item.desc}',
      ];
      return parts.join(' | ');
    }
    return extractSearchableText(item);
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
    'onlyAuthors': onlyAuthors,
    'excludeReposts': excludeReposts,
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
      onlyAuthors: readList(json['onlyAuthors']),
      excludeReposts: json['excludeReposts'] == true,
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

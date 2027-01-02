import 'package:PiliPlus/utils/search_ai_helper.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// 弹出类似 Pixiv「搜索条件 · 详细设置」的高级关键词设置对话框，集成 AI 自然语言理解、模型选择、UP主限定与排除转载切片。
Future<SearchKeywordFilter?> showSearchKeywordFilterDialog(
  BuildContext context, {
  required SearchKeywordFilter initialFilter,
}) {
  return showDialog<SearchKeywordFilter>(
    context: context,
    builder: (context) => _SearchKeywordFilterDialog(
      initialFilter: initialFilter,
    ),
  );
}

class _SearchKeywordFilterDialog extends StatefulWidget {
  const _SearchKeywordFilterDialog({
    required this.initialFilter,
  });

  final SearchKeywordFilter initialFilter;

  @override
  State<_SearchKeywordFilterDialog> createState() =>
      _SearchKeywordFilterDialogState();
}

class _SearchKeywordFilterDialogState
    extends State<_SearchKeywordFilterDialog> {
  late final TextEditingController _intentCtr;
  late final TextEditingController _allCtr;
  late final TextEditingController _anyCtr;
  late final TextEditingController _excludeCtr;
  late final TextEditingController _authorCtr;
  bool _hasDefault = SearchKeywordFilter.hasDefault();
  bool _excludeReposts = false;
  bool _useAiFilter = false;
  bool _isParsing = false;
  bool _lastParseFailed = false;
  String? _aiSummary;
  late final String _sampleTopic;
  late final String? _sampleAuthor;

  @override
  void initState() {
    super.initState();
    _intentCtr = TextEditingController(
      text: widget.initialFilter.naturalIntent ?? '',
    );
    _allCtr = TextEditingController(
      text: widget.initialFilter.allKeywords.join(' '),
    );
    _anyCtr = TextEditingController(
      text: widget.initialFilter.anyKeywords.join(' '),
    );
    _excludeCtr = TextEditingController(
      text: widget.initialFilter.excludeKeywords.join(' '),
    );
    _authorCtr = TextEditingController(
      text: widget.initialFilter.onlyAuthors.join(' '),
    );
    _excludeReposts = widget.initialFilter.excludeReposts;
    _useAiFilter =
        widget.initialFilter.useAiFilter && SearchAiHelper.isConfigured;
    _aiSummary = widget.initialFilter.aiSummary;
    _sampleTopic = _resolveUserSampleTopic();
    _sampleAuthor = _resolveUserSampleAuthor();
  }

  /// 从当前用户自己的本地搜索历史提取一个干净示例词（不写死任何特定关键词）。
  String _resolveUserSampleTopic() {
    if (widget.initialFilter.allKeywords.isNotEmpty) {
      final first = widget.initialFilter.allKeywords.first.trim();
      if (first.isNotEmpty && first.length <= 12) return first;
    }
    try {
      final raw = GStorage.historyWord.get('cacheList');
      if (raw is List) {
        for (final item in raw) {
          final text = item?.toString().trim() ?? '';
          if (text.isEmpty) continue;
          final parsed = SearchKeywordFilter.fromRawQuery(text);
          if (parsed.allKeywords.isNotEmpty) {
            final word = parsed.allKeywords.first.trim();
            if (word.length >= 2 &&
                word.length <= 12 &&
                !word.toLowerCase().startsWith('bv') &&
                !word.toLowerCase().startsWith('av')) {
              return word;
            }
          }
        }
      }
    } catch (_) {}
    return '';
  }

  /// 从当前用户自己的本地历史或登录信息提取 UP 主示例（无数据时回退通用提示）。
  String? _resolveUserSampleAuthor() {
    if (widget.initialFilter.onlyAuthors.isNotEmpty) {
      return widget.initialFilter.onlyAuthors.first;
    }
    try {
      final raw = GStorage.historyWord.get('cacheList');
      if (raw is List) {
        for (final item in raw) {
          final text = item?.toString().trim() ?? '';
          if (text.isEmpty) continue;
          final parsed = SearchKeywordFilter.fromRawQuery(text);
          if (parsed.onlyAuthors.isNotEmpty) {
            return parsed.onlyAuthors.first;
          }
        }
      }
      final uname = GStorage.userInfo.get('userInfoCache')?.uname?.trim();
      if (uname != null && uname.isNotEmpty && uname.length <= 14) {
        return uname;
      }
    } catch (_) {}
    return null;
  }

  @override
  void dispose() {
    _intentCtr.dispose();
    _allCtr.dispose();
    _anyCtr.dispose();
    _excludeCtr.dispose();
    _authorCtr.dispose();
    super.dispose();
  }

  SearchKeywordFilter _buildCurrentFilter() {
    final intent = _intentCtr.text.trim();
    return SearchKeywordFilter(
      allKeywords: SearchKeywordFilter.splitKeywords(_allCtr.text),
      anyKeywords: SearchKeywordFilter.splitKeywords(_anyCtr.text),
      excludeKeywords: SearchKeywordFilter.splitKeywords(_excludeCtr.text),
      onlyAuthors: SearchKeywordFilter.splitKeywords(_authorCtr.text),
      excludeReposts: _excludeReposts,
      naturalIntent: intent.isNotEmpty ? intent : null,
      aiSummary: _aiSummary,
      useAiFilter: _useAiFilter && SearchAiHelper.isConfigured,
    );
  }

  Future<void> _parseIntent() async {
    final raw = _intentCtr.text.trim();
    if (raw.isEmpty) {
      SmartDialog.showToast('请先输入你想搜索的内容描述');
      return;
    }
    setState(() {
      _isParsing = true;
      _lastParseFailed = false;
    });
    try {
      final result = await SearchAiHelper.parseNaturalQuery(
        raw,
        useAiFilter: _useAiFilter,
      );
      if (!mounted) return;
      _allCtr.text = result.filter.allKeywords.join(' ');
      _anyCtr.text = result.filter.anyKeywords.join(' ');
      _excludeCtr.text = result.filter.excludeKeywords.join(' ');
      _authorCtr.text = result.filter.onlyAuthors.join(' ');
      setState(() {
        _excludeReposts = result.filter.excludeReposts;
        _aiSummary = result.summary;
        _lastParseFailed = result.error != null;
        if (result.usedAi && SearchAiHelper.isConfigured) {
          _useAiFilter = true;
        }
      });
    } finally {
      if (mounted) {
        setState(() => _isParsing = false);
      }
    }
  }

  Future<void> _applyAndClose() async {
    var filter = _buildCurrentFilter();
    if (!filter.hasPositiveKeywords && _intentCtr.text.trim().isNotEmpty) {
      setState(() => _isParsing = true);
      try {
        final parsed = await SearchAiHelper.parseNaturalQuery(
          _intentCtr.text.trim(),
          useAiFilter: _useAiFilter || SearchAiHelper.isConfigured,
        );
        filter = parsed.filter;
      } finally {
        if (mounted) setState(() => _isParsing = false);
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop(filter);
  }

  Future<void> _openAiConfig() async {
    final saved = await SearchAiHelper.showAiConfigDialog(context);
    if (!mounted) return;
    if (saved == true) {
      setState(() {
        if (!SearchAiHelper.isConfigured) {
          _useAiFilter = false;
        }
      });
    }
  }

  Future<void> _saveAsDefault() async {
    final filter = _buildCurrentFilter();
    await SearchKeywordFilter.saveDefault(filter);
    if (!mounted) return;
    setState(() {
      _hasDefault = !filter.isEmpty;
    });
    SmartDialog.showToast(
      filter.isEmpty ? '已清空默认搜索条件' : '已将当前条件设为默认搜索条件',
    );
  }

  void _clearAll() {
    _intentCtr.clear();
    _allCtr.clear();
    _anyCtr.clear();
    _excludeCtr.clear();
    _authorCtr.clear();
    setState(() {
      _excludeReposts = false;
      _aiSummary = null;
      _lastParseFailed = false;
      _useAiFilter = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final aiReady = SearchAiHelper.isConfigured;

    InputDecoration inputDecoration(String hint) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.65),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: cs.primary, width: 1.4),
      ),
    );

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      contentPadding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
      title: Row(
        children: [
          const Expanded(
            child: Text(
              '详细设置',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: '关闭',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // AI 自然语言理解区域
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: cs.primary.withValues(alpha: 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 16,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'AI 智能理解需求',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _openAiConfig,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: Icon(
                            aiReady
                                ? Icons.check_circle_outline_rounded
                                : Icons.tune_rounded,
                            size: 15,
                          ),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 145),
                            child: Text(
                              aiReady
                                  ? '模型: ${SearchAiHelper.modelLabel}'
                                  : '配置 AI / 模型',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _intentCtr,
                      maxLines: 2,
                      minLines: 1,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _parseIntent(),
                      decoration: inputDecoration(
                        _sampleTopic.isNotEmpty
                            ? '描述需求，如：$_sampleTopic 测评或攻略，不要转载和切片'
                            : '描述需求，如：某UP主的测评或攻略，不要转载和切片',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              if (!aiReady) {
                                _openAiConfig();
                                return;
                              }
                              setState(() => _useAiFilter = !_useAiFilter);
                            },
                            child: Row(
                              children: [
                                SizedBox(
                                  height: 28,
                                  child: Switch(
                                    value: _useAiFilter && aiReady,
                                    onChanged: (v) {
                                      if (!aiReady) {
                                        _openAiConfig();
                                        return;
                                      }
                                      setState(() => _useAiFilter = v);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'AI 语义过滤结果',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: _isParsing ? null : _parseIntent,
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          icon: _isParsing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.psychology_alt_rounded,
                                  size: 16,
                                ),
                          label: Text(_isParsing ? '解析中...' : '智能解析'),
                        ),
                      ],
                    ),
                    if (_aiSummary != null && _aiSummary!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: (_lastParseFailed
                                  ? cs.errorContainer
                                  : cs.surface)
                              .withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _aiSummary!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _lastParseFailed
                                ? cs.onErrorContainer
                                : cs.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '含有全部关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              TextField(
                controller: _allCtr,
                textInputAction: TextInputAction.next,
                decoration: inputDecoration('输入核心关键词（空格分隔）'),
              ),
              const SizedBox(height: 10),
              Text(
                '含有某个关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              TextField(
                controller: _anyCtr,
                textInputAction: TextInputAction.next,
                decoration: inputDecoration('输入细分方向或近义词（命中任意一个即可）'),
              ),
              const SizedBox(height: 10),
              Text(
                '限定 UP 主（只看本人投稿）',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              TextField(
                controller: _authorCtr,
                textInputAction: TextInputAction.next,
                decoration: inputDecoration(
                  _sampleAuthor != null
                      ? '如：$_sampleAuthor（只看本人投稿，过滤搬运/切片）'
                      : '输入 UP 主名称（只看本人投稿，过滤搬运/切片）',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '不含有关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              TextField(
                controller: _excludeCtr,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _applyAndClose(),
                decoration: inputDecoration('输入要排除的词条（结果将严格过滤）'),
              ),
              const SizedBox(height: 8),
              FilterChip(
                selected: _excludeReposts,
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.block_rounded, size: 15),
                label: const Text(
                  '排除转载 / 搬运 / 切片 / 录播',
                  style: TextStyle(fontSize: 12.5),
                ),
                onSelected: (v) => setState(() => _excludeReposts = v),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _clearAll,
                    child: const Text('清空检索条件'),
                  ),
                  TextButton.icon(
                    onPressed: _saveAsDefault,
                    icon: Icon(
                      _hasDefault
                          ? Icons.bookmark_added_rounded
                          : Icons.bookmark_add_outlined,
                      size: 16,
                    ),
                    label: Text(_hasDefault ? '更新默认条件' : '设置默认条件'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _isParsing ? null : _applyAndClose,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('应用'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('取消'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

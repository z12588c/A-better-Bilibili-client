import 'package:PiliPlus/utils/search_ai_helper.dart';
import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// 弹出类似 Pixiv「搜索条件 · 详细设置」的高级关键词设置对话框，集成 AI 自然语言理解与语义过滤。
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
  bool _hasDefault = SearchKeywordFilter.hasDefault();
  bool _useAiFilter = false;
  bool _isParsing = false;
  String? _aiSummary;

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
    _useAiFilter =
        widget.initialFilter.useAiFilter && SearchAiHelper.isConfigured;
    _aiSummary = widget.initialFilter.aiSummary;
  }

  @override
  void dispose() {
    _intentCtr.dispose();
    _allCtr.dispose();
    _anyCtr.dispose();
    _excludeCtr.dispose();
    super.dispose();
  }

  SearchKeywordFilter _buildCurrentFilter() {
    final intent = _intentCtr.text.trim();
    return SearchKeywordFilter(
      allKeywords: SearchKeywordFilter.splitKeywords(_allCtr.text),
      anyKeywords: SearchKeywordFilter.splitKeywords(_anyCtr.text),
      excludeKeywords: SearchKeywordFilter.splitKeywords(_excludeCtr.text),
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
    setState(() => _isParsing = true);
    try {
      final result = await SearchAiHelper.parseNaturalQuery(
        raw,
        useAiFilter: _useAiFilter,
      );
      if (!mounted) return;
      _allCtr.text = result.filter.allKeywords.join(' ');
      _anyCtr.text = result.filter.anyKeywords.join(' ');
      _excludeCtr.text = result.filter.excludeKeywords.join(' ');
      setState(() {
        _aiSummary = result.summary;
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
    // 若用户只在 AI 描述框输入了自然语言而未先点「AI 解析」，点「应用」时自动解析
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
    setState(() {
      _aiSummary = null;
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 4),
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
        width: 420,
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
                          label: Text(
                            aiReady ? 'AI 已就绪' : '配置 AI',
                            style: const TextStyle(fontSize: 12),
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
                        '直接描述需求，如：原神妮露实战教学或配队，不要抽卡和剧情',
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
                      Text(
                        _aiSummary!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '含有全部关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _allCtr,
                textInputAction: TextInputAction.next,
                decoration: inputDecoration('输入核心关键词（空格分隔）'),
              ),
              const SizedBox(height: 12),
              Text(
                '含有某个关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _anyCtr,
                textInputAction: TextInputAction.next,
                decoration: inputDecoration('输入细分方向或近义词（命中任意一个即可）'),
              ),
              const SizedBox(height: 12),
              Text(
                '不含有关键词',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _excludeCtr,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _applyAndClose(),
                decoration: inputDecoration('输入要排除的词条（结果将严格过滤）'),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '可用空格分隔多个关键词，或直接在顶部输入自然语言让 AI 自动拆分',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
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

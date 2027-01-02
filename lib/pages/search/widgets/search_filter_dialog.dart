import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// 弹出类似 Pixiv「搜索条件 · 详细设置」的高级关键词设置对话框。
/// 支持：含有全部关键词（AND）、含有某个关键词（OR）、不含有关键词（NOT），以及设为默认条件。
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
  late final TextEditingController _allCtr;
  late final TextEditingController _anyCtr;
  late final TextEditingController _excludeCtr;
  bool _hasDefault = SearchKeywordFilter.hasDefault();

  @override
  void initState() {
    super.initState();
    _allCtr = TextEditingController(
      text: widget.initialFilter.allKeywords.join(' '),
    );
    _anyCtr = TextEditingController(
      text: widget.initialFilter.anyKeywords.join(' '),
    );
    _excludeCtr = TextEditingController(
      text: widget.initialFilter.excludeKeywords.join(' '),
    );
  }

  @override
  void dispose() {
    _allCtr.dispose();
    _anyCtr.dispose();
    _excludeCtr.dispose();
    super.dispose();
  }

  SearchKeywordFilter _buildCurrentFilter() {
    return SearchKeywordFilter(
      allKeywords: SearchKeywordFilter.splitKeywords(_allCtr.text),
      anyKeywords: SearchKeywordFilter.splitKeywords(_anyCtr.text),
      excludeKeywords: SearchKeywordFilter.splitKeywords(_excludeCtr.text),
    );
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
    _allCtr.clear();
    _anyCtr.clear();
    _excludeCtr.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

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
                decoration: inputDecoration('输入关键词（必须同时包含）'),
              ),
              const SizedBox(height: 14),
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
                decoration: inputDecoration('输入关键词（命中任意一个即可）'),
              ),
              const SizedBox(height: 14),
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
                onSubmitted: (_) =>
                    Navigator.of(context).pop(_buildCurrentFilter()),
                decoration: inputDecoration('输入要排除的词条（结果将过滤）'),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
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
                        '您可以用空格键将多个关键词隔开',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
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
                  onPressed: () =>
                      Navigator.of(context).pop(_buildCurrentFilter()),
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

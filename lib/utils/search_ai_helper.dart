import 'dart:convert';

import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class AiParsedSearchResult {
  const AiParsedSearchResult({
    required this.filter,
    required this.summary,
    required this.usedAi,
  });

  final SearchKeywordFilter filter;
  final String summary;
  final bool usedAi;
}

/// 详细搜索 AI 辅助工具：
/// 1. 复用双语字幕翻译的 OpenAI 兼容接口配置（DeepSeek / 硅基流动 / OpenAI / Gemini 等），一次配置全局通用；
/// 2. 支持自然语言意图解析为「含全部 / 含任一 / 排除词」结构化条件（未配置 Key 时自动降级为本地中文意图解析）；
/// 3. 支持对搜索结果页进行 AI 语义过滤与相关性重排。
abstract final class SearchAiHelper {
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 10),
    ),
  );

  static bool get isConfigured => SubtitleTranslator.apiKey.trim().isNotEmpty;

  static String get modelLabel {
    final m = SubtitleTranslator.apiModel.trim();
    return m.isNotEmpty ? m : 'gpt-4o-mini';
  }

  static String _buildEndpoint() {
    final base = SubtitleTranslator.apiBaseUrl.trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final effective = base.isEmpty ? 'https://api.openai.com/v1' : base;
    return effective.endsWith('/chat/completions')
        ? effective
        : '$effective/chat/completions';
  }

  /// 将用户的自然语言需求解析为结构化搜索条件。
  static Future<AiParsedSearchResult> parseNaturalQuery(
    String rawInput, {
    bool useAiFilter = false,
  }) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const AiParsedSearchResult(
        filter: SearchKeywordFilter(),
        summary: '',
        usedAi: false,
      );
    }

    if (isConfigured) {
      try {
        final res = await _dio.post<dynamic>(
          _buildEndpoint(),
          options: Options(
            headers: {
              'Authorization': 'Bearer ${SubtitleTranslator.apiKey.trim()}',
              'Content-Type': 'application/json',
            },
          ),
          data: {
            'model': modelLabel,
            'temperature': 0.1,
            'messages': [
              {
                'role': 'system',
                'content':
                    '你是 B 站视频高级搜索意图解析助手。把用户的中文/外文自然语言搜索需求拆解为精准的 B 站搜索条件，并严格只输出 JSON（不要 Markdown 代码块或多余文字）：\n'
                    '{"all":["核心必含短词1","核心短词2"],"any":["细分方向或近义词1","近义词2"],"exclude":["排除词1","排除词常见变体"],"summary":"用一句话简短说明你理解的搜索意图"}\n'
                    '规则：\n'
                    '1. all 放最核心的主题词（1~3个简短词，适合直接输入 B 站搜索框，不要放长句或助词）；\n'
                    '2. any 放“或者/任一”条件及同义词/细分角度（0~4个短词）；\n'
                    '3. exclude 放用户明确不要/排除的内容，并可适度补充1~2个高频同义变体（如“不要抽卡”可给出["抽卡","十连"]）；\n'
                    '4. 如果用户没有排除需求，exclude 输出空数组 []。',
              },
              {
                'role': 'user',
                'content': trimmed,
              },
            ],
          },
        );

        final data =
            res.data is String ? jsonDecode(res.data as String) : res.data;
        final content =
            (data?['choices']?[0]?['message']?['content'] as String?)?.trim() ??
            '';
        final jsonMap = _extractJsonMap(content);
        if (jsonMap != null) {
          List<String> readList(dynamic v) {
            if (v is! List) return const <String>[];
            final seen = <String>{};
            final out = <String>[];
            for (final item in v) {
              final s = item?.toString().trim() ?? '';
              if (s.isNotEmpty && seen.add(s.toLowerCase())) {
                out.add(s);
              }
            }
            return out;
          }

          final all = readList(jsonMap['all']);
          final any = readList(jsonMap['any']);
          final exclude = readList(jsonMap['exclude']);
          final summary = (jsonMap['summary']?.toString().trim() ?? '');

          if (all.isNotEmpty || any.isNotEmpty || exclude.isNotEmpty) {
            return AiParsedSearchResult(
              filter: SearchKeywordFilter(
                allKeywords: all,
                anyKeywords: any,
                excludeKeywords: exclude,
                naturalIntent: trimmed,
                aiSummary: summary.isNotEmpty ? summary : null,
                useAiFilter: useAiFilter,
              ),
              summary: summary.isNotEmpty
                  ? summary
                  : 'AI 已解析为 ${_formatBrief(all, any, exclude)}',
              usedAi: true,
            );
          }
        }
      } catch (_) {
        // 网络或接口异常时自动降级到本地自然语言解析
      }
    }

    return parseLocalNaturalQuery(trimmed, useAiFilter: useAiFilter);
  }

  /// 本地中文自然语言降级解析（无需 API Key 也能识别“不要/排除/或者/-词”等常见表达）。
  static AiParsedSearchResult parseLocalNaturalQuery(
    String rawInput, {
    bool useAiFilter = false,
  }) {
    var text = rawInput.trim();
    if (text.isEmpty) {
      return const AiParsedSearchResult(
        filter: SearchKeywordFilter(),
        summary: '',
        usedAi: false,
      );
    }

    final exclude = <String>[];
    final seenEx = <String>{};
    void addExclude(String raw) {
      final cleaned = raw
          .replaceAll(RegExp(r'(相关|内容|视频|类|的|等)$'), '')
          .trim();
      for (final part in cleaned.split(RegExp(r'[\s,，、/和与及或]+'))) {
        final w = part.trim();
        if (w.isNotEmpty && seenEx.add(w.toLowerCase())) {
          exclude.add(w);
        }
      }
    }

    // 1. 提取中文排除从句，例如 “，不要抽卡和剧情解说” / “排除广告” / “不含二创”
    final cnExcludeReg = RegExp(
      r'(?:[,，。；;\s]*(?:但是?|但)?(?:不要|排除|不含|不包含|不看|过滤掉?|去掉|屏蔽|除了))\s*([^,，。；;]+)',
    );
    text = text.replaceAllMapped(cnExcludeReg, (m) {
      addExclude(m.group(1) ?? '');
      return ' ';
    });

    // 2. 提取 `-排除词`
    text = text.replaceAllMapped(RegExp(r'(?:^|\s)[-－]([^\s,，。；;]+)'), (m) {
      addExclude(m.group(1) ?? '');
      return ' ';
    });

    // 3. 清理口语前缀/后缀
    text = text
        .replaceAll(RegExp(r'^(?:帮我|请帮我|我想|想|我要|给我)?(?:找一下|找|搜一下|搜|搜索|看看|看)'), '')
        .replaceAll(RegExp(r'(?:的视频|相关视频|的视频教程|的内容)$'), '')
        .replaceAll('｜', '|')
        .replaceAll(RegExp(r'\s*(?:或者|或是|或)\s*'), '|')
        .trim();

    final all = <String>[];
    final any = <String>[];
    final seenAll = <String>{};
    final seenAny = <String>{};

    for (final chunk in text.split(RegExp(r'[\s,，、。；;]+'))) {
      final token = chunk.trim();
      if (token.isEmpty) continue;
      if (token.contains('|')) {
        for (final sub in token.split('|')) {
          final w = sub.replaceAll(RegExp(r'^的|的$'), '').trim();
          if (w.isNotEmpty && seenAny.add(w.toLowerCase())) {
            any.add(w);
          }
        }
      } else {
        final w = token.replaceAll(RegExp(r'^的|的$'), '').trim();
        if (w.isNotEmpty && seenAll.add(w.toLowerCase())) {
          all.add(w);
        }
      }
    }

    final filter = SearchKeywordFilter(
      allKeywords: all,
      anyKeywords: any,
      excludeKeywords: exclude,
      naturalIntent: rawInput.trim(),
      useAiFilter: useAiFilter,
    );
    return AiParsedSearchResult(
      filter: filter,
      summary: '本地规则已解析：${_formatBrief(all, any, exclude)}（配置 AI Key 后支持语义理解）',
      usedAi: false,
    );
  }

  /// 使用 AI 对当前页搜索结果进行语义过滤与相关性重排。
  static Future<List<T>> filterAndRankItems<T>(
    List<T> items,
    SearchKeywordFilter filter,
  ) async {
    if (!isConfigured || !filter.useAiFilter || items.length <= 1) {
      return items;
    }

    const maxBatch = 24;
    final head = items.take(maxBatch).toList();
    final tail = items.length > maxBatch ? items.sublist(maxBatch) : <T>[];

    final listBuf = StringBuffer();
    for (var i = 0; i < head.length; i++) {
      var text = SearchKeywordFilter.extractSearchableText(head[i])
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.length > 110) {
        text = text.substring(0, 110);
      }
      listBuf.writeln('[$i] $text');
    }

    final intentDesc = StringBuffer();
    if (filter.naturalIntent != null && filter.naturalIntent!.isNotEmpty) {
      intentDesc.writeln('用户自然语言需求：${filter.naturalIntent}');
    }
    if (filter.allKeywords.isNotEmpty) {
      intentDesc.writeln('必含主题：${filter.allKeywords.join("、")}');
    }
    if (filter.anyKeywords.isNotEmpty) {
      intentDesc.writeln('希望包含方向（任一即可）：${filter.anyKeywords.join("、")}');
    }
    if (filter.excludeKeywords.isNotEmpty) {
      intentDesc.writeln('必须排除的内容：${filter.excludeKeywords.join("、")}');
    }

    try {
      final res = await _dio.post<dynamic>(
        _buildEndpoint(),
        options: Options(
          headers: {
            'Authorization': 'Bearer ${SubtitleTranslator.apiKey.trim()}',
            'Content-Type': 'application/json',
          },
          receiveTimeout: const Duration(seconds: 12),
        ),
        data: {
          'model': modelLabel,
          'temperature': 0.1,
          'messages': [
            {
              'role': 'system',
              'content':
                  '你是 B 站搜索结果语义精排助手。根据用户的搜索需求，从给定的候选列表 [0..N] 中选出真正符合意图且不触犯排除项的条目索引，按相关性从高到低排序，严格只输出 JSON 整数数组，例如 [3, 0, 5, 1]。不要输出任何解释或 Markdown。若都不符合则输出 []。',
            },
            {
              'role': 'user',
              'content': '$intentDesc\n候选列表：\n$listBuf',
            },
          ],
        },
      );

      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      final content =
          (data?['choices']?[0]?['message']?['content'] as String?)?.trim() ??
          '';
      final match = RegExp(r'\[[\d,\s]*\]').firstMatch(content);
      if (match == null) return items;

      final decoded = jsonDecode(match.group(0)!);
      if (decoded is! List) return items;

      final seen = <int>{};
      final ranked = <T>[];
      for (final rawIdx in decoded) {
        final idx = rawIdx is int ? rawIdx : int.tryParse('$rawIdx');
        if (idx != null && idx >= 0 && idx < head.length && seen.add(idx)) {
          ranked.add(head[idx]);
        }
      }
      // 防止 AI 过于严格导致误清空整个页面：若结果为空则回退原列表
      if (ranked.isEmpty) return items;
      return <T>[...ranked, ...tail];
    } catch (_) {
      return items;
    }
  }

  /// 弹出 AI 接口配置对话框（与双语字幕翻译共用配置，一次设置全局生效）。
  static Future<bool?> showAiConfigDialog(BuildContext context) {
    final baseCtrl = TextEditingController(text: SubtitleTranslator.apiBaseUrl);
    final keyCtrl = TextEditingController(text: SubtitleTranslator.apiKey);
    final modelCtrl = TextEditingController(text: SubtitleTranslator.apiModel);

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'AI 搜索接口设置',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '支持 OpenAI 兼容接口（DeepSeek / 硅基流动 / Gemini / OpenAI），与双语字幕 AI 配置共用。',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: baseCtrl,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL',
                    hintText: '如 https://api.deepseek.com/v1',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API Key',
                    hintText: 'sk-...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: '模型名称',
                    hintText: '如 deepseek-chat / gpt-4o-mini / gemini-2.5-flash',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final base = baseCtrl.text.trim();
              final model = modelCtrl.text.trim();
              SubtitleTranslator.apiBaseUrl =
                  base.isEmpty ? 'https://api.openai.com/v1' : base;
              SubtitleTranslator.apiKey = keyCtrl.text.trim();
              SubtitleTranslator.apiModel =
                  model.isEmpty ? 'gpt-4o-mini' : model;
              Navigator.of(ctx).pop(true);
              SmartDialog.showToast(
                isConfigured ? 'AI 接口配置已保存' : '已清空 AI Key',
              );
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  static Map<String, dynamic>? _extractJsonMap(String raw) {
    if (raw.isEmpty) return null;
    try {
      final direct = jsonDecode(raw);
      if (direct is Map<String, dynamic>) return direct;
    } catch (_) {}
    final match = RegExp(r'\{[\s\S]*\}').firstMatch(raw);
    if (match != null) {
      try {
        final decoded = jsonDecode(match.group(0)!);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return null;
  }

  static String _formatBrief(
    List<String> all,
    List<String> any,
    List<String> exclude,
  ) {
    final parts = <String>[];
    if (all.isNotEmpty) parts.add('必含[${all.join(" ")}]');
    if (any.isNotEmpty) parts.add('任一[${any.join("/")}]');
    if (exclude.isNotEmpty) parts.add('排除[${exclude.join(" ")}]');
    return parts.isEmpty ? '无有效条件' : parts.join(' · ');
  }
}

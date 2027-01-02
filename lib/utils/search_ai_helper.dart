import 'dart:async';
import 'dart:convert';

import 'package:PiliPlus/utils/search_keyword_filter.dart';
import 'package:PiliPlus/utils/search_web_tool.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class AiParsedSearchResult {
  const AiParsedSearchResult({
    required this.filter,
    required this.summary,
    required this.usedAi,
    this.error,
    this.model,
    this.elapsedMs,
  });

  final SearchKeywordFilter filter;
  final String summary;
  final bool usedAi;
  final String? error;
  final String? model;
  final int? elapsedMs;
}

class AiFilterResult<T> {
  const AiFilterResult({
    required this.items,
    required this.usedAi,
    required this.keptCount,
    required this.totalCount,
    this.model,
    this.elapsedMs,
    this.error,
  });

  final List<T> items;
  final bool usedAi;
  final int keptCount;
  final int totalCount;
  final String? model;
  final int? elapsedMs;
  final String? error;
}

class _AiProviderPreset {
  const _AiProviderPreset({
    required this.name,
    required this.baseUrl,
    required this.defaultModel,
    required this.models,
  });

  final String name;
  final String baseUrl;
  final String defaultModel;
  final List<String> models;
}

/// 详细搜索 AI 辅助工具：
/// 1. 复用双语字幕翻译的 OpenAI 兼容接口配置，支持服务商预设、在线拉取模型列表与连接测试；
/// 2. 支持自然语言意图解析为「含全部 / 含任一 / 排除词 / 限定UP主 / 排除转载切片」，并明确展示调用状态或错误原因；
/// 3. 支持带明确 `UP主/标题/标签/简介` 结构的 AI 语义过滤与相关性重排，并在界面实时展示调用结果。
abstract final class SearchAiHelper {
  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 12),
    ),
  );

  static const List<_AiProviderPreset> _presets = <_AiProviderPreset>[
    _AiProviderPreset(
      name: 'DeepSeek',
      baseUrl: 'api.deepseek.com/v1',
      defaultModel: 'deepseek-chat',
      models: <String>['deepseek-chat', 'deepseek-reasoner'],
    ),
    _AiProviderPreset(
      name: '硅基流动',
      baseUrl: 'api.siliconflow.cn/v1',
      defaultModel: 'Qwen/Qwen2.5-7B-Instruct',
      models: <String>[
        'Qwen/Qwen2.5-7B-Instruct',
        'deepseek-ai/DeepSeek-V3',
        'THUDM/glm-4-9b-chat',
      ],
    ),
    _AiProviderPreset(
      name: 'OpenAI',
      baseUrl: 'api.openai.com/v1',
      defaultModel: 'gpt-4o-mini',
      models: <String>['gpt-4o-mini', 'gpt-4.1-mini', 'gpt-4o'],
    ),
    _AiProviderPreset(
      name: 'Gemini 兼容',
      baseUrl: 'generativelanguage.googleapis.com/v1beta/openai',
      defaultModel: 'gemini-4-hydrogen',
      models: <String>[
        'gemini-4-hydrogen',
        'gemini-3.5-flash-lite',
        'gemini-3.1-flash-lite',
        'gemini-2.5-flash-lite',
      ],
    ),
  ];

  static const _kFilterModelKey = 'search_ai_filter_model';

  static bool get isConfigured => SubtitleTranslator.apiKey.trim().isNotEmpty;

  static String _cleanModelId(String raw) {
    var m = raw.trim();
    if (m.startsWith('models/')) {
      m = m.substring('models/'.length);
    }
    return m;
  }

  /// 主模型（用于自然语言意图解析与联网调用）。
  static String get modelLabel {
    final m = _cleanModelId(SubtitleTranslator.apiModel);
    return m.isNotEmpty ? m : 'gpt-4o-mini';
  }

  /// 副模型（用于搜索结果语义筛查与精排，留空则沿用主模型）。
  static String get filterModel => _cleanModelId(
        GStorage.setting.get(_kFilterModelKey, defaultValue: '') as String,
      );

  static set filterModel(String v) =>
      GStorage.setting.put(_kFilterModelKey, _cleanModelId(v));

  static String get effectiveFilterModelLabel =>
      filterModel.isNotEmpty ? filterModel : modelLabel;

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      return Uri.https('api.openai.com', '/v1').toString();
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final slashIdx = trimmed.indexOf('/');
    if (slashIdx == -1) {
      return Uri.https(trimmed).toString();
    }
    return Uri.https(
      trimmed.substring(0, slashIdx),
      trimmed.substring(slashIdx),
    ).toString();
  }

  static String _buildChatEndpoint([String? customBase]) {
    final raw = (customBase ?? SubtitleTranslator.apiBaseUrl).trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final effective = _normalizeBaseUrl(raw);
    return effective.endsWith('/chat/completions')
        ? effective
        : '$effective/chat/completions';
  }

  static String _buildModelsEndpoint(String customBase) {
    var raw = _normalizeBaseUrl(customBase);
    if (raw.endsWith('/chat/completions')) {
      raw = raw.substring(0, raw.length - '/chat/completions'.length);
    }
    return raw.endsWith('/models') ? raw : '$raw/models';
  }

  static String _describeError(Object e) {
    if (e is DioException) {
      final code = e.response?.statusCode;
      final body = e.response?.data;
      String? extractMsg(dynamic obj) {
        if (obj is Map) {
          return obj['error']?['message']?.toString() ??
              obj['message']?.toString();
        }
        if (obj is List && obj.isNotEmpty) {
          return extractMsg(obj.first);
        }
        return null;
      }

      String? apiMsg = extractMsg(body);
      if (apiMsg == null && body is String && body.isNotEmpty) {
        try {
          apiMsg = extractMsg(jsonDecode(body));
        } catch (_) {
          apiMsg = body.length > 100 ? body.substring(0, 100) : body;
        }
      }
      if (code == 503 && (apiMsg == null || apiMsg.isEmpty)) {
        apiMsg = '服务端暂时过载/不可用，请稍后重试或切换其他模型';
      }
      if (code != null) {
        return apiMsg != null && apiMsg.isNotEmpty
            ? 'HTTP $code: $apiMsg'
            : 'HTTP $code';
      }
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return '请求超时';
      }
      return e.message ?? '网络连接失败';
    }
    return e.toString();
  }

  /// 从服务商拉取可用模型列表（OpenAI 兼容 `GET /models`）。
  static Future<({List<String> models, String? error})> fetchAvailableModels({
    required String baseUrl,
    required String apiKey,
  }) async {
    if (apiKey.trim().isEmpty) {
      return (models: const <String>[], error: '请先填写 API Key');
    }
    try {
      final res = await _dio.get<dynamic>(
        _buildModelsEndpoint(baseUrl),
        options: Options(
          headers: {
            'Authorization': 'Bearer ${apiKey.trim()}',
          },
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      final list = data is Map ? data['data'] : null;
      if (list is List) {
        final out = <String>[];
        final seen = <String>{};
        for (final item in list) {
          var id = item is Map ? item['id']?.toString().trim() : null;
          if (id != null && id.startsWith('models/')) {
            id = id.substring('models/'.length);
          }
          if (id != null && id.isNotEmpty && seen.add(id)) {
            out.add(id);
          }
        }
        out.sort();
        if (out.isEmpty) {
          return (models: const <String>[], error: '接口返回模型列表为空');
        }
        return (models: out, error: null);
      }
      return (models: const <String>[], error: '返回格式不支持解析模型列表');
    } catch (e) {
      return (models: const <String>[], error: _describeError(e));
    }
  }

  /// 发送极简测试请求，确认接口 URL、Key 与模型可用。
  static Future<({bool ok, String message})> testConnection({
    required String baseUrl,
    required String apiKey,
    required String model,
  }) async {
    if (apiKey.trim().isEmpty) {
      return (ok: false, message: '请先填写 API Key');
    }
    var useModel = model.trim().isEmpty ? 'gpt-4o-mini' : model.trim();
    if (useModel.startsWith('models/')) {
      useModel = useModel.substring('models/'.length);
    }
    final sw = Stopwatch()..start();
    try {
      final res = await _dio.post<dynamic>(
        _buildChatEndpoint(baseUrl),
        options: Options(
          headers: {
            'Authorization': 'Bearer ${apiKey.trim()}',
            'Content-Type': 'application/json',
          },
          receiveTimeout: const Duration(seconds: 15),
        ),
        data: {
          'model': useModel,
          'max_tokens': 16,
          'temperature': 0,
          'messages': [
            {'role': 'user', 'content': 'Reply OK'},
          ],
        },
      );
      sw.stop();
      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      final content =
          (data?['choices']?[0]?['message']?['content'] as String?)?.trim() ??
          '';
      if (content.isNotEmpty) {
        return (
          ok: true,
          message: '连接成功（$useModel · ${sw.elapsedMilliseconds}ms）',
        );
      }
      return (ok: false, message: '接口返回为空，请检查 Base URL 或模型名');
    } catch (e) {
      return (ok: false, message: '连接失败：${_describeError(e)}');
    }
  }
  /// 从本地搜索历史提取最近 6 个干净兴趣词，用于开放式泛需求参考。
  static List<String> _readRecentHistoryTopics() {
     try {
      final raw = GStorage.historyWord.get('cacheList');
      if (raw is! List) return const <String>[];
      const stopWords = <String>{'推荐', '好玩', '好看', '有趣', '视频', '搞笑', '宝藏'};
      final seen = <String>{};
      final out = <String>[];
      for (final item in raw) {
        final s = item?.toString().trim() ?? '';
        if (s.isEmpty) continue;
        final parsed = SearchKeywordFilter.fromRawQuery(s);
        for (final w in parsed.allKeywords) {
          final clean = w.trim();
          if (clean.length < 2 || clean.length > 14) continue;
          if (stopWords.contains(clean)) continue;
          if (seen.add(clean.toLowerCase())) {
            out.add(clean);
            if (out.length >= 6) return out;
          }
        }
      }
      return out;
    } catch (_) {
      return const <String>[];
     }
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

    String? aiError;
    if (isConfigured) {
      final sw = Stopwatch()..start();
      var webSearchCount = 0;
      try {
        final useWeb = SearchWebTool.enabled;
         final recentTopics = _readRecentHistoryTopics();
        final historyHint = recentTopics.isNotEmpty
            ? '\n【用户近期搜索兴趣参考（仅在用户未指定具体主题的开放式泛需求时作为灵感参考；若用户已明确说出主题/UP主，请完全忽略）】：${recentTopics.join("、")}'
            : '';
        final systemPrompt =
            '你是 B 站视频高级搜索意图解析助手。把用户的自然语言需求转化为真正能在 B 站搜到高质量目标视频的检索条件，最终严格只输出 JSON（不要 Markdown 代码块或多余文字）：\n'
            '{"all":["核心必含实体词"],"any":["具体内容风格或细分方向"],"exclude":["排除词"],"authors":["若指定了某UP主本人则填UP主名"],"excludeReposts":false,"summary":"一句话说明你理解的搜索意图"}\n'
            '规则：\n'
            '1. 严禁把口语动作词或空泛形容词放进 all（例如“帮我/推荐/安利/求/找/想看/视频/合集/好玩/好看/有意思”）。特别注意：在 B 站搜“好玩 推荐”会搜出满屏手游下载盘点，而非有趣的视频！\n'
            '2. 明确主题需求（指定了作品/事件/品类/UP主）：all 放 1~3 个核心实体词（如“某UP主的测评”→all:["某UP主","测评"]），any 放 0~4 个具体细分方向；此时忽略用户历史记录。\n'
            '3. 开放式泛需求（如“推荐好玩的视频”“有什么好看的”“随便看点有趣的”且未指明具体主题）：all 留空 []（或仅选 1 个最契合娱乐向的用户兴趣主题），any 填 3~4 个 B 站真实高热内容词（如“整活”“爆笑”“高能”“脑洞”“沙雕”“名场面”或结合用户兴趣的“二创/整活”）；若用户说“好玩的视频”而非“好玩的游戏”，在 exclude 中排除 ["手游","游戏推荐"] 以防混入手游盘点。\n'
            '4. 若指定某 UP 主本人或说“不要转载/只要本人”，把该 UP 主名填入 authors 并设 excludeReposts: true；若说不要转载/搬运/切片/录播，设 excludeReposts: true 并在 exclude 中补充 ["转载","搬运","切片","录播"]。\n'
            '5. any 中每个词都会被客户端分别发起检索并合并，请确保每个词简短、具体、不重复；无排除词时 exclude 为 []，无指定 UP 主时 authors 为 []。'
            '${useWeb ? '\n6. 如遇到你不确定的新角色、新活动、新梗、新产品或 UP 主别名/全称，请先调用 web_search 工具联网核实后再输出最终 JSON。' : ''}';

        final messages = <Map<String, dynamic>>[
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': '$trimmed$historyHint'},
        ];

        final secondaryModel = effectiveFilterModelLabel;
        final hasDistinctSecondary = secondaryModel != modelLabel;
        var usedSecondary = false;
        var primaryTimedOutFallback = false;

        Future<Map<String, dynamic>?> postMessages({
          bool withTools = false,
          String? useModel,
          Duration? timeout,
        }) async {
          final res = await _dio.post<dynamic>(
            _buildChatEndpoint(),
            options: Options(
              headers: {
                'Authorization': 'Bearer ${SubtitleTranslator.apiKey.trim()}',
                'Content-Type': 'application/json',
              },
              sendTimeout: timeout,
              receiveTimeout: timeout,
            ),
            data: <String, dynamic>{
              'model': useModel ?? modelLabel,
              'temperature': 0.1,
              'messages': messages,
              if (withTools) ...{
                'tools': SearchWebTool.openAiTools,
                'tool_choice': 'auto',
              },
            },
          );
          final data =
              res.data is String ? jsonDecode(res.data as String) : res.data;
          return data is Map<String, dynamic> ? data : null;
        }

        Future<Map<String, dynamic>?> callPrimaryOrFallback({
          required bool withTools,
        }) async {
          if (!hasDistinctSecondary) {
            return postMessages(withTools: withTools, useModel: modelLabel);
          }
          try {
            return await postMessages(
              withTools: withTools,
              useModel: modelLabel,
              timeout: const Duration(seconds: 10),
            ).timeout(const Duration(seconds: 10));
          } on TimeoutException {
            primaryTimedOutFallback = true;
            usedSecondary = true;
            return postMessages(
              withTools: withTools,
              useModel: secondaryModel,
            );
          } on DioException catch (e) {
            final code = e.response?.statusCode;
            if (withTools && (code == 400 || code == 422)) {
              rethrow;
            }
            final isTimeout =
                e.type == DioExceptionType.receiveTimeout ||
                e.type == DioExceptionType.connectionTimeout ||
                e.type == DioExceptionType.sendTimeout;
            if (isTimeout || code == 429 || (code != null && code >= 500)) {
              primaryTimedOutFallback = true;
              usedSecondary = true;
              return postMessages(
                withTools: withTools,
                useModel: secondaryModel,
              );
            }
            rethrow;
          }
        }

        String content = '';
        if (useWeb) {
          var toolFallback = false;
          for (var round = 0; round < 2; round++) {
            Map<String, dynamic>? data;
           try {
              if (round == 0) {
                data = await callPrimaryOrFallback(withTools: true);
              } else {
                if (hasDistinctSecondary) {
                  usedSecondary = true;
                }
                data = await postMessages(
                  withTools: false,
                  useModel: secondaryModel,
                );
              }
            } on DioException catch (e) {
              final code = e.response?.statusCode;
              if (round == 0 && (code == 400 || code == 422)) {
                toolFallback = true;
                break;
              }
              rethrow;
            }
            final msg = data?['choices']?[0]?['message'];
            final toolCalls = msg is Map ? msg['tool_calls'] : null;
            if (toolCalls is List && toolCalls.isNotEmpty) {
              messages.add(Map<String, dynamic>.from(msg as Map));
              for (final rawCall in toolCalls.take(2)) {
                if (rawCall is! Map) continue;
                final callId = rawCall['id']?.toString() ?? 'call_$webSearchCount';
                final fn = rawCall['function'];
                String q = trimmed;
                if (fn is Map) {
                  try {
                    final rawArgs = fn['arguments'];
                    final args = rawArgs is String ? jsonDecode(rawArgs) : rawArgs;
                    if (args is Map &&
                        args['query'] != null &&
                        args['query'].toString().trim().isNotEmpty) {
                      q = args['query'].toString().trim();
                    }
                  } catch (_) {}
                }
                final searchResult = await SearchWebTool.search(q);
                webSearchCount++;
                messages.add({
                  'role': 'tool',
                  'tool_call_id': callId,
                  'content': searchResult,
                });
              }
              continue;
            }
            content = (msg is Map ? msg['content']?.toString() : null)?.trim() ?? '';
            break;
          }
          if (toolFallback) {
            final searchResult = await SearchWebTool.search(trimmed);
            webSearchCount++;
            messages[1] = {
              'role': 'user',
              'content': '$trimmed\n\n【实时联网参考信息】\n$searchResult',
            };
            if (hasDistinctSecondary) {
              usedSecondary = true;
            }
            final data = await postMessages(
              withTools: false,
              useModel: secondaryModel,
            );
            content = (data?['choices']?[0]?['message']?['content'] as String?)
                    ?.trim() ??
                '';
          }
        } else {
          final data = await callPrimaryOrFallback(withTools: false);
          content = (data?['choices']?[0]?['message']?['content'] as String?)
                  ?.trim() ??
              '';
        }
        sw.stop();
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
          final authors = readList(jsonMap['authors']);
          final excludeReposts = jsonMap['excludeReposts'] == true;
          final rawSummary = (jsonMap['summary']?.toString().trim() ?? '');

          if (all.isNotEmpty ||
              any.isNotEmpty ||
              exclude.isNotEmpty ||
              authors.isNotEmpty) {
            final sec = (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);
          final modelTag = primaryTimedOutFallback
                ? '主超时切副:$secondaryModel'
                : (usedSecondary
                      ? '主:$modelLabel→副:$secondaryModel'
                      : modelLabel);
            final webTag = webSearchCount > 0 ? ' · 已联网 $webSearchCount 次' : '';
            final summary = rawSummary.isNotEmpty
                ? '✓ AI 已解析（$modelTag$webTag · ${sec}s）：$rawSummary'
                : '✓ AI 已解析（$modelTag$webTag · ${sec}s）：${_formatBrief(all, any, exclude, authors, excludeReposts)}';
            return AiParsedSearchResult(
              filter: SearchKeywordFilter(
                allKeywords: all,
                anyKeywords: any,
                excludeKeywords: exclude,
                onlyAuthors: authors,
                excludeReposts: excludeReposts,
                naturalIntent: trimmed,
                aiSummary: summary,
                useAiFilter: useAiFilter,
              ),
              summary: summary,
              usedAi: true,
              model: modelLabel,
              elapsedMs: sw.elapsedMilliseconds,
            );
          }
          aiError = 'AI 返回内容无法解析为有效 JSON';
        } else {
          aiError = 'AI 返回格式异常';
        }
      } catch (e) {
        aiError = _describeError(e);
      }
    }

    return parseLocalNaturalQuery(
      trimmed,
      useAiFilter: useAiFilter,
      fallbackError: aiError,
    );
  }

  /// 本地中文自然语言降级解析（支持“不要转载/搬运/切片”、“XXX的测评视频”等常见结构）。
  static AiParsedSearchResult parseLocalNaturalQuery(
    String rawInput, {
    bool useAiFilter = false,
    String? fallbackError,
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
    final authors = <String>[];
    var excludeReposts = false;
    final seenEx = <String>{};
    final seenAuthors = <String>{};

    void addExclude(String raw) {
      final cleaned = raw
          .replaceAll(RegExp(r'(相关|内容|视频|类|的|等)$'), '')
          .trim();
      for (final part in cleaned.split(RegExp(r'[\s,，、/和与及或]+'))) {
        final w = part.replaceAll(RegExp(r'的$'), '').trim();
        if (w.isEmpty) continue;
        if (w.contains('转载') ||
            w.contains('搬运') ||
            w.contains('切片') ||
            w.contains('录播')) {
          excludeReposts = true;
        }
        if (seenEx.add(w.toLowerCase())) {
          exclude.add(w);
        }
      }
    }

    // 1. 提取中文排除从句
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

    // 3. 提取 `up:名称` / `@名称`
    text = text.replaceAllMapped(
      RegExp(r'(?:^|\s)(?:up[:：]|@)([^\s,，。；;]+)', caseSensitive: false),
      (m) {
        final name = (m.group(1) ?? '').trim();
        if (name.isNotEmpty && seenAuthors.add(name.toLowerCase())) {
          authors.add(name);
        }
        return ' ';
      },
    );

    // 4. 清理口语前缀/后缀
    text = text
        .replaceAll(
           RegExp(r'^(?:帮我|请帮我|我想|想|我要|给我)?(?:推荐一下|推荐|安利一下|安利|有没有|有什么|找一下|找|搜一下|搜|搜索|看看|看)'),
      '',
        )
        .replaceAll(RegExp(r'(?:的视频|相关视频|视频|教程视频|的内容)$'), '')
        .replaceAll('｜', '|')
        .replaceAll(RegExp(r'\s*(?:或者|或是|或)\s*'), '|')
        .trim();

   // 5. 拆分中文「A的B」结构（例如“某UP主的测评” -> 拆为 “某UP主” + “测评”）
    final possessiveMatch = RegExp(r'^([^\s,，。；;的]{2,14})的(.+)$').firstMatch(text);
    if (possessiveMatch != null) {
      final left = possessiveMatch.group(1)!.trim();
      final right = possessiveMatch.group(2)!.trim();
      if (excludeReposts && seenAuthors.add(left.toLowerCase())) {
        authors.add(left);
      }
      text = '$left $right';
    }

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
      onlyAuthors: authors,
      excludeReposts: excludeReposts,
      naturalIntent: rawInput.trim(),
      useAiFilter: useAiFilter,
    );

    final brief = _formatBrief(all, any, exclude, authors, excludeReposts);
    final summary = fallbackError != null
        ? '⚠ AI 调用失败（$fallbackError），已降级本地解析：$brief'
        : (isConfigured
              ? '本地解析：$brief'
              : '本地规则已解析：$brief（点击右上角「配置 AI」启用大模型语义理解）');

    return AiParsedSearchResult(
      filter: filter,
      summary: summary,
      usedAi: false,
      error: fallbackError,
    );
  }

  /// 使用 AI 对当前页搜索结果进行语义过滤与相关性重排（返回详细状态以便界面可见）。
  static Future<AiFilterResult<T>> filterAndRankItems<T>(
    List<T> items,
    SearchKeywordFilter filter,
  ) async {
    if (!isConfigured || !filter.useAiFilter || items.length <= 1) {
      return AiFilterResult<T>(
        items: items,
        usedAi: false,
        keptCount: items.length,
        totalCount: items.length,
      );
    }

    const maxBatch = 24;
    final head = items.take(maxBatch).toList();
    final tail = items.length > maxBatch ? items.sublist(maxBatch) : <T>[];

    final listBuf = StringBuffer();
    for (var i = 0; i < head.length; i++) {
      var text = SearchKeywordFilter.extractStructuredText(head[i])
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (text.length > 130) {
        text = text.substring(0, 130);
      }
      listBuf.writeln('[$i] $text');
    }

    final intentDesc = StringBuffer();
    if (filter.naturalIntent != null && filter.naturalIntent!.isNotEmpty) {
      intentDesc.writeln('用户自然语言需求：${filter.naturalIntent}');
    }
    if (filter.onlyAuthors.isNotEmpty) {
      intentDesc.writeln('限定 UP 主（必须为本人投稿）：${filter.onlyAuthors.join("、")}');
    }
    if (filter.allKeywords.isNotEmpty) {
      intentDesc.writeln('必含主题：${filter.allKeywords.join("、")}');
    }
    if (filter.anyKeywords.isNotEmpty) {
      intentDesc.writeln('希望包含方向（任一即可）：${filter.anyKeywords.join("、")}');
    }
    if (filter.excludeReposts) {
      intentDesc.writeln('必须排除转载、搬运、切片、录播、他人二创等非本人原稿视频（请重点核对 UP主 字段）');
    }
    if (filter.excludeKeywords.isNotEmpty) {
      intentDesc.writeln('必须排除的内容：${filter.excludeKeywords.join("、")}');
    }

    final filterModelName = effectiveFilterModelLabel;
    final sw = Stopwatch()..start();
    try {
      final res = await _dio.post<dynamic>(
        _buildChatEndpoint(),
        options: Options(
          headers: {
            'Authorization': 'Bearer ${SubtitleTranslator.apiKey.trim()}',
            'Content-Type': 'application/json',
          },
          receiveTimeout: const Duration(seconds: 15),
        ),
        data: {
          'model': filterModelName,
          'temperature': 0.1,
          'messages': [
            {
              'role': 'system',
              'content':
                   '你是 B 站搜索结果语义精排助手。优先对照「用户自然语言需求」的真实意图（不要机械死抠字面词），逐条检查候选的「UP主、标题、标签、简介」：剔除文不对题、擦边/低质水视频、品类错位（例如用户想看有趣/好玩的视频却混入手游下载盘点）及触犯排除条件（含排除转载/搬运/切片/非本人投稿）的条目，将真正高质量且契合意图的索引按相关性从高到低排序。严格只输出 JSON 整数数组，例如 [3, 0, 5]。不要输出任何解释或 Markdown。若都不符合则输出 []。',
              },
            {
              'role': 'user',
              'content': '$intentDesc\n候选列表：\n$listBuf',
            },
          ],
        },
      );
      sw.stop();

      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      final content =
          (data?['choices']?[0]?['message']?['content'] as String?)?.trim() ??
          '';
      final match = RegExp(r'\[[\d,\s]*\]').firstMatch(content);
      if (match == null) {
        return AiFilterResult<T>(
          items: items,
          usedAi: false,
          keptCount: items.length,
          totalCount: items.length,
          model: filterModelName,
          error: 'AI 返回格式非索引数组',
        );
      }

      final decoded = jsonDecode(match.group(0)!);
      if (decoded is! List) {
        return AiFilterResult<T>(
          items: items,
          usedAi: false,
          keptCount: items.length,
          totalCount: items.length,
          model: filterModelName,
          error: 'AI 返回 JSON 格式异常',
        );
      }

      final seen = <int>{};
      final ranked = <T>[];
      for (final rawIdx in decoded) {
        final idx = rawIdx is int ? rawIdx : int.tryParse('$rawIdx');
        if (idx != null && idx >= 0 && idx < head.length && seen.add(idx)) {
          ranked.add(head[idx]);
        }
      }
      if (ranked.isEmpty) {
        return AiFilterResult<T>(
          items: items,
          usedAi: true,
          keptCount: 0,
          totalCount: head.length,
          model: filterModelName,
          elapsedMs: sw.elapsedMilliseconds,
          error: '本页无完全匹配项，已保留规则结果',
        );
      }
      return AiFilterResult<T>(
        items: <T>[...ranked, ...tail],
        usedAi: true,
        keptCount: ranked.length,
        totalCount: head.length,
        model: filterModelName,
        elapsedMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      return AiFilterResult<T>(
        items: items,
        usedAi: false,
        keptCount: items.length,
        totalCount: items.length,
        model: filterModelName,
        error: _describeError(e),
      );
    }
  }

  /// 弹出 AI 接口配置对话框（支持服务商预设、在线拉取模型选择、自定义模型与连接测试）。
  static Future<bool?> showAiConfigDialog(BuildContext context) {
    final baseCtrl = TextEditingController(text: SubtitleTranslator.apiBaseUrl);
    final keyCtrl = TextEditingController(text: SubtitleTranslator.apiKey);
    final modelCtrl = TextEditingController(text: SubtitleTranslator.apiModel);
    final filterModelCtrl = TextEditingController(text: filterModel);
    final modelFilterCtrl = TextEditingController();

    var fetchedModels = <String>[];
    var selectingFilterModel = false;
    var isFetchingModels = false;
    var isTesting = false;
    String? statusMsg;
    var statusOk = false;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;

          final quickModels = <String>{
            ...fetchedModels,
            for (final p in _presets)
              if (baseCtrl.text.trim().contains(p.baseUrl.split('/').first))
                ...p.models,
            if (modelCtrl.text.trim().isNotEmpty) _cleanModelId(modelCtrl.text),
            if (filterModelCtrl.text.trim().isNotEmpty)
              _cleanModelId(filterModelCtrl.text),
          }.toList();

          return AlertDialog(
            title: const Text(
              'AI 搜索接口与模型设置',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '支持 OpenAI 兼容接口（与双语字幕 AI 配置共用）。可点选服务商预设或拉取可用模型：',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final preset in _presets)
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              preset.name,
                              style: const TextStyle(fontSize: 12),
                            ),
                            onPressed: () {
                              baseCtrl.text = _normalizeBaseUrl(preset.baseUrl);
                              modelCtrl.text = preset.defaultModel;
                              setState(() {
                                fetchedModels = List<String>.from(
                                  preset.models,
                                );
                                statusMsg =
                                    '已套用 ${preset.name} 预设（${preset.defaultModel}）';
                                statusOk = true;
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: baseCtrl,
                      decoration: const InputDecoration(
                        labelText: 'API Base URL',
                        hintText: '如 api.deepseek.com/v1',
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
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: modelCtrl,
                            decoration: const InputDecoration(
                              labelText: '主模型（仅首次理解需求）',
                              hintText: '如 gemini-4-hydrogen / deepseek-chat',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          onPressed: isFetchingModels
                              ? null
                              : () async {
                                  setState(() {
                                    isFetchingModels = true;
                                    statusMsg = '正在拉取可用模型列表...';
                                    statusOk = false;
                                  });
                                  final res = await fetchAvailableModels(
                                    baseUrl: baseCtrl.text,
                                    apiKey: keyCtrl.text,
                                  );
                                  if (!ctx.mounted) return;
                                  setState(() {
                                    isFetchingModels = false;
                                    if (res.models.isNotEmpty) {
                                      fetchedModels = res.models;
                                      if (modelCtrl.text.trim().isEmpty ||
                                          !res.models.contains(
                                            modelCtrl.text.trim(),
                                          )) {
                                        modelCtrl.text = res.models.first;
                                      }
                                      statusMsg =
                                          '已获取 ${res.models.length} 个模型，点击下方可选用';
                                      statusOk = true;
                                    } else {
                                      statusMsg =
                                          '拉取模型失败：${res.error ?? "未知错误"}';
                                      statusOk = false;
                                    }
                                  });
                                },
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 12,
                            ),
                          ),
                          child: isFetchingModels
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  '拉取模型',
                                  style: TextStyle(fontSize: 12),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: filterModelCtrl,
                      decoration: const InputDecoration(
                        labelText: '副模型（后续联网整理与结果筛查，留空则同主模型）',
                        hintText: '推荐轻量便宜模型，如 gemini-3.1-flash-lite',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (quickModels.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            '点选填入：',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            selected: !selectingFilterModel,
                            label: const Text(
                              '主模型',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            onSelected: (_) => setState(
                              () => selectingFilterModel = false,
                            ),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            selected: selectingFilterModel,
                            label: const Text(
                              '副模型（后续）',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            onSelected: (_) => setState(
                              () => selectingFilterModel = true,
                            ),
                          ),
                        ],
                      ),
                      if (quickModels.length > 6) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: modelFilterCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: '筛选模型（共 ${quickModels.length} 个，如 neon / flash / pro）',
                            prefixIcon: const Icon(Icons.search, size: 16),
                            border: const OutlineInputBorder(),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Builder(
                        builder: (_) {
                          final q = modelFilterCtrl.text.trim().toLowerCase();
                          final visibleModels = q.isEmpty
                              ? quickModels
                              : quickModels
                                    .where((m) => m.toLowerCase().contains(q))
                                    .toList();
                          if (visibleModels.isEmpty) {
                            return Text(
                              '未在当前接口返回的 ${quickModels.length} 个模型中找到「$q」（可直接在上方模型名称框手动输入）',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            );
                          }
                          return ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 150),
                            child: SingleChildScrollView(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final m in visibleModels)
                                    ChoiceChip(
                                      visualDensity: VisualDensity.compact,
                                      selected: _cleanModelId(
                                            selectingFilterModel
                                                ? filterModelCtrl.text
                                                : modelCtrl.text,
                                          ) ==
                                          m,
                                      label: Text(
                                        m,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      onSelected: (_) {
                                        if (selectingFilterModel) {
                                          filterModelCtrl.text = m;
                                        } else {
                                          modelCtrl.text = m;
                                        }
                                        setState(() {});
                                      },
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    if (statusMsg != null && statusMsg!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: (statusOk
                                  ? cs.primaryContainer
                                  : cs.errorContainer)
                              .withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          statusMsg!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: statusOk
                                ? cs.onPrimaryContainer
                                : cs.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isTesting
                    ? null
                    : () async {
                        setState(() {
                          isTesting = true;
                          statusMsg = '正在测试连接...';
                          statusOk = false;
                        });
                        final res = await testConnection(
                          baseUrl: baseCtrl.text,
                          apiKey: keyCtrl.text,
                          model: modelCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        setState(() {
                          isTesting = false;
                          statusMsg = res.message;
                          statusOk = res.ok;
                        });
                      },
                child: Text(isTesting ? '测试中...' : '测试连接'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () {
                  final base = baseCtrl.text.trim();
                  final model = _cleanModelId(modelCtrl.text);
                  SubtitleTranslator.apiBaseUrl = _normalizeBaseUrl(base);
                  SubtitleTranslator.apiKey = keyCtrl.text.trim();
                  SubtitleTranslator.apiModel =
                      model.isEmpty ? 'gpt-4o-mini' : model;
                  filterModel = filterModelCtrl.text;
                  Navigator.of(ctx).pop(true);
                  final desc = filterModel.isNotEmpty && filterModel != modelLabel
                      ? '主：$modelLabel / 副：$filterModel'
                      : modelLabel;
                  SmartDialog.showToast(
                    isConfigured ? 'AI 配置已保存（$desc）' : '已清空 AI Key',
                  );
                },
                child: const Text('保存'),
              ),
            ],
          );
        },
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
    List<String> authors,
    bool excludeReposts,
  ) {
    final parts = <String>[];
    if (authors.isNotEmpty) parts.add('仅看UP[${authors.join(" ")}]');
    if (all.isNotEmpty) parts.add('必含[${all.join(" ")}]');
    if (any.isNotEmpty) parts.add('任一[${any.join("/")}]');
    if (excludeReposts) parts.add('排除转载/切片');
    if (exclude.isNotEmpty) parts.add('排除[${exclude.join(" ")}]');
    return parts.isEmpty ? '无有效条件' : parts.join(' · ');
  }
}

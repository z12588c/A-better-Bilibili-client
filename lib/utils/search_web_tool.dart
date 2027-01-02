import 'dart:convert';

import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart';

/// 免费实时联网检索工具（供 AI 详细搜索通过 function calling 或降级上下文调用，无需额外 API Key）。
abstract final class SearchWebTool {
  static const _kEnableWebSearch = 'search_ai_web_search';

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      sendTimeout: const Duration(seconds: 6),
    ),
  );

  static bool get enabled =>
      GStorage.setting.get(_kEnableWebSearch, defaultValue: true) as bool;

  static set enabled(bool v) => GStorage.setting.put(_kEnableWebSearch, v);

  /// OpenAI 兼容 function calling 工具定义。
  static const List<Map<String, dynamic>> openAiTools = <Map<String, dynamic>>[
    {
      'type': 'function',
      'function': {
        'name': 'web_search',
        'description':
            '联网实时搜索 B 站联想词与中文网页摘要，用于确认新角色、新活动、新梗、UP 主全称或常见别名。',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {
              'type': 'string',
              'description': '简短的中文或外文检索词',
            },
          },
          'required': ['query'],
        },
      },
    },
  ];

  static String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Future<List<String>> _fetchBilibiliSuggest(String query) async {
    try {
      final res = await _dio.get<dynamic>(
        Uri.https('s.search.bilibili.com', '/main/suggest', {
          'term': query,
          'main_ver': 'v1',
        }).toString(),
      );
      final data =
          res.data is String ? jsonDecode(res.data as String) : res.data;
      final resultMap = data is Map ? data['result'] : null;
      final tagList = resultMap is Map ? resultMap['tag'] : null;
      final out = <String>[];
      if (tagList is List) {
        for (final item in tagList.take(8)) {
          final v = item is Map ? item['value']?.toString().trim() : null;
          if (v != null && v.isNotEmpty) out.add(v);
        }
      }
      return out;
    } catch (_) {
      return const <String>[];
    }
  }

  static Future<List<String>> _fetchBingSnippets(String query) async {
    try {
      final res = await _dio.get<String>(
        Uri.https('cn.bing.com', '/search', {
          'q': query,
          'setlang': 'zh-Hans',
        }).toString(),
        options: Options(
          responseType: ResponseType.plain,
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
            'Accept-Language': 'zh-CN,zh;q=0.9',
          },
        ),
      );
      final html = res.data ?? '';
      if (html.isEmpty) return const <String>[];
      final out = <String>[];
      final itemReg = RegExp(
        r'<li class="b_algo"[^>]*>([\s\S]*?)</li>',
        caseSensitive: false,
      );
      final titleReg = RegExp(r'<h2[^>]*>([\s\S]*?)</h2>', caseSensitive: false);
      final descReg = RegExp(r'<p[^>]*>([\s\S]*?)</p>', caseSensitive: false);
      for (final m in itemReg.allMatches(html)) {
        final block = m.group(1) ?? '';
        final title = _stripHtml(titleReg.firstMatch(block)?.group(1) ?? '');
        final desc = _stripHtml(descReg.firstMatch(block)?.group(1) ?? '');
        if (title.isEmpty && desc.isEmpty) continue;
        final combined = desc.isNotEmpty ? '$title — $desc' : title;
        out.add(
          combined.length > 140 ? combined.substring(0, 140) : combined,
        );
        if (out.length >= 5) break;
      }
      return out;
    } catch (_) {
      return const <String>[];
    }
  }

  /// 并发拉取 B 站实时联想词与 Bing 中文网页摘要，返回给 AI 模型作为实时参考。
  static Future<String> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return '无查询词';
    final results = await Future.wait<List<String>>([
      _fetchBilibiliSuggest(q),
      _fetchBingSnippets(q),
    ]);
    final suggests = results[0];
    final snippets = results[1];
    final buf = StringBuffer();
    if (suggests.isNotEmpty) {
      buf.writeln('B站实时联想词：${suggests.join("、")}');
    }
    if (snippets.isNotEmpty) {
      buf.writeln('网页实时摘要：');
      for (var i = 0; i < snippets.length; i++) {
        buf.writeln('${i + 1}. ${snippets[i]}');
      }
    }
    return buf.isEmpty ? '未检索到额外网页信息' : buf.toString().trim();
  }
}

import 'dart:convert';
import 'dart:math' as math;

import 'package:PiliPlus/utils/storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

class _VttCue {
  _VttCue({
    required this.startSec,
    required this.endSec,
    required this.timingLine,
    required this.text,
  });

  final double startSec;
  final double endSec;
  final String timingLine;
  final String text;
}

/// 双语字幕翻译工具（支持 Google 翻译免费接口 + 可选自定义 OpenAI 兼容 AI 接口 + 本地双轨合并）。
abstract final class SubtitleTranslator {
  static const _kEngine = 'subTrans_engine'; // 'google' | 'openai'
  static const _kTargetLang = 'subTrans_targetLang'; // 'zh-CN', 'zh-TW', 'en', 'ja', 'ko'
  static const _kTranslatedOnTop = 'subTrans_translatedOnTop';
  static const _kApiBaseUrl = 'subTrans_apiBaseUrl';
  static const _kApiKey = 'subTrans_apiKey';
  static const _kApiModel = 'subTrans_apiModel';

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
      sendTimeout: const Duration(seconds: 20),
    ),
  );

  static String get engine =>
      GStorage.setting.get(_kEngine, defaultValue: 'google') as String;

  static set engine(String v) => GStorage.setting.put(_kEngine, v);

  static String get targetLang =>
      GStorage.setting.get(_kTargetLang, defaultValue: 'zh-CN') as String;

  static set targetLang(String v) => GStorage.setting.put(_kTargetLang, v);

  static bool get translatedOnTop =>
      GStorage.setting.get(_kTranslatedOnTop, defaultValue: true) as bool;

  static set translatedOnTop(bool v) =>
      GStorage.setting.put(_kTranslatedOnTop, v);

  static String get apiBaseUrl =>
      GStorage.setting.get(
            _kApiBaseUrl,
            defaultValue: 'https://api.openai.com/v1',
          )
          as String;

  static set apiBaseUrl(String v) => GStorage.setting.put(_kApiBaseUrl, v);

  static String get apiKey =>
      GStorage.setting.get(_kApiKey, defaultValue: '') as String;

  static set apiKey(String v) => GStorage.setting.put(_kApiKey, v);

  static String get apiModel =>
      GStorage.setting.get(_kApiModel, defaultValue: 'gpt-4o-mini') as String;

  static set apiModel(String v) => GStorage.setting.put(_kApiModel, v);

  static String get targetLangLabel => switch (targetLang) {
    'zh-TW' => '繁体中文',
    'en' => 'English',
    'ja' => '日本語',
    'ko' => '한국어',
    _ => '简体中文',
  };

  static String get summaryText {
    final engLabel = engine == 'openai' ? 'AI 大模型 ($apiModel)' : 'Google 翻译';
    final posLabel = translatedOnTop ? '上译下原' : '上原下译';
    return '引擎：$engLabel · 目标：$targetLangLabel · $posLabel';
  }

  /// 将两条现成 VTT 字幕（如中文 + 外语）在本地按时间轴直接合并为双语 VTT，0 延迟零网络开销。
  static String mergeTwoVtt({
    required String foreignVtt,
    required String translatedVtt,
  }) {
    final foreignCues = _parseVtt(foreignVtt);
    final transCues = _parseVtt(translatedVtt);
    if (foreignCues.isEmpty) return translatedVtt;
    if (transCues.isEmpty) return foreignVtt;

    final sb = StringBuffer('WEBVTT\n\n');
    final onTop = translatedOnTop;

    for (final fc in foreignCues) {
      String? bestMatch;
      double bestOverlap = 0.0;
      for (final tc in transCues) {
        if (tc.endSec < fc.startSec - 0.5) continue;
        if (tc.startSec > fc.endSec + 0.5) break;
        final overlap =
            math.min(fc.endSec, tc.endSec) - math.max(fc.startSec, tc.startSec);
        if (overlap > bestOverlap) {
          bestOverlap = overlap;
          bestMatch = tc.text;
        }
      }
      final combined = (bestMatch == null || bestMatch == fc.text)
          ? fc.text
          : (onTop ? '$bestMatch\n${fc.text}' : '${fc.text}\n$bestMatch');
      sb
        ..writeln(fc.timingLine)
        ..writeln(combined)
        ..writeln();
    }
    return sb.toString();
  }

  /// 将单语 VTT 字幕批量翻译为双语 VTT。
  static Future<String> translateVttToBilingual(
    String rawVtt, {
    void Function(int doneBatches, int totalBatches)? onProgress,
  }) async {
    final cues = _parseVtt(rawVtt);
    if (cues.isEmpty) return rawVtt;

    final useOpenAi = engine == 'openai' && apiKey.trim().isNotEmpty;
    final maxLines = useOpenAi ? 35 : 22;
    final maxChars = useOpenAi ? 2600 : 1400;

    final batches = <List<int>>[];
    var current = <int>[];
    var currentChars = 0;
    for (var i = 0; i < cues.length; i++) {
      final textLen = cues[i].text.length;
      if (current.isNotEmpty &&
          (current.length >= maxLines || currentChars + textLen > maxChars)) {
        batches.add(current);
        current = <int>[];
        currentChars = 0;
      }
      current.add(i);
      currentChars += textLen + 6;
    }
    if (current.isNotEmpty) {
      batches.add(current);
    }

    final translated = List<String>.filled(cues.length, '');

    for (var b = 0; b < batches.length; b++) {
      onProgress?.call(b + 1, batches.length);
      final indices = batches[b];
      final originals = [
        for (final idx in indices) cues[idx].text.replaceAll('\n', ' '),
      ];

      List<String> results;
      try {
        if (useOpenAi) {
          results = await _translateBatchOpenAi(originals);
        } else {
          results = await _translateBatchGoogle(originals);
        }
      } catch (_) {
        if (useOpenAi) {
          try {
            results = await _translateBatchGoogle(originals);
          } catch (_) {
            results = originals;
          }
        } else {
          results = originals;
        }
      }

      for (var j = 0; j < indices.length; j++) {
        translated[indices[j]] = j < results.length && results[j].isNotEmpty
            ? results[j]
            : originals[j];
      }
    }

    final onTop = translatedOnTop;
    final sb = StringBuffer('WEBVTT\n\n');
    for (var i = 0; i < cues.length; i++) {
      final orig = cues[i].text;
      final trans = translated[i].trim();
      final combined = (trans.isEmpty || trans == orig)
          ? orig
          : (onTop ? '$trans\n$orig' : '$orig\n$trans');
      sb
        ..writeln(cues[i].timingLine)
        ..writeln(combined)
        ..writeln();
    }
    return sb.toString();
  }

  /// Google 翻译免 Key 公开接口（批量换行拼接）
  static Future<List<String>> _translateBatchGoogle(List<String> lines) async {
    final joined = lines.join('\n');
    final res = await _dio.get<dynamic>(
      'https://translate.googleapis.com/translate_a/single',
      queryParameters: {
        'client': 'gtx',
        'sl': 'auto',
        'tl': targetLang,
        'dt': 't',
        'q': joined,
      },
      options: Options(
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
        },
      ),
    );

    final data = res.data is String ? jsonDecode(res.data as String) : res.data;
    if (data is! List || data.isEmpty || data[0] is! List) {
      return lines;
    }

    final sb = StringBuffer();
    for (final seg in data[0] as List) {
      if (seg is List && seg.isNotEmpty && seg[0] is String) {
        sb.write(seg[0] as String);
      }
    }
    final outLines = sb.toString().split('\n');
    if (outLines.length == lines.length) {
      return outLines.map((e) => e.trim()).toList();
    }

    return Future.wait(lines.map(_translateSingleGoogle));
  }

  static Future<String> _translateSingleGoogle(String line) async {
    try {
      final res = await _dio.get<dynamic>(
        'https://translate.googleapis.com/translate_a/single',
        queryParameters: {
          'client': 'gtx',
          'sl': 'auto',
          'tl': targetLang,
          'dt': 't',
          'q': line,
        },
      );
      final data = res.data is String
          ? jsonDecode(res.data as String)
          : res.data;
      if (data is List && data.isNotEmpty && data[0] is List) {
        final sb = StringBuffer();
        for (final seg in data[0] as List) {
          if (seg is List && seg.isNotEmpty && seg[0] is String) {
            sb.write(seg[0] as String);
          }
        }
        return sb.toString().trim();
      }
    } catch (_) {}
    return line;
  }

  /// 自定义 OpenAI 兼容 AI 大模型批量翻译接口（DeepSeek / 硅基流动 / Gemini / OpenAI）
  static Future<List<String>> _translateBatchOpenAi(List<String> lines) async {
    final base = apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final endpoint = base.endsWith('/chat/completions')
        ? base
        : '$base/chat/completions';

    final numberedInput = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      numberedInput.writeln('[$i] ${lines[i]}');
    }

    final res = await _dio.post<dynamic>(
      endpoint,
      options: Options(
        headers: {
          'Authorization': 'Bearer ${apiKey.trim()}',
          'Content-Type': 'application/json',
        },
      ),
      data: {
        'model': apiModel.trim(),
        'temperature': 0.2,
        'messages': [
          {
            'role': 'system',
            'content':
                'You are a professional video subtitle translator. '
                'Translate each numbered line naturally and concisely into $targetLangLabel ($targetLang). '
                'Keep the exact [index] prefix on every line, one line per index, and output ONLY the translated lines without any extra explanation.',
          },
          {
            'role': 'user',
            'content': numberedInput.toString(),
          },
        ],
      },
    );

    final data = res.data is String ? jsonDecode(res.data as String) : res.data;
    final content =
        (data?['choices']?[0]?['message']?['content'] as String?) ?? '';
    if (content.isEmpty) return lines;

    final result = List<String>.from(lines);
    final lineReg = RegExp(r'^\[(\d+)\]\s*(.*)$');
    for (final rawLine in content.split('\n')) {
      final m = lineReg.firstMatch(rawLine.trim());
      if (m != null) {
        final idx = int.tryParse(m.group(1)!);
        final text = m.group(2)?.trim() ?? '';
        if (idx != null && idx >= 0 && idx < result.length && text.isNotEmpty) {
          result[idx] = text;
        }
      }
    }
    return result;
  }

  static List<_VttCue> _parseVtt(String vtt) {
    final cues = <_VttCue>[];
    final normalized = vtt.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = normalized.split(RegExp(r'\n{2,}'));

    for (final block in blocks) {
      final lines = block
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;

      final timingIdx = lines.indexWhere((l) => l.contains('-->'));
      if (timingIdx == -1 || timingIdx + 1 >= lines.length) continue;

      final timingLine = lines[timingIdx];
      final parts = timingLine.split('-->');
      if (parts.length < 2) continue;

      final start = _parseTimecode(parts[0].trim());
      final end = _parseTimecode(parts[1].trim().split(' ').first);
      final text = lines.sublist(timingIdx + 1).join('\n').trim();
      if (text.isEmpty) continue;

      cues.add(
        _VttCue(
          startSec: start,
          endSec: end,
          timingLine: timingLine,
          text: text,
        ),
      );
    }
    return cues;
  }

  static double _parseTimecode(String tc) {
    final clean = tc.replaceAll(',', '.');
    final parts = clean.split(':');
    if (parts.length == 3) {
      final h = double.tryParse(parts[0]) ?? 0;
      final m = double.tryParse(parts[1]) ?? 0;
      final s = double.tryParse(parts[2]) ?? 0;
      return h * 3600 + m * 60 + s;
    }
    if (parts.length == 2) {
      final m = double.tryParse(parts[0]) ?? 0;
      final s = double.tryParse(parts[1]) ?? 0;
      return m * 60 + s;
    }
    return double.tryParse(clean) ?? 0;
  }

  static Future<void> showSettingsDialog(BuildContext context) async {
    var selectedEngine = engine;
    var selectedLang = targetLang;
    var onTop = translatedOnTop;
    final baseCtrl = TextEditingController(text: apiBaseUrl);
    final keyCtrl = TextEditingController(text: apiKey);
    final modelCtrl = TextEditingController(text: apiModel);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: const Text('双语字幕翻译设置'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '翻译引擎',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Google 翻译（免 Key）'),
                          selected: selectedEngine == 'google',
                          onSelected: (_) =>
                              setState(() => selectedEngine = 'google'),
                        ),
                        ChoiceChip(
                          label: const Text('自定义 AI 接口'),
                          selected: selectedEngine == 'openai',
                          onSelected: (_) =>
                              setState(() => selectedEngine = 'openai'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '目标语言',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: const [
                        ('zh-CN', '简体中文'),
                        ('zh-TW', '繁体中文'),
                        ('en', 'English'),
                        ('ja', '日本語'),
                        ('ko', '한국어'),
                      ]
                          .map(
                            (e) => ChoiceChip(
                              label: Text(e.$2),
                              selected: selectedLang == e.$1,
                              onSelected: (_) =>
                                  setState(() => selectedLang = e.$1),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('译文显示在上方'),
                      subtitle: Text(onTop ? '当前：上译下原' : '当前：上原下译'),
                      value: onTop,
                      onChanged: (v) => setState(() => onTop = v),
                    ),
                    if (selectedEngine == 'openai') ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: baseCtrl,
                        decoration: const InputDecoration(
                          labelText: 'API Base URL（OpenAI 兼容）',
                          hintText: '如 https://api.deepseek.com/v1',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: keyCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'API Key',
                          hintText: 'sk-...',
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: '模型名称 (Model)',
                          hintText: '如 deepseek-chat / gpt-4o-mini / gemini-2.5-flash',
                          isDense: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () {
                    engine = selectedEngine;
                    targetLang = selectedLang;
                    translatedOnTop = onTop;
                    apiBaseUrl = baseCtrl.text.trim().isEmpty
                        ? 'https://api.openai.com/v1'
                        : baseCtrl.text.trim();
                    apiKey = keyCtrl.text.trim();
                    apiModel = modelCtrl.text.trim().isEmpty
                        ? 'gpt-4o-mini'
                        : modelCtrl.text.trim();
                    Navigator.of(dialogCtx).pop();
                    SmartDialog.showToast('双语翻译设置已保存');
                  },
                  child: const Text('保存'),
                ),
              ],
            );
          },
        );
      },
    );

    baseCtrl.dispose();
    keyCtrl.dispose();
    modelCtrl.dispose();
  }
}

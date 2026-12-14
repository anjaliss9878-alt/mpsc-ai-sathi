import 'dart:convert';
import 'dart:developer' as developer;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/models/chat_message.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Translates a `{field: marathiText}` map into `{field: englishText}`.
typedef CourseTranslator =
    Future<Map<String, String>> Function(Map<String, String> fields);

bool needsCourseTranslation(String value) =>
    RegExp(r'[\u0900-\u097f]').hasMatch(value);

/// `{question, option0..N, explanation}` payload shared by MCQs and PYQs.
Map<String, String> courseQuestionFields(
  String question,
  List<String> options,
  String explanation,
) => {
  'question': question,
  for (var i = 0; i < options.length; i++) 'option$i': options[i],
  'explanation': explanation,
};

/// Stored `*En` values for [courseQuestionFields]; options are only used when
/// the English list lines up with the Marathi one.
Map<String, String> courseQuestionEnglish(
  String question,
  List<String> options,
  String explanation,
  int optionCount,
) => {
  'question': question,
  if (options.length == optionCount)
    for (var i = 0; i < options.length; i++) 'option$i': options[i],
  'explanation': explanation,
};

class ContentTranslation {
  const ContentTranslation({required this.fields, this.failed = false});

  /// Every requested field; untranslated ones keep their Marathi source.
  final Map<String, String> fields;

  /// True when the AI backend could not translate at least one field, so the
  /// UI can offer "Retry English" while showing Marathi.
  final bool failed;
}

/// Marathi → English content translation for Notes, MCQs and PYQs.
///
/// Order of resolution per field: stored `*En` value → in-memory cache →
/// `SharedPreferences` cache (keyed by item id + field + source-text hash) →
/// the working AI backend. Results are cached on the device only; nothing is
/// ever written to Firestore from a student device.
class ContentTranslatorService {
  ContentTranslatorService({CourseTranslator? translator})
    : _translator = translator ?? translateWithAiBackend;

  static const _maxChunkChars = 2800;

  final CourseTranslator _translator;
  final Map<String, String> _memory = {};
  final Map<String, Future<Map<String, String>>> _inflight = {};

  /// Lets widget tests drive the app-wide [contentTranslatorService].
  @visibleForTesting
  CourseTranslator? translatorOverride;

  @visibleForTesting
  void clearMemoryCache() => _memory.clear();

  String _key(String id, String field, String text) =>
      'course_translation_${sha256.convert(utf8.encode(jsonEncode([id, field, text])))}';

  Future<ContentTranslation> translate({
    required String id,
    required Map<String, String> original,
    required Map<String, String> english,
  }) async {
    final result = <String, String>{};
    final missing = <String, String>{};
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (error) {
      developer.log('Could not load translation cache', error: error);
    }
    for (final entry in original.entries) {
      final supplied = english[entry.key];
      if (supplied != null && supplied.trim().isNotEmpty) {
        result[entry.key] = supplied;
      } else if (!needsCourseTranslation(entry.value)) {
        result[entry.key] = entry.value;
      } else {
        final key = _key(id, entry.key, entry.value);
        final cached = _memory[key] ?? prefs?.getString(key);
        if (cached != null && cached.trim().isNotEmpty) {
          _memory[key] = cached;
          result[entry.key] = cached;
        } else {
          missing[entry.key] = entry.value;
        }
      }
    }
    if (missing.isEmpty) return ContentTranslation(fields: result);

    final requestKey = _key(id, 'request', jsonEncode(missing));
    var failed = false;
    try {
      final translated = await _inflight.putIfAbsent(
        requestKey,
        () => _translateChunked(missing),
      );
      for (final entry in missing.entries) {
        final value = translated[entry.key];
        if (value == null || value.trim().isEmpty) {
          result[entry.key] = entry.value;
          failed = true;
          continue;
        }
        result[entry.key] = value;
        final key = _key(id, entry.key, entry.value);
        _memory[key] = value;
        try {
          await prefs?.setString(key, value);
        } catch (error) {
          developer.log('Could not persist translation', error: error);
        }
      }
    } catch (error) {
      developer.log('Content translation unavailable', error: error);
      result.addAll(missing);
      failed = true;
    } finally {
      _inflight.remove(requestKey);
    }
    return ContentTranslation(fields: result, failed: failed);
  }

  Future<Map<String, String>> resolve({
    required String id,
    required Map<String, String> original,
    required Map<String, String> english,
  }) async => (await translate(id: id, original: original, english: english)).fields;

  /// Note title + Markdown body (formatting is preserved by the AI prompt).
  Future<ContentTranslation> translateNote({
    required String id,
    required String title,
    required String markdown,
    String titleEn = '',
    String markdownEn = '',
  }) => translate(
    id: id,
    original: {'title': title, 'markdown': markdown},
    english: {'title': titleEn, 'markdown': markdownEn},
  );

  /// MCQ / PYQ stem, options and explanation as one structured request.
  Future<ContentTranslation> translateQuestion({
    required String id,
    required String question,
    required List<String> options,
    required String explanation,
    String questionEn = '',
    List<String> optionsEn = const [],
    String explanationEn = '',
  }) => translate(
    id: id,
    original: courseQuestionFields(question, options, explanation),
    english: courseQuestionEnglish(
      questionEn,
      optionsEn,
      explanationEn,
      options.length,
    ),
  );

  /// Splits long values (notes) at blank lines so each request stays small
  /// enough for the backend, then stitches the translated pieces back.
  Future<Map<String, String>> _translateChunked(
    Map<String, String> fields,
  ) async {
    final pieces = <String, String>{};
    final order = <String, List<(String key, String after)>>{};
    for (final entry in fields.entries) {
      final parts = _splitForTranslation(entry.value);
      // Single-piece fields keep their own key; long ones become key__part_N.
      final keys = <(String, String)>[];
      for (var i = 0; i < parts.length; i++) {
        final key = parts.length == 1 ? entry.key : '${entry.key}__part_${i + 1}';
        keys.add((key, parts[i].$2));
        pieces[key] = parts[i].$1;
      }
      order[entry.key] = keys;
    }
    final translatedPieces = <String, String>{};
    var batch = <String, String>{};
    var size = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      translatedPieces.addAll(await (translatorOverride ?? _translator)(batch));
      batch = {};
      size = 0;
    }

    for (final piece in pieces.entries) {
      if (batch.isNotEmpty && size + piece.value.length > _maxChunkChars) {
        await flush();
      }
      batch[piece.key] = piece.value;
      size += piece.value.length;
    }
    await flush();

    final result = <String, String>{};
    for (final entry in order.entries) {
      final parts = [for (final (key, _) in entry.value) translatedPieces[key]];
      if (parts.every((part) => part != null && part.trim().isNotEmpty)) {
        final out = StringBuffer();
        for (var i = 0; i < parts.length; i++) {
          out.write(parts[i]!.trim());
          if (i < parts.length - 1) out.write(entry.value[i].$2);
        }
        result[entry.key] = out.toString();
      }
    }
    return result;
  }
}

/// Splits [text] into `(piece, separatorBeforeNextPiece)` at paragraph breaks
/// (or line breaks inside one oversized paragraph) so each piece is small.
List<(String, String)> _splitForTranslation(String text) {
  const max = ContentTranslatorService._maxChunkChars;
  if (text.length <= max) return [(text, '')];
  final pieces = <(String, String)>[];
  var current = <String>[];
  var size = 0;
  void close(String after) {
    if (current.isEmpty) return;
    pieces.add((current.join('\n\n'), after));
    current = [];
    size = 0;
  }

  for (final paragraph in text.split(RegExp(r'\n[ \t]*\n+'))) {
    if (paragraph.trim().isEmpty) continue;
    if (paragraph.length > max) {
      close('\n\n');
      var lines = <String>[];
      var lineSize = 0;
      for (final line in paragraph.split('\n')) {
        if (lines.isNotEmpty && lineSize + line.length > max) {
          pieces.add((lines.join('\n'), '\n'));
          lines = [];
          lineSize = 0;
        }
        lines.add(line);
        lineSize += line.length + 1;
      }
      pieces.add((lines.join('\n'), '\n\n'));
      continue;
    }
    if (current.isNotEmpty && size + paragraph.length > max) close('\n\n');
    current.add(paragraph);
    size += paragraph.length + 2;
  }
  close('');
  if (pieces.isNotEmpty) pieces[pieces.length - 1] = (pieces.last.$1, '');
  return pieces;
}

const _translationRules = '''
TRANSLATION MODE (overrides every other rule): you are a Marathi-to-English
translator for MPSC exam study material, not a tutor. Do not answer, explain,
summarise, or add commentary. Translate each JSON string value into accurate,
natural MPSC-standard English. Keep every JSON key unchanged. Preserve Markdown
(headings, bold, lists, tables, links), line breaks, numbers, dates, and proper
nouns. Reply with ONLY one JSON object of string values — no code fences.
''';

/// Uses the same AI endpoint as AI Teacher (`/ai/doubt` on mpscaisathi.co.in,
/// or Gemini directly where an in-process key is configured).
Future<Map<String, String>> translateWithAiBackend(
  Map<String, String> fields,
) async {
  final reply = await aiTeacherService.sendMessage(
    history: const <ChatMessage>[],
    userMessage:
        'Translate the values of this JSON object from Marathi to English:\n'
        '${jsonEncode(fields)}',
    extraContext: _translationRules,
  );
  return parseTranslationReply(reply, fields.keys);
}

Map<String, String> parseTranslationReply(String reply, Iterable<String> keys) {
  final start = reply.indexOf('{');
  final end = reply.lastIndexOf('}');
  if (start < 0 || end <= start) {
    throw const FormatException('Invalid translation response');
  }
  final decoded = jsonDecode(reply.substring(start, end + 1));
  if (decoded is! Map) throw const FormatException('Invalid translation response');
  return {
    for (final key in keys)
      if (decoded[key] is String) key: decoded[key] as String,
  };
}

final contentTranslatorService = ContentTranslatorService();

import 'dart:convert';
import 'dart:developer' as developer;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/models/chat_message.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CourseLanguage { marathi, english }

typedef CourseTranslator = Future<Map<String, String>> Function(
  Map<String, String> fields,
);

bool needsCourseTranslation(String value) =>
    RegExp(r'[\u0900-\u097f]').hasMatch(value);

class CourseLanguageController extends ChangeNotifier {
  CourseLanguageController({CourseTranslator? translator})
      : _translator = translator ?? _translateWithAi {
    _loadLanguage();
  }

  final CourseTranslator _translator;
  final Map<String, String> _memory = {};
  final Map<String, Future<Map<String, String>>> _inflight = {};
  CourseLanguage _language = CourseLanguage.marathi;
  bool _changed = false;
  bool _disposed = false;

  CourseLanguage get language => _language;
  bool get isEnglish => _language == CourseLanguage.english;

  Future<void> _loadLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_disposed && !_changed && prefs.getString('course_language') == 'en') {
        _language = CourseLanguage.english;
        notifyListeners();
      }
    } catch (error) {
      developer.log('Could not load course language', error: error);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> select(CourseLanguage language) async {
    _changed = true;
    if (_language != language) {
      _language = language;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('course_language', isEnglish ? 'en' : 'mr');
    } catch (error) {
      developer.log('Could not save course language', error: error);
    }
  }

  String _key(String id, String field, String text) =>
      'course_translation_${sha256.convert(utf8.encode(jsonEncode([id, field, text])))}';

  Future<Map<String, String>> resolve({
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
        continue;
      }
      if (!needsCourseTranslation(entry.value)) {
        result[entry.key] = entry.value;
        continue;
      }
      final key = _key(id, entry.key, entry.value);
      final cached = _memory[key] ?? prefs?.getString(key);
      if (cached != null && cached.trim().isNotEmpty) {
        result[entry.key] = cached;
      } else {
        missing[entry.key] = entry.value;
      }
    }
    if (missing.isEmpty) return result;
    final requestKey = _key(id, 'request', jsonEncode(missing));
    try {
      final pending = _inflight.putIfAbsent(requestKey, () => _translator(missing));
      final translated = await pending;
      for (final entry in missing.entries) {
        final value = translated[entry.key];
        if (value == null || value.trim().isEmpty) {
          result[entry.key] = entry.value;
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
      developer.log('Course translation unavailable', error: error);
      result.addAll(missing);
    } finally {
      _inflight.remove(requestKey);
    }
    return result;
  }
}

Future<Map<String, String>> _translateWithAi(Map<String, String> fields) async {
  final reply = await aiTeacherService.sendMessage(
    history: const <ChatMessage>[],
    userMessage: 'Translate the values of this JSON object from Marathi to '
        'accurate MPSC-standard English. Preserve Markdown, links, numbers, '
        'and all keys. Return only a JSON object with string values, with no '
        'commentary or code fences:\n${jsonEncode(fields)}',
  );
  final cleaned = reply.trim().replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
      .replaceFirst(RegExp(r'\s*```$'), '');
  final decoded = jsonDecode(cleaned);
  if (decoded is! Map) throw const FormatException('Invalid translation response');
  return {
    for (final key in fields.keys)
      if (decoded[key] is String) key: decoded[key] as String,
  };
}

final courseLanguageController = CourseLanguageController();

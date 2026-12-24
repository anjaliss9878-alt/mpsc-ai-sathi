import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/services/content_translator_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:mpsc_combine_ai/services/content_translator_service.dart'
    show ContentTranslation, CourseTranslator, needsCourseTranslation;

enum CourseLanguage { marathi, english }

/// App-wide Marathi | English state. Every student screen listens to this
/// notifier, so selecting a language rebuilds them immediately; the choice is
/// persisted in `SharedPreferences`.
class CourseLanguageController extends ChangeNotifier {
  CourseLanguageController({
    CourseTranslator? translator,
    ContentTranslatorService? service,
  }) : _translator =
           service ??
           (translator == null
               ? contentTranslatorService
               : ContentTranslatorService(translator: translator)) {
    _loadLanguage();
  }

  final ContentTranslatorService _translator;
  CourseLanguage _language = CourseLanguage.marathi;
  bool _changed = false;
  bool _disposed = false;

  CourseLanguage get language => _language;
  bool get isEnglish => _language == CourseLanguage.english;
  bool get isTranslationEnabled => _translator.isTranslationEnabled;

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

  Future<ContentTranslation> translate({
    required String id,
    required Map<String, String> original,
    required Map<String, String> english,
  }) => _translator.translate(id: id, original: original, english: english);

  /// Already-available English (stored, memory) or null when a lookup is needed.
  Map<String, String>? peek({
    required String id,
    required Map<String, String> original,
    required Map<String, String> english,
  }) => _translator.peek(id: id, original: original, english: english);

  Future<Map<String, String>> resolve({
    required String id,
    required Map<String, String> original,
    required Map<String, String> english,
  }) => _translator.resolve(id: id, original: original, english: english);
}

final courseLanguageController = CourseLanguageController();

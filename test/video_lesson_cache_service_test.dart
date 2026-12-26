import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_lesson_cache_service.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

GeneratedLesson _lesson(String topic) => GeneratedLesson(
  question: topic,
  topicName: 'GDP',
  subjectName: 'अर्थशास्त्र',
  script: List<String>.filled(10, 'स्पष्टीकरण'),
  slides: List<GeneratedSlide>.generate(
    10,
    (i) => GeneratedSlide(
      title: 'स्लाइड ${i + 1}',
      bullets: const ['अ', 'ब'],
      narration: 'विस्तृत मराठी स्पष्टीकरण.',
    ),
  ),
  summary: 'सारांश',
  mcqs: const [],
  notes: const ['टीप'],
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cache keys are stable and topic-normalized', () {
    final cache = VideoLessonCacheService();
    final a = cache.keyForTopic('संसद');
    final b = cache.keyForTopic('  संसद  ');
    final c = cache.keyForTopic('राज्यपाल');
    expect(a, b);
    expect(a, isNot(equals(c)));
  });

  test('writeLesson then read returns Gemini lesson slides', () async {
    var uid = 'account-a';
    final cache = VideoLessonCacheService(currentUid: () => uid);
    const topic = 'dynamic_test_topic_gdp';
    final lesson = _lesson(topic);

    await cache.writeLesson(topic, lesson);
    final hit = await cache.read(topic);
    expect(hit, isNotNull);
    expect(hit!.lesson.topicName, 'GDP');
    expect(hit.lesson.slides.length, 10);
    expect(hit.hasRenderedVideo, isFalse);
    uid = 'account-b';
    expect(await cache.read(topic), isNull);
    await cache.writeLesson(topic, lesson, expectedUid: 'account-a');
    expect(await cache.read(topic), isNull);
    uid = 'account-a';
    expect((await cache.read(topic))?.lesson.topicName, 'GDP');
  });

  test('persisted lessons and videos are not reused by another account', () async {
    final original = PathProviderPlatform.instance;
    final dir = Directory(p.join('test', '.video-cache-${DateTime.now().microsecondsSinceEpoch}'));
    await dir.create();
    PathProviderPlatform.instance = _TestPathProvider(dir.absolute.path);
    try {
      var uid = 'account-a';
      const topic = 'persistent account isolation';
      final source = File(p.join(dir.path, 'source.mp4'));
      await source.writeAsBytes(Uint8List(10001));
      final writer = VideoLessonCacheService(currentUid: () => uid);
      await writer.writeVideo(topic: topic, lesson: _lesson(topic), videoPath: source.path);

      final reader = VideoLessonCacheService(currentUid: () => uid);
      final own = await reader.read(topic);
      expect(own?.hasRenderedVideo, isTrue);
      expect(own?.videoPath, isNot(source.path));
      uid = 'account-b';
      expect(await reader.read(topic), isNull);
      final second = VideoLessonCacheService(currentUid: () => uid);
      expect(await second.read(topic), isNull);
      uid = 'account-a';
      expect((await second.read(topic))?.hasRenderedVideo, isTrue);
    } finally {
      PathProviderPlatform.instance = original;
      await dir.delete(recursive: true);
    }
  });
}

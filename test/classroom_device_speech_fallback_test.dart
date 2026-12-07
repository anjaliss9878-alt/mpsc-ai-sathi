import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpsc_combine_ai/services/ai_backend_base.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/ai_learning_engine.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/ai_lesson_repository.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/full_lesson_narration.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/subject_teacher.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_classroom_engine.dart';
import 'package:mpsc_combine_ai/services/ai_tts_service.dart';
import 'package:mpsc_combine_ai/services/ai_video_render/gemini_tts_synthesizer.dart';
import 'package:mpsc_combine_ai/services/lesson_audio_player.dart';

class _FakeLessonRepository extends Fake implements AiLessonRepository {}

class _SpeechPlayer extends LessonAudioPlayer {
  final spoken = <String>[];
  Completer<void>? current;

  @override
  Future<void> speakAndWait(String text, {bool deviceSpeechOnly = false}) {
    expect(deviceSpeechOnly, isTrue);
    spoken.add(text);
    current = Completer<void>();
    return current!.future;
  }

  @override
  Future<void> stop({bool emitIdle = true}) async {
    if (current != null && !current!.isCompleted) current!.complete();
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(AiTtsService.clearMemoryCache);

  test(
    'failed AI synthesis returns playable text spans without caching bytes',
    () async {
      var calls = 0;
      final service = AiTtsService(
        client: MockClient((_) async {
          calls++;
          return http.Response('unavailable', 401);
        }),
        backendBases: const [kProductionAiBackendOrigin],
        idToken: () async => 'token',
      );
      final engine = AiLearningEngine(
        narration: FullLessonNarrationService(tts: service),
        lessons: _FakeLessonRepository(),
      );
      final bundle = await engine.narrateForPlayback(
        lesson: welcomeLesson,
        topic: 'fallback test',
      );
      expect(bundle.useDeviceSpeech, isTrue);
      expect(bundle.bytes, isEmpty);
      expect(bundle.script, isNotEmpty);
      expect(bundle.spans, isNotEmpty);
      expect(bundle.spans.every((s) => s.text.isNotEmpty), isTrue);
      await engine.narrateForPlayback(
        lesson: welcomeLesson,
        topic: 'fallback test',
      );
      expect(calls, 2);
    },
  );

  test('interactive synthesis timeout falls back to device speech', () async {
    final service = AiTtsService(
      client: MockClient((_) => Completer<http.Response>().future),
      backendBases: const [kProductionAiBackendOrigin],
      idToken: () async => 'token',
    );
    final engine = AiLearningEngine(
      narration: FullLessonNarrationService(tts: service),
      lessons: _FakeLessonRepository(),
    );
    final bundle = await engine.narrateForPlayback(
      lesson: welcomeLesson,
      topic: 'timeout test',
      timeout: const Duration(milliseconds: 25),
    );
    expect(bundle.useDeviceSpeech, isTrue);
    expect(bundle.spans, isNotEmpty);
  });

  test('stalled synthesis releases its gate and ignores late result', () async {
    final pending = Completer<http.Response>();
    var calls = 0;
    final wav = GeminiTtsSynthesizer.ensureWav(
      Uint8List(900),
      mimeType: 'audio/L16;rate=24000',
    );
    final response = http.Response(
      jsonEncode({'audio_base64': base64Encode(wav), 'mimeType': 'audio/wav'}),
      200,
    );
    final service = AiTtsService(
      client: MockClient((_) {
        calls++;
        return calls == 1 ? pending.future : Future.value(response);
      }),
      backendBases: const [kProductionAiBackendOrigin],
      idToken: () async => 'token',
      synthesisTimeout: const Duration(milliseconds: 50),
    );
    await expectLater(
      service.synthesizeLesson(
        text: 'stalled',
        subject: MpscTeachingSubject.polity,
      ),
      throwsA(isA<AiTtsException>().having((e) => e.statusCode, 'status', 504)),
    );
    final next = await service.synthesizeLesson(
      text: 'next',
      subject: MpscTeachingSubject.polity,
    );
    expect(next.bytes, isNotEmpty);
    pending.complete(response);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      AiTtsService.cachedAudio(AiTtsService.cacheKey(text: 'stalled')),
      isNull,
    );
    expect(calls, 2);
  });

  test(
    'device speech plays each span and stop cancels remaining spans',
    () async {
      final player = _SpeechPlayer();
      final engine = VideoClassroomEngine(audio: player);
      engine.setLesson(welcomeLesson);
      engine.attachDeviceSpeech(
        LessonAudioBundle(
          bytes: Uint8List(0),
          mimeType: '',
          duration: const Duration(seconds: 2),
          script: 'first second',
          useDeviceSpeech: true,
          spans: const [
            BeatAudioSpan(
              beatIndex: 0,
              text: 'first',
              start: Duration.zero,
              end: Duration(seconds: 1),
            ),
            BeatAudioSpan(
              beatIndex: 1,
              text: 'second',
              start: Duration(seconds: 1),
              end: Duration(seconds: 2),
            ),
          ],
        ),
      );
      engine.play();
      await Future<void>.delayed(Duration.zero);
      expect(player.spoken, ['first']);
      player.current!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(player.spoken, ['first', 'second']);
      engine.stop();
      await Future<void>.delayed(Duration.zero);
      expect(engine.isPlaying, isFalse);
      expect(player.spoken, hasLength(2));
      engine.dispose();
    },
  );
}

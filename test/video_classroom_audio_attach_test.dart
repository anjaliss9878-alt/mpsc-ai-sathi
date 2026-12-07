import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/widgets/ai_lesson_studio.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/full_lesson_narration.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_classroom_engine.dart';
import 'package:mpsc_combine_ai/services/lesson_audio_player.dart';

class _AttachAudioPlayer extends LessonAudioPlayer {
  _AttachAudioPlayer({required this.ready});

  final bool ready;

  @override
  bool get hasContinuousSource => ready;

  @override
  Future<Duration> preloadContinuous(
    Uint8List bytes, {
    String mimeType = 'audio/wav',
  }) async => ready ? const Duration(seconds: 2) : Duration.zero;

  @override
  Future<void> dispose() async {}
}

class _PlaybackFailureAudioPlayer extends LessonAudioPlayer {
  final spoken = <String>[];

  @override
  Future<Duration> preloadContinuous(
    Uint8List bytes, {
    String mimeType = 'audio/wav',
  }) async {
    return const Duration(seconds: 2);
  }

  @override
  bool get hasContinuousSource => true;

  @override
  Future<ContinuousPlayResult> playContinuous({
    Duration from = Duration.zero,
  }) async {
    return ContinuousPlayResult.error;
  }

  @override
  Future<void> speakAndWait(
    String text, {
    bool deviceSpeechOnly = false,
  }) async {
    expect(deviceSpeechOnly, isTrue);
    spoken.add(text);
  }

  @override
  Future<void> stop({bool emitIdle = true}) async {}

  @override
  Future<void> dispose() async {}
}

class _StalledSpeechPlayer extends LessonAudioPlayer {
  final spoken = <String>[];
  Completer<void>? _pending;

  @override
  Future<void> speakAndWait(String text, {bool deviceSpeechOnly = false}) {
    spoken.add(text);
    _pending = Completer<void>();
    return _pending!.future;
  }

  @override
  Future<void> stop({bool emitIdle = true}) async {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  Future<void> dispose() async {}
}

class _DurationlessContinuousPlayer extends LessonAudioPlayer {
  final progress = StreamController<double>.broadcast();

  @override
  bool get hasContinuousSource => true;

  @override
  Duration get duration => Duration.zero;

  @override
  Stream<double> get progressStream => progress.stream;

  @override
  Future<Duration> preloadContinuous(
    Uint8List bytes, {
    String mimeType = 'audio/wav',
  }) async => Duration.zero;

  @override
  Future<ContinuousPlayResult> playContinuous({
    Duration from = Duration.zero,
  }) => Completer<ContinuousPlayResult>().future;

  @override
  Future<void> stop({bool emitIdle = true}) async {}

  @override
  Future<void> dispose() async {
    await progress.close();
  }
}

LessonAudioBundle _bundle() => LessonAudioBundle(
  bytes: Uint8List.fromList(List<int>.filled(512, 1)),
  mimeType: 'audio/wav',
  duration: const Duration(seconds: 2),
  script: 'नमस्कार',
  spans: const [
    BeatAudioSpan(
      beatIndex: 0,
      text: 'नमस्कार',
      start: Duration.zero,
      end: Duration(seconds: 2),
    ),
  ],
);

void main() {
  test('classroom rejects audio that could not become playable', () async {
    final engine = VideoClassroomEngine(
      audio: _AttachAudioPlayer(ready: false),
    );
    await expectLater(
      engine.attachContinuousAudio(_bundle()),
      throwsA(isA<StateError>()),
    );
    expect(engine.hasContinuousAudio, isFalse);
    engine.dispose();
  });

  test('classroom accepts a playable continuous audio source', () async {
    final engine = VideoClassroomEngine(audio: _AttachAudioPlayer(ready: true));
    await engine.attachContinuousAudio(_bundle());
    expect(engine.hasContinuousAudio, isTrue);
    engine.dispose();
  });

  test('failed continuous playback falls back to device speech', () async {
    final audio = _PlaybackFailureAudioPlayer();
    final engine = VideoClassroomEngine(audio: audio);
    engine.setLesson(welcomeLesson);
    await engine.attachContinuousAudio(_bundle());

    engine.play();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(audio.spoken, ['नमस्कार']);
    engine.stop();
    engine.dispose();
  });

  test(
    'device speech clock advances captions when speech never completes',
    () async {
      final audio = _StalledSpeechPlayer();
      final engine = VideoClassroomEngine(audio: audio);
      final bundle = LessonAudioBundle(
        bytes: Uint8List(0),
        mimeType: '',
        duration: Duration.zero,
        script: 'first second',
        useDeviceSpeech: true,
        spans: const [
          BeatAudioSpan(
            beatIndex: 0,
            slideIndex: 0,
            text: 'first',
            start: Duration.zero,
            end: Duration.zero,
          ),
          BeatAudioSpan(
            beatIndex: 1,
            slideIndex: 1,
            text: 'second',
            start: Duration.zero,
            end: Duration.zero,
          ),
        ],
      );
      engine.setLesson(welcomeLesson);
      engine.attachDeviceSpeech(bundle);

      engine.play();
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      expect(engine.beatIndex, 1);
      expect(engine.caption, 'second');
      expect(audio.spoken, ['first', 'second']);
      engine.stop();
      engine.dispose();
    },
  );

  test(
    'durationless continuous playback advances without stale zero rewind',
    () async {
      final audio = _DurationlessContinuousPlayer();
      final engine = VideoClassroomEngine(audio: audio);
      final bundle = LessonAudioBundle(
        bytes: Uint8List.fromList(const [1]),
        mimeType: 'audio/wav',
        duration: Duration.zero,
        script: 'first second',
        spans: const [
          BeatAudioSpan(
            beatIndex: 0,
            slideIndex: 0,
            text: 'first',
            start: Duration.zero,
            end: Duration.zero,
          ),
          BeatAudioSpan(
            beatIndex: 1,
            slideIndex: 1,
            text: 'second',
            start: Duration.zero,
            end: Duration.zero,
          ),
        ],
      );
      engine.setLesson(welcomeLesson);
      await engine.attachContinuousAudio(bundle);

      engine.play();
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      audio.progress.add(0);
      await Future<void>.delayed(Duration.zero);

      expect(engine.beatIndex, 1);
      expect(engine.caption, 'second');
      expect(engine.progress, greaterThan(0.5));
      engine.stop();
      engine.dispose();
    },
  );

  testWidgets('failed voice exposes a retry without a fallback banner', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiLessonStudio(
            lesson: welcomeLesson,
            audioFailed: true,
            onRetryAudio: () => retries++,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Retry Voice'), findsOneWidget);
    expect(find.text('धड्याचा मजकूर वाचा'), findsNothing);
    await tester.tap(find.text('Retry Voice'));
    expect(retries, 1);
  });

  testWidgets('voice generation shows progress without fallback banner', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AiLessonStudio(lesson: welcomeLesson, audioRetrying: true),
        ),
      ),
    );
    expect(find.text('धड्याचा मजकूर वाचा'), findsNothing);
    expect(find.text('Retry Voice'), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/widgets/lesson_transcript.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';

void main() {
  testWidgets('transcript shows lesson script', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showLessonTranscript(context, welcomeLesson),
              child: const Text('Transcript'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Transcript'));
    await tester.pumpAndSettle();
    expect(find.text('व्याख्यान Transcript'), findsOneWidget);
    expect(find.text(welcomeLesson.script.first), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty script falls back to summary at narrow widths', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final lesson = GeneratedLesson(
      question: 'विषय',
      topicName: 'विषय',
      subjectName: 'इतिहास',
      summary: 'धड्याचा सारांश',
      notes: const ['पहिली नोंद'],
      script: const ['  '],
      mcqs: const [],
      slides: const [],
      createdAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showLessonTranscript(context, lesson),
              child: const Text('Transcript'),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Transcript'));
    await tester.pumpAndSettle();
    expect(find.text('धड्याचा सारांश'), findsOneWidget);
    expect(find.text('पहिली नोंद'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

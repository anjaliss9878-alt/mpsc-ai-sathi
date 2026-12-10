import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/screens/free_pyq_batch_screen.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/widgets/course_language.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('uses supplied English without calling translator', () async {
    var calls = 0;
    final controller = CourseLanguageController(translator: (fields) async {
      calls++;
      return fields;
    });
    final result = await controller.resolve(
      id: 'notes:1',
      original: {'title': 'शीर्षक'},
      english: {'title': 'Title'},
    );
    expect(result['title'], 'Title');
    expect(calls, 0);
    controller.dispose();
  });

  test('persists translations by item and source text and falls back offline', () async {
    var calls = 0;
    final controller = CourseLanguageController(translator: (fields) async {
      calls++;
      return {'question': 'Question'};
    });
    Future<Map<String, String>> resolve(CourseLanguageController c, String text) =>
        c.resolve(id: 'pyqs:1', original: {'question': text}, english: {});
    expect((await resolve(controller, 'प्रश्न'))['question'], 'Question');
    expect((await resolve(controller, 'प्रश्न'))['question'], 'Question');
    expect(calls, 1);
    final next = CourseLanguageController(translator: (_) async {
      throw StateError('offline');
    });
    expect((await resolve(next, 'प्रश्न'))['question'], 'Question');
    expect((await resolve(next, 'नवीन प्रश्न'))['question'], 'नवीन प्रश्न');
    controller.dispose();
    next.dispose();
  });

  test('deduplicates concurrent translations', () async {
    var calls = 0;
    final pending = Completer<Map<String, String>>();
    final controller = CourseLanguageController(translator: (_) {
      calls++;
      return pending.future;
    });
    final first = controller.resolve(id: 'q1', original: {'question': 'प्रश्न'}, english: {});
    final second = controller.resolve(id: 'q1', original: {'question': 'प्रश्न'}, english: {});
    await Future<void>.delayed(Duration.zero);
    pending.complete({'question': 'Question'});
    expect((await first)['question'], 'Question');
    expect((await second)['question'], 'Question');
    expect(calls, 1);
    controller.dispose();
  });

  testWidgets('toggle shows cached and translated text and returns to Marathi', (tester) async {
    var calls = 0;
    final controller = CourseLanguageController(translator: (fields) async {
      calls++;
      return {'body': 'Translated body'};
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Column(children: [
        CourseLanguageToggle(controller: controller),
        CourseTranslatedContent(
          id: 'notes:1',
          controller: controller,
          original: const {'title': 'शीर्षक', 'body': 'मजकूर'},
          english: const {'title': 'Cached title'},
          builder: (_, fields, loading) => Column(children: [
            Text(fields['title']!),
            Text(fields['body']!),
            if (loading) const Text('Translating…'),
          ]),
        ),
      ])),
    ));
    expect(find.text('शीर्षक'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pump();
    expect(find.text('Cached title'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Translated body'), findsOneWidget);
    expect(calls, 1);
    await tester.tap(find.text('Marathi'));
    await tester.pumpAndSettle();
    expect(find.text('मजकूर'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('language selection is restored for a new controller', (tester) async {
    final first = CourseLanguageController();
    await first.select(CourseLanguage.english);
    final restored = CourseLanguageController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CourseLanguageToggle(controller: restored)),
    ));
    await tester.pumpAndSettle();
    expect(restored.language, CourseLanguage.english);
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    restored.dispose();
  });

  testWidgets('PYQ practice switches cached content with no admin UI', (tester) async {
    await courseLanguageController.select(CourseLanguage.marathi);
    final item = PyqItem.fromMap({
      'year': 2023,
      'question': 'प्रश्न',
      'questionEn': 'Question',
      'options': ['एक', 'दोन'],
      'optionsEn': ['One', 'Two'],
      'explanation': 'कारण',
      'explanationEn': 'Reason',
    }, 'one');
    await tester.pumpWidget(MaterialApp(home: FreePyqQuizScreen(
      set: FreePyqSet(subject: 'History', year: 2023, examName: 'MPSC', questions: [item]),
      uid: 'student',
    )));
    await tester.pumpAndSettle();
    expect(find.text('1. प्रश्न'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('1. Question'), findsOneWidget);
    expect(find.text('A. One'), findsOneWidget);
    expect(find.textContaining('Admin'), findsNothing);
    await courseLanguageController.select(CourseLanguage.marathi);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('course note displays cached English title and markdown', (tester) async {
    await courseLanguageController.select(CourseLanguage.marathi);
    final firestore = FakeFirebaseFirestore();
    final repository = CrashCourseRepository(firestore: firestore);
    await repository.revisionNotes('history').doc('note').set({
      'subjectId': 'history',
      'title': 'शीर्षक',
      'titleEn': 'English title',
      'markdown': 'मराठी मजकूर',
      'contentMarkdownEn': 'English content',
      'isFreePreview': true,
    });
    await tester.pumpWidget(MaterialApp(home: GroupCCrashCourseNoteScreen(
      subjectId: 'history',
      noteId: 'note',
      uid: 'student',
      repository: repository,
    )));
    await tester.pumpAndSettle();
    expect(find.text('शीर्षक'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('English title'), findsOneWidget);
    expect(find.text('English content'), findsOneWidget);
    expect(find.textContaining('Admin'), findsNothing);
    await courseLanguageController.select(CourseLanguage.marathi);
    await tester.pumpWidget(const SizedBox());
  });
}

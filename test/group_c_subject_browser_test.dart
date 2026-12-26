import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_mcq_bank_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

void main() {
  testWidgets(
    'Mission Subject-Wise loads all course subjects, MCQs, and chapter notes',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final firestore = FakeFirebaseFirestore();
      final course = CrashCourseRepository(firestore: firestore);
      for (final subject in groupCCrashCourseSubjects) {
        await course.ensureSubject(
          subjectId: subject.id,
          title: subject.title,
          order: subject.order,
        );
      }

      const courseQuestionCount = 250;
      await course.saveNote(
        id: 'uploaded-polity-note',
        subjectId: 'polity',
        subjectTitle: 'Polity',
        subjectOrder: 0,
        title: 'Uploaded Polity Notes',
        chapterTitle: 'Uploaded Polity Chapter',
        markdown: 'Crash Course Polity printable notes body.',
        pdfUrl: '',
        pdfFileName: '',
        isFreePreview: true,
        order: 0,
        practiceQuestions: [
          for (var index = 0; index < courseQuestionCount; index++)
            TestQuestion(
              question: 'Crash Course MCQ $index?',
              options: const ['A', 'B', 'C', 'D'],
              correctIndex: index % 4,
              explanation: 'Course explanation $index',
              subjectId: 'group_c_starter_polity',
              subjectTitle: 'Polity',
            ),
        ],
      );
      for (var index = 0; index < 250; index++) {
        await firestore.collection('mcqs').doc('root-polity-$index').set({
          'setTitle': 'Root Polity Set ${index ~/ 25 + 1}',
          'subject': 'Polity',
          'subjectId': 'group_c_starter_polity',
          'question': 'Root MCQ $index?',
          'options': ['A', 'B', 'C', 'D'],
          'correctIndex': index % 4,
          'explanation': 'Root explanation $index',
          'order': 250 + index,
          'examId': kGroupCPrelimsExamId,
          'targetGroup': 'groupC',
          'published': true,
          'status': 'published',
          'isFreePreview': true,
        });
      }

      expect((await firestore.collection('subjects').get()).docs, isEmpty);
      final enrollment = GroupCRevisionCourseRepository(firestore: firestore);
      await enrollment.startCourse('student');
      await firestore
          .collection('entitlements')
          .doc('student_mission-24-jan-99')
          .set({
            'uid': 'student',
            'batchId': 'mission-24-jan-99',
            'unlocked': true,
            'status': 'PAID',
          });

      await tester.pumpWidget(
        MaterialApp(
          home: GroupCRevisionCourseScreen(
            repository: enrollment,
            uid: 'student',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('विषयनिहाय (Subject-Wise)'));
      await tester.pumpAndSettle();

      for (final title in [
        'राज्यशास्त्र',
        'अर्थव्यवस्था',
        'इतिहास',
        'भूगोल',
        'सामान्य विज्ञान',
        'चालू घडामोडी',
        'अंकगणित / बुद्धिमत्ता',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.textContaining('No published subjects yet'), findsNothing);

      await tester.tap(find.text('राज्यशास्त्र'));
      await tester.pumpAndSettle();
      expect(find.text('Uploaded Polity Chapter'), findsOneWidget);

      final uploadedNote = await course
          .revisionNotes('polity')
          .doc('uploaded-polity-note')
          .get();
      expect(
        uploadedNote.data()?['markdown'],
        'Crash Course Polity printable notes body.',
      );

      await tester.tap(find.text('MCQ सराव बँक (Subject MCQ Bank)'));
      await tester.pumpAndSettle();
      expect(find.byType(SubjectMcqBankScreen), findsOneWidget);
      expect(find.text('500 MCQs · 20 practice sets'), findsOneWidget);
      expect(find.byKey(const ValueKey('quick-random-25')), findsOneWidget);
      expect(find.text('MCQ Set 1'), findsOneWidget);
    },
  );
}

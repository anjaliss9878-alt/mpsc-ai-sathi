import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/group_c_batch_seeder.dart';
import 'package:mpsc_combine_ai/data/student_onboarding.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/diagnostic_service.dart';
import 'package:mpsc_combine_ai/services/mcq_repository.dart';

void main() {
  test(
    'pricing is absent until saved and updates without overwriting course',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repo = CrashCourseRepository(firestore: firestore);
      await repo.course.set({'title': 'Existing course'});
      expect(await repo.watchPricing().first, isNull);
      await repo.savePricing(
        const GroupCCoursePricing(
          sellingPrice: 499,
          mrp: 999,
          offerLabel: 'Offer',
        ),
      );
      final pricing = (await repo.watchPricing().first)!;
      expect(pricing.sellingPrice, 499);
      expect(pricing.mrp, 999);
      expect(pricing.offerLabel, 'Offer');
      expect((await repo.course.get()).data()!['title'], 'Existing course');
      expect(
        () => GroupCCoursePricing.fromMap({'sellingPrice': 100, 'mrp': 50}),
        throwsFormatException,
      );
    },
  );

  test('cleanup removes unchanged starter MCQs only', () async {
    final firestore = FakeFirebaseFirestore();
    await seedGroupCStarterContent(firestore: firestore);
    final mcqs = await firestore.collection('mcqs').get();
    expect(mcqs.docs.length, 16);
    final edited = mcqs.docs.first.reference;
    await edited.update({'question': 'Admin-authored question'});
    await firestore.collection('users').doc('student').set({'enrolled': true});
    await firestore.collection('admins').doc('admin').set({'active': true});
    await firestore.collection('tests').doc('sample_test').set({
      'title': 'Possibly authored',
    });

    expect(
      await clearUnchangedGroupCStarterQuestions(firestore: firestore),
      15,
    );
    expect((await edited.get()).exists, isTrue);
    expect(
      (await firestore.collection('users').doc('student').get()).exists,
      isTrue,
    );
    expect(
      (await firestore.collection('admins').doc('admin').get()).exists,
      isTrue,
    );
    expect(
      (await firestore.collection('tests').doc('sample_test').get()).exists,
      isTrue,
    );
    expect(await clearUnchangedGroupCStarterQuestions(firestore: firestore), 0);
  });

  test('MCQ editing preserves the current preview flag', () async {
    final firestore = FakeFirebaseFirestore();
    final repo = CrashCourseRepository(firestore: firestore);
    const test = TestItem(
      id: 'test',
      title: 'Original',
      subtitle: '',
      durationSeconds: 60,
      correctMarks: 1,
      negativeMarks: 0,
      questions: [],
      order: 0,
    );
    await repo.saveMcqTest(
      id: test.id,
      subjectId: 'history',
      subjectTitle: 'History',
      subjectOrder: 0,
      test: test,
      isFreePreview: false,
    );
    await repo.setMcqTestFreePreview('history', test.id, true);
    await repo.updateMcqTest('history', test.copyWith(title: 'Edited'));
    final updated = (await repo.watchMcqTests('history').first).single;
    expect(updated.test.title, 'Edited');
    expect(updated.isFreePreview, isTrue);
    await repo.setMcqTestFreePreview('history', test.id, false);
    await repo.updateMcqTest(
      'history',
      test.copyWith(title: 'Edited again', isFreePreview: true),
    );
    final editedAgain = (await repo.watchMcqTests('history').first).single;
    expect(editedAgain.test.title, 'Edited again');
    expect(editedAgain.isFreePreview, isFalse);
    await repo.deleteMcqTest('history', test.id);
    expect(await repo.watchMcqTests('history').first, isEmpty);
  });

  test(
    'diagnostics load only tagged published MCQs for the target exam',
    () async {
      final firestore = FakeFirebaseFirestore();
      final mcqs = McqRepository(firestore: firestore);
      final service = DiagnosticService(mcqs: mcqs);
      expect(await service.questionsForExam(kTargetExamGroupCPrelims), isEmpty);
      const item = McqItem(
        id: '',
        setTitle: 'Diagnostic',
        subject: 'History',
        difficulty: 'Easy',
        question: 'Authored question',
        options: ['A', 'B'],
        correctIndex: 1,
        explanation: '',
        order: 0,
        examId: kGroupCPrelimsExamId,
        targetGroup: 'groupC',
        tags: ['diagnostic:history'],
      );
      await mcqs.add(item);
      await mcqs.add(
        item.copyWith(question: 'Wrong exam', examId: kGroupBCombinedExamId),
      );
      await mcqs.add(item.copyWith(question: 'Ordinary', tags: []));
      final questions = await service.questionsForExam(
        kTargetExamGroupCPrelims,
      );
      expect(questions.map((q) => q.question), ['Authored question']);
      expect(questions.single.areaId, 'history');
      final result = service.score(
        attemptId: 'attempt',
        targetExam: kTargetExamGroupCPrelims,
        questions: questions,
        selected: [1],
      );
      expect(result.areaResults.single.subjectId, isEmpty);
      await mcqs.add(item.copyWith(tags: ['diagnostic:']));
      await expectLater(
        service.questionsForExam(kTargetExamGroupCPrelims),
        throwsFormatException,
      );
    },
  );

  test(
    'MCQ normalization preserves explicit exams and supports legacy Group C',
    () async {
      final firestore = FakeFirebaseFirestore();
      final collection = firestore.collection('mcqs');
      final base = <String, dynamic>{
        'question': 'Question',
        'options': ['A', 'B'],
        'targetGroup': 'groupC',
        'subjectId': kGroupCPrelimsSubjectIds.first,
        'published': true,
      };
      await collection.doc('wrong').set({
        ...base,
        'examId': kGroupBCombinedExamId,
      });
      await collection.doc('default').set({...base, 'examId': kDefaultExamId});
      await collection.doc('legacy').set(base);
      await collection.doc('alias').set({...base, 'examId': 'group_c'});

      final items = await McqRepository(
        firestore: firestore,
      ).watchPublished().first;
      final byId = {for (final item in items) item.id: item};
      expect(byId['wrong']!.examId, kGroupBCombinedExamId);
      expect(byId['default']!.examId, kDefaultExamId);
      expect(byId['legacy']!.examId, kGroupCPrelimsExamId);
      expect(byId['alias']!.examId, kGroupCPrelimsExamId);
    },
  );
}

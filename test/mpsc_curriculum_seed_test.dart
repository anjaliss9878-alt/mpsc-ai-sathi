import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/seed/mpsc_curriculum_seeder.dart';
import 'package:mpsc_combine_ai/data/subject_notes_data.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/data/student_curriculum.dart';

void main() {
  test('Group C Prelims is isolated from shared Combine and Group B', () {
    final exam = ExamItem.groupCPrelims();
    expect(exam.id, kGroupCPrelimsExamId);
    expect(exam.stages.single.id, kExamStagePrelims);
    expect(exam.papers.single.stageId, kExamStagePrelims);

    final groupCSubject = SubjectItem(
      id: kGroupCPrelimsSubjectIds.first,
      title: 'इतिहास',
      subtitle: 'Group C',
      iconName: 'history',
      order: 0,
      examId: kGroupCPrelimsExamId,
    );
    expect(subjectBelongsToExam(groupCSubject, kGroupCPrelimsExamId), isTrue);
    expect(subjectBelongsToExam(groupCSubject, kDefaultExamId), isFalse);
    expect(
      adminSubjectBelongsToExam(
        groupCSubject.copyWith(examId: kDefaultExamId),
        kGroupCPrelimsExamId,
      ),
      isTrue,
    );
    expect(
      adminSubjectBelongsToExam(
        groupCSubject.copyWith(examId: kDefaultExamId),
        kDefaultExamId,
      ),
      isFalse,
    );
    expect(
      resolvedContentExamId(examId: '', subjectId: groupCSubject.id),
      kGroupCPrelimsExamId,
    );
  });

  test('curriculum catalog has 10 subjects and full topic lists', () {
    expect(mpscCurriculumSubjectCount, 10);
    expect(mpscCurriculumTopicCount, 144);
    expect(subjectNotesCatalog.first.title, 'राज्यशास्त्र');
    expect(
      subjectNotesCatalog.first.topics,
      contains('महत्त्वाच्या घटनादुरुस्त्या'),
    );
    expect(subjectNotesCatalog.last.title, 'इंग्रजी');
    expect(subjectNotesCatalog.last.topics, contains('Sentence Correction'));
  });

  test('seedMpscCurriculumStructure is idempotent by slug', () async {
    final firestore = FakeFirebaseFirestore();
    final repo = NotesRepository(firestore: firestore);

    final first = await seedMpscCurriculumStructure(repository: repo);
    expect(first, contains('10 विषय'));
    expect(first, contains('144 टॉपिक'));

    final subjects = await repo.getSubjectsOnce();
    final combine = subjects
        .where((s) => s.examId == kDefaultExamId || s.examId.isEmpty)
        .toList();
    expect(combine, hasLength(10));
    expect(combine.every((s) => s.slug.isNotEmpty), isTrue);
    expect(combine.every((s) => s.published), isTrue);

    var topicTotal = 0;
    for (final s in combine) {
      final chapters = await repo.getChaptersOnce(s.id);
      topicTotal += chapters.length;
      expect(chapters.every((c) => c.slug.isNotEmpty), isTrue);
      expect(chapters.every((c) => c.published), isTrue);
    }
    expect(topicTotal, 144);

    final second = await seedMpscCurriculumStructure(repository: repo);
    expect(second, contains('+0'));
    final subjectsAgain = await repo.getSubjectsOnce();
    expect(
      subjectsAgain.where(
        (s) => s.examId == kDefaultExamId || s.examId.isEmpty,
      ),
      hasLength(10),
    );
    expect(
      subjectsAgain.where((s) => s.examId == kGroupBCombinedExamId),
      hasLength(4),
    );
    final groupC = subjectsAgain
        .where((s) => s.examId == kGroupCPrelimsExamId)
        .toList();
    expect(groupC, hasLength(8));
    expect(groupC.every((s) => s.stageId == kExamStagePrelims), isTrue);
    final groupCChapters = await repo.getChaptersOnce(groupC.first.id);
    expect(groupCChapters, isNotEmpty);
    expect(
      groupCChapters.every((chapter) => chapter.examId == kGroupCPrelimsExamId),
      isTrue,
    );
  });

  test('published filters hide draft subjects/chapters', () async {
    final firestore = FakeFirebaseFirestore();
    final repo = NotesRepository(firestore: firestore);
    await seedMpscCurriculumStructure(repository: repo);
    final subjects = await repo.getSubjectsOnce();
    final first = subjects.firstWhere(
      (s) => s.examId == kDefaultExamId || s.examId.isEmpty,
    );
    await repo.updateSubject(first.copyWith(published: false));

    final published = await repo.watchPublishedSubjects().first;
    expect(published.any((s) => s.id == first.id), isFalse);
    expect(published.length, 21);
  });
}

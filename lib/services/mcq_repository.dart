import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/mcq_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/stream_combine.dart';

/// Reads/writes MCQ practice questions in Firestore at `mcqs/{id}`.
class McqRepository {
  McqRepository({
    FirebaseFirestore? firestore,
    this.includeGroupCCourseContent = false,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _crashCourseRepository = CrashCourseRepository(
         firestore: firestore ?? FirebaseFirestore.instance,
       );

  final FirebaseFirestore _firestore;
  final bool includeGroupCCourseContent;
  final CrashCourseRepository _crashCourseRepository;

  static const String collection = 'mcqs';

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection(collection);

  Stream<List<McqItem>> watchAll() {
    return _ref.snapshots().map((snap) {
      final items =
          snap.docs.map((d) => McqItem.fromMap(d.data(), d.id)).toList()
            ..sort((a, b) => a.order.compareTo(b.order));
      return items;
    });
  }

  /// Student practice: published workflow only. Drafts stay in Admin.
  Stream<List<McqItem>> watchPublished() {
    return _watchStudentVisible((q) => true);
  }

  /// MCQs whose [McqItem.subject] matches [subjectName] (case-insensitive),
  /// used by the Notes detail screen to show related practice questions.
  Stream<List<McqItem>> watchForSubject(String subjectName) {
    final needle = subjectName.trim().toLowerCase();
    if (needle.isEmpty) {
      return Stream.value(const []);
    }
    return _watchStudentVisible(
      (q) =>
          q.subject.trim().toLowerCase() == needle ||
          q.subject.trim().toLowerCase().contains(needle) ||
          needle.contains(q.subject.trim().toLowerCase()),
    );
  }

  /// MCQs linked to a Firestore chapter id (preferred over name matching).
  Stream<List<McqItem>> watchForChapter(String chapterId) {
    if (chapterId.isEmpty) return Stream.value(const []);
    return _watchStudentVisible(
      (q) => contentLinkedToTopic(
        topicId: chapterId,
        topicIdField: q.topicId,
        chapterIdField: q.chapterId,
      ),
    );
  }

  /// MCQs for a subject id, published only.
  Stream<List<McqItem>> watchForSubjectId(String subjectId) {
    if (subjectId.isEmpty) return Stream.value(const []);
    return _watchStudentVisible((q) => q.subjectId == subjectId);
  }

  Stream<List<McqItem>> _watchStudentVisible(bool Function(McqItem q) extra) {
    final root = Stream<List<McqItem>>.multi((controller) {
      StreamSubscription<List<McqItem>>? sub;
      var usingFallback = false;

      List<McqItem> filter(List<McqItem> all) =>
          all.where((q) => q.isStudentVisible && extra(q)).toList();

      void listenPublished({required bool requirePublishedStatus}) {
        Query<Map<String, dynamic>> query = _ref.where(
          'published',
          isEqualTo: true,
        );
        if (requirePublishedStatus) {
          query = query.where('status', isEqualTo: 'published');
        }
        sub = query
            .snapshots()
            .map((snap) {
              final items =
                  snap.docs
                      .map(
                        (d) => _normalizeGroupCQuestion(
                          McqItem.fromMap(d.data(), d.id),
                        ),
                      )
                      .toList()
                    ..sort((a, b) => a.order.compareTo(b.order));
              return filter(items);
            })
            .listen(
              controller.add,
              onError: (Object error, StackTrace stackTrace) {
                if (!usingFallback &&
                    !requirePublishedStatus &&
                    error.toString().contains('permission-denied')) {
                  usingFallback = true;
                  sub?.cancel();
                  listenPublished(requirePublishedStatus: true);
                  return;
                }
                controller.addError(error, stackTrace);
              },
              onDone: controller.close,
            );
      }

      sub = _ref
          .snapshots()
          .map(
            (snap) => filter(
              snap.docs
                  .map(
                    (d) => _normalizeGroupCQuestion(
                      McqItem.fromMap(d.data(), d.id),
                    ),
                  )
                  .toList(),
            ),
          )
          .listen(
            controller.add,
            onError: (Object error, StackTrace stackTrace) {
              if (!usingFallback &&
                  error.toString().contains('permission-denied')) {
                usingFallback = true;
                sub?.cancel();
                listenPublished(requirePublishedStatus: false);
                return;
              }
              controller.addError(error, stackTrace);
            },
            onDone: controller.close,
          );
      controller.onCancel = () async {
        await sub?.cancel();
      };
    });
    if (!includeGroupCCourseContent) return root;

    final courseNotes = withInitialValue(
      _crashCourseRepository.watchAllPublishedNotes().map(_mcqsFromCourseNotes),
      const <McqItem>[],
    );
    final courseTests = withInitialValue(
      _crashCourseRepository.watchAllPublishedMcqTests().map(
        _mcqsFromCourseTests,
      ),
      const <McqItem>[],
    );
    final course = withInitialValue(
      combineLatest2(
        courseNotes,
        courseTests,
        (notes, tests) => [...notes, ...tests],
      ),
      const <McqItem>[],
    );
    return combineLatest2(
      withInitialValue(root, const <McqItem>[]),
      course,
      (rootItems, courseItems) => [...rootItems, ...courseItems.where(extra)],
    );
  }

  List<McqItem> _mcqsFromCourseNotes(List<GroupCCrashCourseNote> notes) => [
    for (final note in notes)
      for (var index = 0; index < note.practiceQuestions.length; index++)
        _courseMcq(
          id: 'course-note:${note.id}:$index',
          setTitle: note.chapterTitle.trim().isNotEmpty
              ? note.chapterTitle
              : note.title,
          subjectId: note.subjectId,
          subject: note.subjectId,
          chapterId: note.chapterId.trim().isNotEmpty
              ? note.chapterId
              : note.id,
          question: note.practiceQuestions[index].question,
          options: note.practiceQuestions[index].options,
          correctIndex: note.practiceQuestions[index].correctIndex,
          explanation: note.practiceQuestions[index].explanation,
          order: note.order * 1000 + index,
        ),
  ];

  List<McqItem> _mcqsFromCourseTests(List<GroupCMcqTest> tests) => [
    for (final item in tests)
      for (var index = 0; index < item.test.questions.length; index++)
        _courseMcq(
          id: 'course-test:${item.test.id}:$index',
          setTitle: item.test.title,
          subjectId: item.test.subjectId,
          subject: item.test.questions[index].subjectTitle.isEmpty
              ? item.test.subjectId
              : item.test.questions[index].subjectTitle,
          chapterId: item.test.questions[index].chapterId.isNotEmpty
              ? item.test.questions[index].chapterId
              : item.test.chapterId,
          question: item.test.questions[index].question,
          options: item.test.questions[index].options,
          correctIndex: item.test.questions[index].correctIndex,
          explanation: item.test.questions[index].explanation,
          order: item.test.order * 1000 + index,
        ),
  ];

  McqItem _courseMcq({
    required String id,
    required String setTitle,
    required String subjectId,
    required String subject,
    required String chapterId,
    required String question,
    required List<String> options,
    required int correctIndex,
    required String explanation,
    required int order,
  }) => McqItem(
    id: id,
    setTitle: setTitle,
    subject: subject,
    question: question,
    options: options,
    correctIndex: correctIndex,
    explanation: explanation,
    difficulty: 'Medium',
    order: order,
    subjectId: _canonicalCourseSubjectId(subjectId),
    chapterId: chapterId,
    examId: kGroupCPrelimsExamId,
    targetGroup: 'groupC',
  );

  McqItem _normalizeGroupCQuestion(McqItem item) {
    final normalizedExamId = item.examId.trim().toLowerCase();
    final normalizedTarget = item.targetGroup.trim().toLowerCase().replaceAll(
      RegExp(r'[\s_-]'),
      '',
    );
    final isGroupC =
        isGroupCPrelimsSubjectId(item.subjectId) ||
        groupCCrashCourseSubjects.any(
          (subject) =>
              subject.id == item.subjectId ||
              subject.pyqSubjectIds.contains(item.subjectId),
        ) ||
        const {
          kGroupCPrelimsExamId,
          'group_c_prelims',
          'group_c',
          'mpsc_group_c',
          'mpsc_group_c_combined',
        }.contains(normalizedExamId) ||
        normalizedTarget == 'groupc';
    return isGroupC
        ? item.copyWith(examId: kGroupCPrelimsExamId, targetGroup: 'groupC')
        : item;
  }

  String _canonicalCourseSubjectId(String courseSubjectId) {
    for (final subject in groupCCrashCourseSubjects) {
      if (subject.id == courseSubjectId) return subject.pyqSubjectIds.first;
    }
    return courseSubjectId;
  }

  Future<String> add(McqItem item) async {
    final doc = await _ref.add(item.toMap());
    return doc.id;
  }

  /// Creates an MCQ by stable ID without duplicating an equivalent chapter MCQ.
  Future<bool> createIfAbsent(McqItem item) async {
    return await createManyIfAbsent([item]) == 1;
  }

  /// Imports MCQs efficiently while preserving documents already in Firestore.
  ///
  /// Existing questions are read once per chapter; writes are committed in
  /// bounded transactions so large subject sets do not require one query per
  /// question.
  Future<int> createManyIfAbsent(List<McqItem> items) async {
    if (items.isEmpty) return 0;
    for (final item in items) {
      if (item.id.trim().isEmpty || item.chapterId.trim().isEmpty) {
        throw ArgumentError('Every MCQ needs an id and chapterId.');
      }
    }

    final existingIds = <String>{};
    final seenQuestions = <String>{};
    final chapterIds = items.map((item) => item.chapterId).toSet();
    for (final chapterId in chapterIds) {
      final docs = await _ref.where('chapterId', isEqualTo: chapterId).get();
      for (final doc in docs.docs) {
        existingIds.add(doc.id);
        final data = doc.data();
        seenQuestions.add(
          _mcqIdentity(
            data['question'] as String? ?? '',
            _stringList(data['options']),
          ),
        );
      }
    }

    final eligible = <McqItem>[];
    final consideredIds = <String>{};
    for (final item in items) {
      if (!consideredIds.add(item.id) || existingIds.contains(item.id)) {
        continue;
      }
      final identity = _mcqIdentity(item.question, item.options);
      if (!seenQuestions.add(identity)) continue;
      eligible.add(item);
    }

    const transactionLimit = 400;
    var created = 0;
    for (var start = 0; start < eligible.length; start += transactionLimit) {
      final end = (start + transactionLimit).clamp(0, eligible.length).toInt();
      final chunk = eligible.sublist(start, end);
      created += await _firestore.runTransaction<int>((transaction) async {
        final refs = [for (final item in chunk) _ref.doc(item.id)];
        final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final ref in refs) {
          snapshots.add(await transaction.get(ref));
        }
        var inserted = 0;
        for (var index = 0; index < chunk.length; index++) {
          if (snapshots[index].exists) continue;
          transaction.set(refs[index], chunk[index].toMap());
          inserted++;
        }
        return inserted;
      });
    }
    return created;
  }

  Future<void> update(McqItem item) async {
    await _ref.doc(item.id).set(item.toMap(), SetOptions(merge: true));
  }

  Future<void> delete(String id) async {
    await _ref.doc(id).delete();
  }
}

String _mcqIdentity(String question, List<String> options) => [
  _normalizeQuestion(question),
  ...options.map(_normalizeQuestion),
].join('\u0000');

String _normalizeQuestion(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

List<String> _stringList(Object? value) {
  if (value is! Iterable) return const [];
  return value.map((item) => item.toString()).map(_normalizeQuestion).toList();
}

/// Shared instance used by both the student MCQ Practice screen and the
/// Admin Panel.
final McqRepository mcqRepository = McqRepository();

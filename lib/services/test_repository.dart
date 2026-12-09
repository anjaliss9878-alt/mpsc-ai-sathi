import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

/// Reads/writes Mock Test / CBT papers in Firestore at `tests/{id}`.
class TestRepository {
  TestRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String collection = 'tests';

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection(collection);

  Stream<List<TestItem>> watchAll() {
    return _ref
        .orderBy('order')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => TestItem.fromMap(d.data(), d.id)).toList(),
        );
  }

  /// Student Tests / Mock Tests: published papers only. Legacy docs without
  /// `published` parse as published so existing papers stay visible.
  Stream<List<TestItem>> watchPublished({
    String? examId,
    String? subjectId,
    String? chapterId,
    String? courseSlotId,
    String? courseTestType,
  }) {
    return _watchStudentVisible((test) {
      if (examId != null && examId.isNotEmpty && test.examId != examId) {
        return false;
      }
      if (subjectId != null && test.subjectId != subjectId) return false;
      if (chapterId != null &&
          chapterId.isNotEmpty &&
          test.chapterId != chapterId &&
          !test.questions.any((question) => question.chapterId == chapterId)) {
        return false;
      }
      if (courseSlotId != null && test.courseSlotId != courseSlotId) {
        return false;
      }
      if (courseTestType != null && test.courseTestType != courseTestType) {
        return false;
      }
      return true;
    });
  }

  Stream<List<TestItem>> watchRevisionCourseSlot(String slotId) =>
      watchPublished(examId: kGroupCPrelimsExamId, courseSlotId: slotId);

  Stream<List<TestItem>> watchFullLengthGroupCTests() => watchPublished(
    examId: kGroupCPrelimsExamId,
    courseTestType: 'full_length',
  );

  Stream<List<TestItem>> watchForTopic(String topicId) {
    if (topicId.isEmpty) return Stream.value(const []);
    return _watchStudentVisible(
      (t) => contentLinkedToTopic(
        topicId: topicId,
        topicIdField: t.topicId,
        chapterIdField: t.chapterId,
        topicIds: t.topicIds,
      ),
    );
  }

  Stream<List<TestItem>> _watchStudentVisible(bool Function(TestItem t) extra) {
    return Stream.multi((controller) {
      StreamSubscription<List<TestItem>>? sub;
      var usingFallback = false;

      List<TestItem> filter(List<TestItem> all) =>
          all.where((t) => t.isStudentVisible && extra(t)).toList();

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
                        (d) => _normalizeGroupCTest(
                          TestItem.fromMap(d.data(), d.id),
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
                    (d) => _normalizeGroupCTest(
                      TestItem.fromMap(d.data(), d.id),
                    ),
                  )
                  .toList()
                ..sort((a, b) => a.order.compareTo(b.order)),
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
  }

  TestItem _normalizeGroupCTest(TestItem test) {
    final normalizedExamId = test.examId.trim().toLowerCase();
    final normalizedTarget = test.targetGroup
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_-]'), '');
    final subjectIds = [
      test.subjectId,
      for (final question in test.questions) question.subjectId,
    ];
    final isGroupC =
        subjectIds.any(
          (id) =>
              isGroupCPrelimsSubjectId(id) ||
              groupCCrashCourseSubjects.any(
                (subject) =>
                    subject.id == id || subject.pyqSubjectIds.contains(id),
              ),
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
        ? test.copyWith(examId: kGroupCPrelimsExamId, targetGroup: 'groupC')
        : test;
  }

  Future<TestItem?> getById(String id) async {
    final doc = await _ref.doc(id).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return TestItem.fromMap(data, doc.id);
  }

  Future<String> add(TestItem item) async {
    final doc = await _ref.add(item.toMap());
    return doc.id;
  }

  /// Adds a course test once, preserving any already-authored test document.
  Future<bool> createIfAbsent(TestItem item) async {
    if (item.id.trim().isEmpty || item.courseSlotId.trim().isEmpty) {
      throw ArgumentError('A test id and courseSlotId are required.');
    }
    final ref = _ref.doc(item.id);
    if ((await ref.get()).exists) return false;
    final slot = await _ref
        .where('courseSlotId', isEqualTo: item.courseSlotId)
        .get();
    if (slot.docs.isNotEmpty) return false;
    return _firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(ref);
      if (snapshot.exists) return false;
      transaction.set(ref, item.toMap());
      return true;
    });
  }

  Future<void> update(TestItem item) async {
    await _ref.doc(item.id).set(item.toMap(), SetOptions(merge: true));
  }

  Future<void> delete(String id) async {
    await _ref.doc(id).delete();
  }
}

/// Shared instance used by both the student Mock Tests/CBT screens and the
/// Admin Panel.
final TestRepository testRepository = TestRepository();

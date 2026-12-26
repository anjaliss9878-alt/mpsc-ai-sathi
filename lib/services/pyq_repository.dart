import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/pyq_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';

/// Reads/writes Previous Year Question entries in Firestore at `pyqs/{id}`.
class PyqRepository {
  PyqRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _crashCourseRepository = CrashCourseRepository(firestore: firestore);

  final FirebaseFirestore _firestore;
  final CrashCourseRepository _crashCourseRepository;

  FirebaseFirestore get firestore => _firestore;

  static const String collection = 'pyqs';

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection(collection);

  Stream<List<PyqItem>> watchAll() {
    return _ref
        .orderBy('order')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => PyqItem.fromMap(d.data(), d.id)).toList(),
        );
  }

  Stream<List<PyqItem>> watchPublished() {
    return _watchStudentVisible((p) => true);
  }

  Stream<List<PyqItem>> watchForChapter(String chapterId) {
    if (chapterId.isEmpty) return Stream.value(const []);
    return _watchStudentVisible(
      (p) => contentLinkedToTopic(
        topicId: chapterId,
        topicIdField: p.topicId,
        chapterIdField: p.chapterId,
      ),
    );
  }

  Stream<List<PyqItem>> watchForSubjectId(String subjectId) {
    if (subjectId.isEmpty) return Stream.value(const []);
    return _watchStudentVisible((p) => p.subjectId == subjectId);
  }

  Stream<List<PyqItem>> _watchStudentVisible(bool Function(PyqItem p) extra) {
    return _crashCourseRepository
        .watchAccessibleDocuments(_ref, requireWorkflow: true)
        .map((documents) {
          final items =
              documents
                  .map(
                    (document) => PyqItem.fromMap(document.data(), document.id),
                  )
                  .where((pyq) => pyq.isStudentVisible && extra(pyq))
                  .toList()
                ..sort((a, b) => a.order.compareTo(b.order));
          return items;
        });
  }

  Future<String> add(PyqItem item) async {
    final doc = await _ref.add(item.toMap());
    return doc.id;
  }

  /// Creates a PYQ by stable ID without duplicating an equivalent chapter PYQ.
  Future<bool> createIfAbsent(PyqItem item) async {
    if (item.id.trim().isEmpty || item.chapterId.trim().isEmpty) {
      throw ArgumentError('A PYQ id and chapterId are required.');
    }
    final ref = _ref.doc(item.id);
    if ((await ref.get()).exists) return false;

    final chapterItems = await _ref
        .where('chapterId', isEqualTo: item.chapterId)
        .get();
    final question = _normalizePyqText(item.question);
    final examName = _normalizePyqText(item.examName);
    if (chapterItems.docs.any((doc) {
      final data = doc.data();
      return (data['year'] as num?)?.toInt() == item.year &&
          _normalizePyqText(data['examName'] as String? ?? '') == examName &&
          _normalizePyqText(data['question'] as String? ?? '') == question;
    })) {
      return false;
    }

    return _firestore.runTransaction<bool>((transaction) async {
      final snapshot = await transaction.get(ref);
      if (snapshot.exists) return false;
      transaction.set(ref, item.toMap());
      return true;
    });
  }

  Future<void> update(PyqItem item) async {
    await _ref.doc(item.id).set(item.toMap(), SetOptions(merge: true));
  }

  /// Approve / publish / unpublish without rewriting official question text.
  Future<void> updateWorkflow(String id, NoteWorkflowStatus status) async {
    if (id.isEmpty) return;
    await _ref.doc(id).set({
      'status': contentWorkflowStatusToString(status),
      'published': contentWorkflowPublishedFlag(status),
    }, SetOptions(merge: true));
  }

  Future<void> delete(String id) async {
    await _ref.doc(id).delete();
  }
}

String _normalizePyqText(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Shared instance used by both the student PYQ screen and the Admin Panel.
final PyqRepository pyqRepository = PyqRepository();

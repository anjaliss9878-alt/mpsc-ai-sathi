import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';

class GroupCRevisionEnrollment {
  const GroupCRevisionEnrollment({required this.startedAt});

  final DateTime startedAt;

  int dayNumber([DateTime? now]) {
    final today = now ?? DateTime.now();
    final start = DateTime(startedAt.year, startedAt.month, startedAt.day);
    final date = DateTime(today.year, today.month, today.day);
    return date.difference(start).inDays + 1;
  }

  bool get isComplete => dayNumber() > 40;
}

class GroupCRevisionCourseRepository {
  GroupCRevisionCourseRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  FirebaseFirestore get firestore => _firestore;

  DocumentReference<Map<String, dynamic>> _enrollmentRef(String uid) =>
      _firestore
          .collection('students')
          .doc(uid)
          .collection('revisionCourses')
          .doc(kGroupCRevisionCourseId);

  Future<GroupCRevisionEnrollment?> getEnrollment(String uid) async {
    final snapshot = await _enrollmentRef(uid).get();
    final startedAt = snapshot.data()?['startedAt'];
    if (!snapshot.exists || startedAt is! String) return null;
    final parsed = DateTime.tryParse(startedAt);
    if (parsed == null) {
      throw FormatException(
        'Invalid Group C revision course start date for student $uid.',
      );
    }
    return GroupCRevisionEnrollment(startedAt: parsed);
  }

  Stream<GroupCRevisionEnrollment?> watchEnrollment(String uid) =>
      _enrollmentRef(uid).snapshots().map((snapshot) {
        if (!snapshot.exists) return null;
        final startedAt = snapshot.data()?['startedAt'];
        if (startedAt is! String) {
          throw FormatException(
            'Group C revision course enrollment for student $uid has no '
            'valid start date.',
          );
        }
        final parsed = DateTime.tryParse(startedAt);
        if (parsed == null) {
          throw FormatException(
            'Invalid Group C revision course start date for student $uid.',
          );
        }
        return GroupCRevisionEnrollment(startedAt: parsed);
      });

  Future<GroupCRevisionEnrollment> startCourse(
    String uid, {
    DateTime? now,
  }) async {
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'Must not be empty.');
    }
    final ref = _enrollmentRef(uid);
    final snapshot = await ref.get();
    if (snapshot.exists) {
      final enrollment = await getEnrollment(uid);
      if (enrollment == null) {
        throw FormatException(
          'Group C revision course enrollment for student $uid has no valid '
          'start date.',
        );
      }
      return enrollment;
    }
    final startedAt = now ?? DateTime.now();
    await ref.set({
      'courseId': kGroupCRevisionCourseId,
      'startedAt': DateTime(
        startedAt.year,
        startedAt.month,
        startedAt.day,
      ).toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
    });
    return GroupCRevisionEnrollment(
      startedAt: DateTime(startedAt.year, startedAt.month, startedAt.day),
    );
  }
}

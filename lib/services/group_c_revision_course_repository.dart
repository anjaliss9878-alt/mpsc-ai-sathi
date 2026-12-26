import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/utils/stream_combine.dart';

const kMissionBatchId = 'mission-24-jan-99';

bool hasPaidOrLegacyStatus(Map<String, dynamic>? data) =>
    data != null && (!data.containsKey('status') || data['status'] == 'PAID');

bool isMissionPaidEntitlement(String uid, Map<String, dynamic>? data) =>
    data?['uid'] == uid &&
    data?['batchId'] == kMissionBatchId &&
    data?['unlocked'] == true &&
    hasPaidOrLegacyStatus(data);

class GroupCRevisionEnrollment {
  const GroupCRevisionEnrollment({required this.startedAt});

  final DateTime startedAt;

  int dayNumber([DateTime? now]) {
    final today = now ?? DateTime.now();
    final start = DateTime(startedAt.year, startedAt.month, startedAt.day);
    final date = DateTime(today.year, today.month, today.day);
    return date.difference(start).inDays + 1;
  }

  DateTime dayDate(int day) {
    if (day < 1 || day > kGroupCRevisionCourseLength) {
      throw RangeError.range(day, 1, kGroupCRevisionCourseLength, 'day');
    }
    final start = DateTime(startedAt.year, startedAt.month, startedAt.day);
    return start.add(Duration(days: day - 1));
  }

  bool isCompleteAt([DateTime? now]) =>
      dayNumber(now) > kGroupCRevisionCourseLength;

  bool get isComplete => isCompleteAt();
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

  DocumentReference<Map<String, dynamic>> _entitlementRef(String uid) =>
      _firestore.collection('entitlements').doc('${uid}_$kMissionBatchId');

  bool _isPaid(String uid, DocumentSnapshot<Map<String, dynamic>> snapshot) =>
      isMissionPaidEntitlement(uid, snapshot.data());

  CollectionReference<Map<String, dynamic>> _dayProgress(String uid) =>
      _firestore
          .collection('users')
          .doc(uid)
          .collection('revisionCourses')
          .doc(kGroupCRevisionCourseId)
          .collection('dayProgress');

  Stream<Set<String>> watchDayChecklist(String uid, int day) {
    _validateDay(day);
    if (uid.trim().isEmpty) return Stream.value(const <String>{});
    return _dayProgress(uid)
        .doc('$day')
        .snapshots()
        .map(
          (snapshot) => {
            for (final item
                in (snapshot.data()?['completedItems'] as List? ??
                    const <dynamic>[]))
              if (item is String) item,
          },
        );
  }

  Future<void> setDayChecklistItem({
    required String uid,
    required int day,
    required String itemId,
    required bool complete,
  }) async {
    if (uid.trim().isEmpty) {
      throw ArgumentError.value(uid, 'uid', 'Must not be empty.');
    }
    if (itemId.trim().isEmpty) {
      throw ArgumentError.value(itemId, 'itemId', 'Must not be empty.');
    }
    _validateDay(day);
    await _dayProgress(uid).doc('$day').set({
      'completedItems': complete
          ? FieldValue.arrayUnion([itemId])
          : FieldValue.arrayRemove([itemId]),
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  void _validateDay(int day) {
    if (day < 1 || day > kGroupCRevisionCourseLength) {
      throw RangeError.range(day, 1, kGroupCRevisionCourseLength, 'day');
    }
  }

  Future<GroupCRevisionEnrollment?> getEnrollment(String uid) async {
    final snapshot = await _enrollmentRef(uid).get(
      const GetOptions(source: Source.server),
    );
    final entitlement = await _entitlementRef(uid).get(
      const GetOptions(source: Source.server),
    );
    if (snapshot.metadata.hasPendingWrites ||
        entitlement.metadata.hasPendingWrites) {
      return null;
    }
    if (!_isPaid(uid, entitlement)) return null;
    final data = snapshot.data();
    if (!hasPaidOrLegacyStatus(data)) return null;
    final startedAt = data?['startedAt'];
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
      combineLatest2(
        _enrollmentRef(uid).snapshots(includeMetadataChanges: true),
        _entitlementRef(uid).snapshots(includeMetadataChanges: true),
        (snapshot, entitlement) => (snapshot, entitlement),
      ).map((pair) {
        final (snapshot, entitlement) = pair;
        if (snapshot.metadata.isFromCache ||
            entitlement.metadata.isFromCache ||
            snapshot.metadata.hasPendingWrites ||
            entitlement.metadata.hasPendingWrites ||
            !_isPaid(uid, entitlement) ||
            !snapshot.exists) {
          return null;
        }
        final data = snapshot.data();
        if (!hasPaidOrLegacyStatus(data)) return null;
        final startedAt = data?['startedAt'];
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

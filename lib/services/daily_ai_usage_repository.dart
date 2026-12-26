import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/data/mpsc_group_c_revision_course.dart';
import 'package:mpsc_combine_ai/rag/rag_exceptions.dart';
import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

class DailyAiUsageRepository {
  DailyAiUsageRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<void> consumeQuery(String uid, {DateTime? now}) async {
    final date = now ?? DateTime.now();
    final dayKey =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final studentRef = _firestore.collection('students').doc(uid);
    final enrollmentRef = studentRef
        .collection('revisionCourses')
        .doc(kGroupCRevisionCourseId);
    final entitlementRef = _firestore
        .collection('entitlements')
        .doc('${uid}_$kMissionBatchId');
    final usageRef = studentRef.collection('dailyAiUsage').doc(dayKey);

    await _firestore.runTransaction<void>((transaction) async {
      final enrollmentSnapshot = await transaction.get(enrollmentRef);
      final entitlementSnapshot = await transaction.get(entitlementRef);
      final usageSnapshot = await transaction.get(usageRef);
      final enrollment = enrollmentSnapshot.data();
      final startedAt = enrollment?['startedAt'];
      final isEnrolled =
          enrollmentSnapshot.exists &&
          hasPaidOrLegacyStatus(enrollment) &&
          startedAt is String &&
          DateTime.tryParse(startedAt) != null &&
          isMissionPaidEntitlement(uid, entitlementSnapshot.data());
      final limit = isEnrolled ? 25 : 5;
      final count = (usageSnapshot.data()?['count'] as num?)?.toInt() ?? 0;
      if (count >= limit) {
        throw RagException(
          'daily_ai_limit',
          'आजची AI प्रश्न मर्यादा संपली आहे ($count/$limit). उद्या पुन्हा प्रयत्न करा किंवा कोर्समध्ये प्रवेश घ्या.\n'
              '(You have reached today’s AI limit ($count/$limit). Try again tomorrow or enroll for a course.)',
        );
      }

      transaction.set(usageRef, {
        'date': dayKey,
        'count': count + 1,
        'limit': limit,
        'updatedAt': DateTime.now().toIso8601String(),
      });
    });
  }
}

final DailyAiUsageRepository dailyAiUsageRepository = DailyAiUsageRepository();

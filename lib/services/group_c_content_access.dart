import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

/// Test override for enrollment-based paid-content access.
bool openAccessForTesting = false;

class GroupCContentAccess {
  GroupCContentAccess({this.enrollmentRepository});

  final GroupCRevisionCourseRepository? enrollmentRepository;

  Future<bool> canAccessPaidContent(String uid) async {
    if (openAccessForTesting) return true;
    final repository = enrollmentRepository ?? GroupCRevisionCourseRepository();
    return await repository.getEnrollment(uid) != null;
  }
}

final GroupCContentAccess groupCContentAccess = GroupCContentAccess();

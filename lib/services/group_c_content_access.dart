import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

/// Single switch for paid-content gating. While `true` every signed-in
/// student can open all paid courses, notes, tests and videos (open testing).
/// Set to `false` to re-enable enrollment-based paywall locks (tests flip it
/// to exercise the locked behavior).
bool openAccessForTesting = true;

class GroupCContentAccess {
  GroupCContentAccess({this._enrollmentRepository});

  final GroupCRevisionCourseRepository? _enrollmentRepository;

  Future<bool> canAccessPaidContent(String uid) async {
    if (openAccessForTesting) return true;
    final repository =
        _enrollmentRepository ?? GroupCRevisionCourseRepository();
    return await repository.getEnrollment(uid) != null;
  }
}

final GroupCContentAccess groupCContentAccess = GroupCContentAccess();

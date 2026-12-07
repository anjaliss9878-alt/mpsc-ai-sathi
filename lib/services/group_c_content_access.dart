import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

class GroupCContentAccess {
  GroupCContentAccess({
    GroupCRevisionCourseRepository? enrollmentRepository,
  }) : _enrollmentRepository =
           enrollmentRepository ?? GroupCRevisionCourseRepository();

  final GroupCRevisionCourseRepository _enrollmentRepository;

  Future<bool> canAccessPaidContent(String uid) async {
    return await _enrollmentRepository.getEnrollment(uid) != null;
  }
}

final GroupCContentAccess groupCContentAccess = GroupCContentAccess();

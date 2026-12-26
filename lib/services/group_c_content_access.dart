import 'package:mpsc_combine_ai/services/group_c_revision_course_repository.dart';

class GroupCContentAccess {
  GroupCContentAccess({this.enrollmentRepository});

  final GroupCRevisionCourseRepository? enrollmentRepository;

  Future<bool> canAccessPaidContent(String uid) async {
    final repository = enrollmentRepository ?? GroupCRevisionCourseRepository();
    return await repository.getEnrollment(uid) != null;
  }
}

final GroupCContentAccess groupCContentAccess = GroupCContentAccess();

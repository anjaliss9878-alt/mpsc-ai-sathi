import 'package:mpsc_combine_ai/data/student_curriculum.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';

const String kAdminContentIndexDefaultExamId = kGroupBCombinedExamId;

bool adminContentIndexShowsSubject(SubjectItem subject, String examId) =>
    adminSubjectBelongsToExam(subject, examId);

List<ExamItem> adminContentIndexExamChoices(List<ExamItem> exams) {
  final choices = List<ExamItem>.of(exams);
  for (final exam in [
    ExamItem.groupBCombined(),
    ExamItem.groupCPrelims(),
    ExamItem.mpscCombine(),
  ]) {
    if (!choices.any((choice) => choice.id == exam.id)) {
      choices.add(exam);
    }
  }
  return choices;
}

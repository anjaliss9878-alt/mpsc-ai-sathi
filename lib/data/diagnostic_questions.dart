/// A diagnostic (placement) question, loaded from an authored Firestore MCQ.
class DiagnosticQuestion {
  const DiagnosticQuestion({
    required this.id,
    required this.areaId,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.explanation = '',
  });

  final String id;
  final String areaId;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
}

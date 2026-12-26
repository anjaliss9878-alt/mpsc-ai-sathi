import 'package:mpsc_combine_ai/models/content_index.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/utils/bilingual_text.dart';
import 'package:mpsc_combine_ai/utils/json_list.dart';

/// A Previous Year Question entry, stored in Firestore at `pyqs/{id}`.
///
/// Supports two authoring styles, chosen from the Admin Panel:
/// - **Paper link** (legacy/default): [title] + [subtitle] + a link to the
///   full paper/solutions ([fileUrl]).
/// - **Structured question**: an individual [year]/[examName] question with
///   its own [answer]/[explanation], enabling the "filter by year" list.
///
/// Content-index ids reuse Part 1 (`examId`, `subjectId`, `chapterId`,
/// `topicId`) plus [targetGroup]. There is no parallel subject tree.
class PyqItem {
  const PyqItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.fileUrl,
    required this.order,
    this.year,
    this.examName = '',
    this.question = '',
    this.questionEn = '',
    this.answer = '',
    this.explanation = '',
    this.explanationEn = '',
    this.videoUrl = '',
    this.subjectId = '',
    this.chapterId = '',
    this.subject = '',
    this.tags = const [],
    this.published = true,
    this.examId = kDefaultExamId,
    this.targetGroup = 'groupB',
    this.topicId = '',
    this.options = const [],
    this.optionsEn = const [],
    this.correctIndex = 0,
    this.difficulty = 'Medium',
    this.source = '',
    this.status = NoteWorkflowStatus.published,
    this.isFreePreview = false,
    this.isFreeDemo = false,
    this.isCancelled = false,
    this.marks = 1,
  });

  final String id;
  final String title;
  final String subtitle;
  final String fileUrl;
  final int order;

  final int? year;
  final String examName;
  final String question;
  final String questionEn;
  final String answer;
  final String explanation;
  final String explanationEn;
  final String videoUrl;

  final String subjectId;
  final String chapterId;
  final String subject;
  final List<String> tags;
  final bool published;

  final String examId;
  final String targetGroup;
  final String topicId;
  final List<String> options;
  final List<String> optionsEn;
  final int correctIndex;
  final String difficulty;
  final String source;
  final NoteWorkflowStatus status;
  final bool isFreePreview;
  final bool isFreeDemo;

  bool get isFree => isFreePreview || isFreeDemo;

  /// MPSC-cancelled question (bonus); shown in study mode but never scored.
  final bool isCancelled;
  final double marks;

  String get groupId => targetGroup;

  bool get isStructuredQuestion => question.isNotEmpty;

  // Older uploads stored `Marathi\nEnglish` in the Marathi fields with the
  // `*En` fields empty. These getters split that text at runtime so Marathi
  // mode shows only Marathi and English mode needs no AI translation.
  BilingualText get _questionParts => splitBilingualText(question);

  List<BilingualText> get _optionParts => [
    for (final option in options) splitBilingualText(option),
  ];

  bool get _hasBilingualText =>
      (_questionParts.marathi.isNotEmpty && _questionParts.english.isNotEmpty) ||
      _optionParts.any((part) => part.marathi.isNotEmpty && part.english.isNotEmpty);

  String get marathiQuestion => _marathiOr(_questionParts, question);

  List<String> get marathiOptions {
    final parts = _optionParts;
    return [
      for (var i = 0; i < parts.length; i++) _marathiOr(parts[i], options[i]),
    ];
  }

  String get marathiExplanation =>
      _marathiOr(splitBilingualText(explanation), explanation);

  // English-only text has no Marathi part; it is kept as-is.
  static String _marathiOr(BilingualText parts, String whole) =>
      parts.marathi.isNotEmpty ? parts.marathi : whole;

  String get englishQuestion =>
      questionEn.trim().isNotEmpty ? questionEn : _questionParts.english;

  /// One entry per option; empty where no English text is available.
  List<String> get englishOptions {
    final parts = _optionParts;
    return [
      for (var i = 0; i < parts.length; i++)
        i < optionsEn.length && optionsEn[i].trim().isNotEmpty
            ? optionsEn[i]
            : parts[i].english,
    ];
  }

  String get englishExplanation {
    if (explanationEn.trim().isNotEmpty) return explanationEn;
    final parts = splitBilingualText(explanation);
    return parts.marathi.isNotEmpty && parts.english.isNotEmpty
        ? parts.english
        : (_hasBilingualText && !RegExp(r'[\u0900-\u097F]').hasMatch(explanation)
            ? explanation
            : '');
  }

  bool get isStudentVisible =>
      published && contentWorkflowIsStudentVisible(status);

  /// Clean text for the existing RAG chunker (question, answer, year, index).
  String get searchableText {
    final buf = StringBuffer();
    if (year != null) buf.writeln('$year');
    if (examName.trim().isNotEmpty) buf.writeln(examName.trim());
    if (title.trim().isNotEmpty) buf.writeln(title.trim());
    if (subject.trim().isNotEmpty) buf.writeln(subject.trim());
    if (question.trim().isNotEmpty) buf.writeln(question.trim());
    for (var i = 0; i < options.length; i++) {
      final opt = options[i].trim();
      if (opt.isEmpty) continue;
      buf.writeln('${String.fromCharCode(65 + i)}) $opt');
    }
    if (answer.trim().isNotEmpty) buf.writeln(answer.trim());
    if (explanation.trim().isNotEmpty) buf.writeln(explanation.trim());
    if (subtitle.trim().isNotEmpty) buf.writeln(subtitle.trim());
    if (difficulty.trim().isNotEmpty) buf.writeln(difficulty.trim());
    if (source.trim().isNotEmpty) buf.writeln(source.trim());
    for (final tag in tags) {
      if (tag.trim().isNotEmpty) buf.writeln(tag.trim());
    }
    return buf.toString();
  }

  factory PyqItem.fromMap(Map<String, dynamic> map, String id) {
    final published = asBool(map['published'], defaultValue: true);
    final status = contentWorkflowStatusFromString(
      map['status'] as String?,
      published: published,
    );
    final target = (map['targetGroup'] as String?)?.trim().isNotEmpty == true
        ? (map['targetGroup'] as String).trim()
        : ((map['groupId'] as String?)?.trim() ?? '');
    return PyqItem(
      id: id,
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      fileUrl: map['fileUrl'] as String? ?? '',
      order: asInt(map['order']),
      year: (map['year'] as num?)?.toInt(),
      examName: map['examName'] as String? ?? '',
      question: map['question'] as String? ?? '',
      questionEn: map['questionEn'] as String? ?? '',
      answer: map['answer'] as String? ?? '',
      explanation: map['explanation'] as String? ?? '',
      explanationEn: map['explanationEn'] as String? ?? '',
      videoUrl: map['videoUrl'] as String? ?? '',
      subjectId: map['subjectId'] as String? ?? '',
      chapterId: map['chapterId'] as String? ?? '',
      subject: map['subject'] as String? ?? '',
      tags: asStringList(map['tags']),
      published: published && contentWorkflowPublishedFlag(status),
      examId: (map['examId'] as String?)?.trim().isNotEmpty == true
          ? (map['examId'] as String).trim()
          : kDefaultExamId,
      targetGroup: targetGroupToString(targetGroupFromString(target)),
      topicId: map['topicId'] as String? ?? '',
      options: asStringList(map['options']),
      optionsEn: asStringList(map['optionsEn']),
      correctIndex: asInt(map['correctIndex']),
      difficulty: map['difficulty'] as String? ?? 'Medium',
      source: map['source'] as String? ?? '',
      status: status,
      isFreePreview: map['isFreePreview'] == true,
      isFreeDemo: map['isFreeDemo'] == true,
      isCancelled: map['isCancelled'] == true,
      marks: (map['marks'] as num?)?.toDouble() ?? 1,
    );
  }

  Map<String, dynamic> toMap() {
    final group = targetGroupToString(targetGroupFromString(targetGroup));
    return {
      'title': title,
      'subtitle': subtitle,
      'fileUrl': fileUrl,
      'order': order,
      'year': year,
      'examYear': year,
      'isPyq': true,
      'examName': examName,
      'question': question,
      if (questionEn.isNotEmpty) 'questionEn': questionEn,
      'answer': answer,
      'explanation': explanation,
      if (explanationEn.isNotEmpty) 'explanationEn': explanationEn,
      'videoUrl': videoUrl,
      'subjectId': subjectId,
      'chapterId': chapterId,
      'subject': subject,
      'tags': tags,
      'published': published && contentWorkflowPublishedFlag(status),
      'examId': examId.isEmpty ? kDefaultExamId : examId,
      'targetGroup': group,
      'groupId': group,
      'topicId': topicId,
      'options': options,
      if (optionsEn.any((o) => o.isNotEmpty)) 'optionsEn': optionsEn,
      'correctIndex': correctIndex,
      'difficulty': difficulty,
      'source': source,
      'status': contentWorkflowStatusToString(status),
      'isFreePreview': isFreePreview,
      'isFreeDemo': isFreeDemo,
      'isCancelled': isCancelled,
      'marks': marks,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  PyqItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? fileUrl,
    int? order,
    int? year,
    String? examName,
    String? question,
    String? answer,
    String? explanation,
    String? videoUrl,
    String? subjectId,
    String? chapterId,
    String? subject,
    List<String>? tags,
    bool? published,
    String? examId,
    String? targetGroup,
    String? topicId,
    List<String>? options,
    int? correctIndex,
    String? difficulty,
    String? source,
    NoteWorkflowStatus? status,
    bool? isFreePreview,
    bool? isFreeDemo,
    bool? isCancelled,
    double? marks,
  }) {
    final nextStatus = status ?? this.status;
    return PyqItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      fileUrl: fileUrl ?? this.fileUrl,
      order: order ?? this.order,
      year: year ?? this.year,
      examName: examName ?? this.examName,
      question: question ?? this.question,
      questionEn: questionEn,
      answer: answer ?? this.answer,
      explanation: explanation ?? this.explanation,
      explanationEn: explanationEn,
      videoUrl: videoUrl ?? this.videoUrl,
      subjectId: subjectId ?? this.subjectId,
      chapterId: chapterId ?? this.chapterId,
      subject: subject ?? this.subject,
      tags: tags ?? this.tags,
      published: published ?? contentWorkflowPublishedFlag(nextStatus),
      examId: examId ?? this.examId,
      targetGroup: targetGroup ?? this.targetGroup,
      topicId: topicId ?? this.topicId,
      options: options ?? this.options,
      optionsEn: optionsEn,
      correctIndex: correctIndex ?? this.correctIndex,
      difficulty: difficulty ?? this.difficulty,
      source: source ?? this.source,
      status: nextStatus,
      isFreePreview: isFreePreview ?? this.isFreePreview,
      isFreeDemo: isFreeDemo ?? this.isFreeDemo,
      isCancelled: isCancelled ?? this.isCancelled,
      marks: marks ?? this.marks,
    );
  }
}

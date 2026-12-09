import 'package:mpsc_combine_ai/models/content_index.dart';

class PyqVideoItem {
  const PyqVideoItem({
    required this.id,
    required this.title,
    required this.subject,
    required this.videoUrl,
    this.subjectId = '',
    this.year,
    this.topic = '',
    this.description = '',
    this.order = 0,
    this.published = true,
    this.status = NoteWorkflowStatus.published,
  });

  final String id;
  final String title;
  final String subject;
  final String subjectId;
  final int? year;
  final String topic;
  final String description;
  final String videoUrl;
  final int order;
  final bool published;
  final NoteWorkflowStatus status;

  bool get isStudentVisible =>
      published && contentWorkflowIsStudentVisible(status);

  factory PyqVideoItem.fromMap(Map<String, dynamic> map, String id) {
    final published = map['published'] != false;
    final status = contentWorkflowStatusFromString(
      map['status'] as String?,
      published: published,
    );
    return PyqVideoItem(
      id: id,
      title: map['title'] as String? ?? '',
      subject: map['subject'] as String? ?? '',
      subjectId: map['subjectId'] as String? ?? '',
      year: (map['year'] as num?)?.toInt(),
      topic: map['topic'] as String? ?? '',
      description: map['description'] as String? ?? '',
      videoUrl: map['videoUrl'] as String? ?? '',
      order: (map['order'] as num?)?.toInt() ?? 0,
      published: published && contentWorkflowPublishedFlag(status),
      status: status,
    );
  }

  Map<String, dynamic> toMap() => {
    'title': title,
    'subject': subject,
    'subjectId': subjectId,
    'year': year,
    'topic': topic,
    'description': description,
    'videoUrl': videoUrl,
    'order': order,
    'published': published && contentWorkflowPublishedFlag(status),
    'status': contentWorkflowStatusToString(status),
    'updatedAt': DateTime.now().toIso8601String(),
  };
}

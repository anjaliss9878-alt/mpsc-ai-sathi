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
    this.isFreePreview = false,
    this.isFreeDemo = false,
    this.legacySubjectId = '',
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
  final bool isFreePreview;
  final bool isFreeDemo;

  bool get isFree => isFreePreview || isFreeDemo;

  /// Set for videos uploaded earlier under
  /// `crashCourses/group_c/subjects/{legacySubjectId}/pyqVideos/{id}`.
  final String legacySubjectId;

  bool get isLegacy => legacySubjectId.isNotEmpty;

  /// Unique across the shared collection and the legacy sub-collections.
  String get key => isLegacy ? '$legacySubjectId/$id' : id;

  bool get isStudentVisible =>
      published && contentWorkflowIsStudentVisible(status);

  PyqVideoItem copyWith({
    String? title,
    String? subject,
    String? subjectId,
    int? year,
    String? topic,
    String? description,
    String? videoUrl,
    bool? isFreePreview,
    bool? isFreeDemo,
  }) => PyqVideoItem(
    id: id,
    title: title ?? this.title,
    subject: subject ?? this.subject,
    subjectId: subjectId ?? this.subjectId,
    year: year ?? this.year,
    topic: topic ?? this.topic,
    description: description ?? this.description,
    videoUrl: videoUrl ?? this.videoUrl,
    order: order,
    published: published,
    status: status,
    isFreePreview: isFreePreview ?? this.isFreePreview,
    isFreeDemo: isFreeDemo ?? this.isFreeDemo,
    legacySubjectId: legacySubjectId,
  );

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
      isFreePreview: map['isFreePreview'] == true,
      isFreeDemo: map['isFreeDemo'] == true,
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
    'isFreePreview': isFreePreview,
    'isFreeDemo': isFreeDemo,
    'updatedAt': DateTime.now().toIso8601String(),
  };
}

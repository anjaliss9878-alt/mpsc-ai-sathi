import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/utils/stream_combine.dart';
import 'package:mpsc_combine_ai/utils/student_media.dart' show youtubeVideoId;

/// PYQ explanation videos.
///
/// New videos live in the shared `pyq_videos` collection. Videos uploaded
/// earlier through the Group C course uploader are read in place from
/// `crashCourses/group_c/subjects/{subject}/pyqVideos`, so nothing has to be
/// uploaded again and nothing is duplicated.
class PyqVideoRepository {
  PyqVideoRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _course = CrashCourseRepository(firestore: firestore);

  final FirebaseFirestore _firestore;
  final CrashCourseRepository _course;

  FirebaseFirestore get firestore => _firestore;

  static const String collection = 'pyq_videos';

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection(collection);

  static int _byOrderThenTitle(PyqVideoItem a, PyqVideoItem b) {
    final order = a.order.compareTo(b.order);
    return order != 0 ? order : a.title.compareTo(b.title);
  }

  /// Legacy course videos; a denied or malformed subject never hides the rest.
  Stream<List<PyqVideoItem>> _legacy() =>
      combineLatestLists([
            for (final subject in groupCCrashCourseSubjects)
              _course
                  .watchAccessibleDocuments(_course.pyqVideos(subject.id))
                  .map((documents) {
                    final items = <PyqVideoItem>[];
                    for (final doc in documents) {
                      final data = doc.data();
                      final title = (data['title'] as String? ?? '').trim();
                      final url = (data['videoUrl'] as String? ?? '').trim();
                      if (title.isEmpty || url.isEmpty) continue;
                      final storedSubject = (data['subject'] as String? ?? '')
                          .trim();
                      items.add(
                        PyqVideoItem(
                          id: doc.id,
                          title: title,
                          subject: storedSubject.isNotEmpty
                              ? storedSubject
                              : subject.title,
                          subjectId: subject.id,
                          year: (data['year'] as num?)?.toInt(),
                          description: data['summary'] as String? ?? '',
                          videoUrl: url,
                          isFreePreview: data['isFreePreview'] == true,
                          isFreeDemo: data['isFreeDemo'] == true,
                          legacySubjectId: subject.id,
                        ),
                      );
                    }
                    return items;
                  }),
          ])
          .map((groups) => [for (final group in groups) ...group])
          .handleError((Object _) {});

  List<PyqVideoItem> _merge(
    List<PyqVideoItem> shared,
    List<PyqVideoItem> legacy,
  ) => [...shared, ...legacy]..sort(_byOrderThenTitle);

  /// Admin view: every video, published or not.
  Stream<List<PyqVideoItem>> watchAll() => combineLatest2(
    _ref.snapshots().map(
      (snapshot) => [
        for (final doc in snapshot.docs)
          PyqVideoItem.fromMap(doc.data(), doc.id),
      ],
    ),
    _legacy(),
    _merge,
  );

  /// Student view: published shared videos plus every legacy course video.
  Stream<List<PyqVideoItem>> watchPublished() => combineLatest2(
    _course
        .watchAccessibleDocuments(_ref, requireWorkflow: true)
        .map(
          (documents) => [
            for (final doc in documents)
              PyqVideoItem.fromMap(doc.data(), doc.id),
          ].where((item) => item.isStudentVisible).toList(),
        ),
    _legacy(),
    _merge,
  );

  Future<String> add(PyqVideoItem item) async {
    final document = await _ref.add(_studentMap(item));
    return document.id;
  }

  Future<void> update(PyqVideoItem item) async {
    if (item.isLegacy) {
      await _course.pyqVideos(item.legacySubjectId).doc(item.id).set({
        'subject': item.subject,
        'title': item.title,
        if (item.year != null) 'year': item.year,
        'videoUrl': item.videoUrl,
        'videoId': youtubeVideoId(item.videoUrl) ?? '',
        'summary': item.description,
        'isFreePreview': item.isFreePreview,
        'updatedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
      return;
    }
    await _ref.doc(item.id).set(_studentMap(item), SetOptions(merge: true));
  }

  Future<void> setFreePreview(PyqVideoItem item, bool value) => item.isLegacy
      ? _course.setVideoFreePreview(
          subjectId: item.legacySubjectId,
          id: item.id,
          value: value,
        )
      : _ref.doc(item.id).set({
          'isFreePreview': value,
        }, SetOptions(merge: true));

  /// Deletes a shared-collection video by id.
  Future<void> delete(String id) async {
    await _ref.doc(id).delete();
  }

  /// Deletes [item] from wherever it is stored (shared or legacy course).
  Future<void> deleteItem(PyqVideoItem item) => item.isLegacy
      ? _course.deleteVideo(item.legacySubjectId, item.id)
      : delete(item.id);

  Map<String, dynamic> _studentMap(PyqVideoItem item) {
    final isGroupC = groupCCrashCourseSubjects.any(
      (subject) =>
          subject.id == item.subjectId ||
          subject.pyqSubjectIds.contains(item.subjectId),
    );
    return {
      ...item.toMap(),
      if (isGroupC) ...{
        'targetGroup': 'groupC',
        'groupId': 'groupC',
        'examId': 'mpsc_group_c_prelims',
      },
    };
  }
}

final PyqVideoRepository pyqVideoRepository = PyqVideoRepository();

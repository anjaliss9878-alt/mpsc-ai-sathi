import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/test_item.dart';
import 'package:mpsc_combine_ai/utils/pyq_subjects.dart';
import 'package:mpsc_combine_ai/utils/stream_combine.dart';
import 'package:mpsc_combine_ai/utils/student_media.dart' show youtubeVideoId;

const groupCCrashCourseId = 'group_c';

class _GroupCStudentAccess {
  const _GroupCStudentAccess({
    required this.uid,
    required this.ready,
    required this.entitled,
    required this.admin,
    required this.legacyAdmin,
  });

  final String? uid;
  final bool ready;
  final bool entitled;
  final bool admin;
  final bool legacyAdmin;
}

class GroupCCoursePricing {
  const GroupCCoursePricing({
    required this.sellingPrice,
    required this.mrp,
    required this.offerLabel,
  });

  final num sellingPrice;
  final num mrp;
  final String offerLabel;

  static GroupCCoursePricing? fromMap(Map<String, dynamic>? data) {
    if (data == null ||
        (!data.containsKey('sellingPrice') && !data.containsKey('mrp'))) {
      return null;
    }
    final price = data['sellingPrice'];
    final mrp = data['mrp'];
    final label = data['offerLabel'];
    if (price is! num ||
        mrp is! num ||
        !price.isFinite ||
        !mrp.isFinite ||
        price < 0 ||
        mrp < price ||
        (label != null && label is! String)) {
      throw const FormatException('Invalid Group C course pricing.');
    }
    return GroupCCoursePricing(
      sellingPrice: price,
      mrp: mrp,
      offerLabel: (label as String? ?? '').trim(),
    );
  }
}

class GroupCCrashCourseSubject {
  const GroupCCrashCourseSubject({
    required this.id,
    required this.title,
    required this.order,
    required this.pyqSubjectIds,
  });

  final String id;
  final String title;
  final int order;
  final List<String> pyqSubjectIds;
}

const groupCCrashCourseSubjects = <GroupCCrashCourseSubject>[
  GroupCCrashCourseSubject(
    id: 'polity',
    title: 'Polity',
    order: 0,
    pyqSubjectIds: ['group_c_starter_polity'],
  ),
  GroupCCrashCourseSubject(
    id: 'economy',
    title: 'Economy',
    order: 1,
    pyqSubjectIds: ['group_c_starter_economy'],
  ),
  GroupCCrashCourseSubject(
    id: 'history',
    title: 'History',
    order: 2,
    pyqSubjectIds: ['group_c_starter_history'],
  ),
  GroupCCrashCourseSubject(
    id: 'geography',
    title: 'Geography',
    order: 3,
    pyqSubjectIds: ['group_c_prelims_bhugol'],
  ),
  GroupCCrashCourseSubject(
    id: 'science',
    title: 'Science',
    order: 4,
    pyqSubjectIds: ['group_c_starter_science'],
  ),
  GroupCCrashCourseSubject(
    id: 'aptitude',
    title: 'Maths / Reasoning',
    order: 5,
    pyqSubjectIds: ['group_c_prelims_ankganit', 'group_c_prelims_buddhibatta'],
  ),
  GroupCCrashCourseSubject(
    id: 'current_affairs',
    title: 'Current Affairs',
    order: 6,
    pyqSubjectIds: ['group_c_prelims_chalu_ghadamodi'],
  ),
];

GroupCCrashCourseSubject groupCCrashCourseSubjectForCurriculumId(
  String subjectId,
) => groupCCrashCourseSubjects.firstWhere(
  (subject) => subject.pyqSubjectIds.contains(subjectId),
);

class CrashCourseItem {
  const CrashCourseItem({
    required this.id,
    required this.title,
    this.isFreeDemo = false,
    this.isStudentVisible = true,
    this.order = 0,
    this.section,
    this.nameMr = '',
    this.nameEn = '',
    this.subtitle = '',
    this.iconName = 'menu_book',
    this.imageUrl = '',
    this.slug = '',
  });

  final String id;
  final String title;
  final bool isFreeDemo;
  final bool isStudentVisible;
  final int order;
  final String? section;
  final String nameMr;
  final String nameEn;
  final String subtitle;
  final String iconName;
  final String imageUrl;
  final String slug;

  factory CrashCourseItem.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    String firstText(Iterable<Object?> values) => values
        .whereType<String>()
        .map((value) => value.trim())
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    final title = firstText([
      data['title'],
      data['nameMr'],
      data['titleMr'],
      data['nameEn'],
      data['titleEn'],
      data['name'],
    ]);
    if (title.isEmpty) {
      throw FormatException(
        'Course item ${document.reference.path} has no title',
      );
    }
    return CrashCourseItem(
      id: document.id,
      title: title,
      isFreeDemo: data['isFreeDemo'] == true,
      isStudentVisible:
          data['published'] != false && data['isPublished'] != false,
      order: (data['order'] as num?)?.toInt() ?? 0,
      section: data['section'] as String?,
      nameMr: firstText([data['nameMr'], data['titleMr']]),
      nameEn: firstText([data['nameEn'], data['titleEn']]),
      subtitle: data['subtitle'] as String? ?? '',
      iconName: data['iconName'] as String? ?? 'menu_book',
      imageUrl: data['imageUrl'] as String? ?? '',
      slug: data['slug'] as String? ?? '',
    );
  }
}

class GroupCCrashCourseVideo {
  const GroupCCrashCourseVideo({
    required this.id,
    required this.subjectId,
    required this.title,
    required this.year,
    required this.videoUrl,
    required this.videoId,
    required this.summary,
    required this.isFreePreview,
  });

  final String id;
  final String subjectId;
  final String title;
  final int year;
  final String videoUrl;
  final String videoId;
  final String summary;
  final bool isFreePreview;

  factory GroupCCrashCourseVideo.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final title = data['title'];
    final year = data['year'];
    final videoUrl = data['videoUrl'];
    final videoId = data['videoId'];
    if (title is! String ||
        title.trim().isEmpty ||
        year is! num ||
        videoUrl is! String ||
        videoUrl.trim().isEmpty ||
        videoId is! String ||
        videoId.trim().isEmpty) {
      throw FormatException(
        'Group C PYQ video ${document.reference.path} is missing required '
        'title, year, or YouTube link data.',
      );
    }
    return GroupCCrashCourseVideo(
      id: document.id,
      subjectId: data['subjectId'] as String? ?? '',
      title: title.trim(),
      year: year.toInt(),
      videoUrl: videoUrl.trim(),
      videoId: videoId.trim(),
      summary: data['summary'] as String? ?? '',
      isFreePreview: data['isFreePreview'] == true,
    );
  }
}

class GroupCCrashCourseNote {
  const GroupCCrashCourseNote({
    required this.id,
    required this.subjectId,
    required this.title,
    required this.markdown,
    this.titleEn = '',
    this.markdownEn = '',
    required this.pdfUrl,
    required this.pdfFileName,
    required this.isFreePreview,
    this.isFreeDemo = false,
    this.chapterId = '',
    this.chapterTitle = '',
    this.practiceQuestions = const [],
    this.order = 0,
    this.section,
    this.isStudentVisible = true,
  });

  final String id;
  final String subjectId;
  final String title;
  final String markdown;
  final String titleEn;
  final String markdownEn;
  final String pdfUrl;
  final String pdfFileName;
  final bool isFreePreview;
  final bool isFreeDemo;
  final String chapterId;
  final String chapterTitle;

  /// Chapter number (1-based) for chapter-wise notes; 0 when unordered.
  final int order;

  /// "Chapter Quick Practice" MCQs extracted from Section 6 of a notes file.
  final List<TestQuestion> practiceQuestions;
  final String? section;
  final bool isStudentVisible;

  factory GroupCCrashCourseNote.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final title = data['title'];
    final markdown = data['markdown'] as String? ?? '';
    final pdfUrl = data['pdfUrl'] as String? ?? '';
    if (title is! String ||
        title.trim().isEmpty ||
        (markdown.trim().isEmpty && pdfUrl.trim().isEmpty)) {
      throw FormatException(
        'Group C revision note ${document.reference.path} is missing a title '
        'or content.',
      );
    }
    return GroupCCrashCourseNote(
      id: document.id,
      subjectId: data['subjectId'] as String? ?? '',
      title: title.trim(),
      markdown: markdown,
      titleEn: data['titleEn'] as String? ?? '',
      markdownEn:
          data['contentMarkdownEn'] as String? ??
          data['markdownEn'] as String? ??
          '',
      pdfUrl: pdfUrl,
      pdfFileName: data['pdfFileName'] as String? ?? '',
      isFreePreview: data['isFreePreview'] == true,
      isFreeDemo: data['isFreeDemo'] == true,
      chapterId: data['chapterId'] as String? ?? '',
      chapterTitle: data['chapterTitle'] as String? ?? '',
      order: (data['order'] as num?)?.toInt() ?? 0,
      section: data['section'] as String?,
      isStudentVisible:
          data['published'] != false && data['isPublished'] != false,
      practiceQuestions: [
        for (final q in (data['practiceQuestions'] as List? ?? const []))
          if (q is Map) TestQuestion.fromMap(Map<String, dynamic>.from(q)),
      ],
    );
  }
}

class GroupCMcqTest {
  const GroupCMcqTest({required this.test, required this.isFreePreview});

  final TestItem test;
  final bool isFreePreview;
}

class CrashCourseRepository {
  CrashCourseRepository({
    FirebaseFirestore? firestore,
    this.auth,
    bool? useStudentAccessQueries,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _useStudentAccessQueries = useStudentAccessQueries ?? true;

  final FirebaseFirestore _firestore;
  final FirebaseAuth? auth;
  final bool _useStudentAccessQueries;
  late final Stream<_GroupCStudentAccess> _studentAccess =
      _watchStudentAccess();
  _GroupCStudentAccess? _latestStudentAccess;

  FirebaseFirestore get firestore => _firestore;

  FirebaseAuth? get _resolvedAuth =>
      auth ??
      (_useStudentAccessQueries && Firebase.apps.isNotEmpty
          ? FirebaseAuth.instance
          : null);

  DocumentReference<Map<String, dynamic>> get course =>
      _firestore.collection('crashCourses').doc(groupCCrashCourseId);

  Stream<GroupCCoursePricing?> watchPricing() =>
      course.snapshots().map((doc) => GroupCCoursePricing.fromMap(doc.data()));

  Future<void> savePricing(GroupCCoursePricing pricing) async {
    final data = {
      'sellingPrice': pricing.sellingPrice,
      'mrp': pricing.mrp,
      'offerLabel': pricing.offerLabel.trim(),
    };
    GroupCCoursePricing.fromMap(data);
    await course.set(data, SetOptions(merge: true));
  }

  CollectionReference<Map<String, dynamic>> pyqVideos(String subjectId) =>
      course.collection('subjects').doc(subjectId).collection('pyqVideos');

  CollectionReference<Map<String, dynamic>> revisionNotes(String subjectId) =>
      course.collection('subjects').doc(subjectId).collection('revisionNotes');

  CollectionReference<Map<String, dynamic>> mcqTests(String subjectId) =>
      course.collection('subjects').doc(subjectId).collection('mcqTests');

  Stream<List<GroupCMcqTest>> watchMcqTests(String subjectId) =>
      watchAccessibleDocuments(mcqTests(subjectId)).map((documents) {
        final items = [
          for (final doc in documents)
            GroupCMcqTest(
              test: TestItem.fromMap(doc.data(), doc.id),
              isFreePreview: doc.data()['isFreePreview'] == true,
            ),
        ]..sort((a, b) => a.test.order.compareTo(b.test.order));
        return items;
      });

  Stream<List<GroupCMcqTest>> watchPublishedMcqTests(String subjectId) =>
      watchAccessibleDocuments(mcqTests(subjectId)).map((documents) {
        final items = <GroupCMcqTest>[];
        for (final doc in documents) {
          final data = doc.data();
          final parsed = TestItem.fromMap(data, doc.id);
          // The parent subject folder is authoritative when the test document
          // does not carry its own subjectId.
          final test = parsed.subjectId.trim().isEmpty
              ? parsed.copyWith(subjectId: subjectId)
              : parsed;
          if (!test.isStudentVisible || data['isPublished'] == false) continue;
          items.add(
            GroupCMcqTest(
              test: test,
              isFreePreview: data['isFreePreview'] == true,
            ),
          );
        }
        return items..sort((a, b) => a.test.order.compareTo(b.test.order));
      });

  /// Idempotent: the same [id] always overwrites the same document.
  Future<void> saveMcqTest({
    required String id,
    required String subjectId,
    required String subjectTitle,
    required int subjectOrder,
    required TestItem test,
    required bool isFreePreview,
  }) async {
    await _ensureSubject(subjectId, subjectTitle, subjectOrder);
    final testData = test.toMap();
    if (!test.isFreeDemo) testData.remove('isFreeDemo');
    await mcqTests(subjectId).doc(id).set({
      ...testData,
      'isFreePreview': isFreePreview,
      'isPublished': test.isStudentVisible,
    }, SetOptions(merge: true));
  }

  Future<void> deleteMcqTest(String subjectId, String id) =>
      mcqTests(subjectId).doc(id).delete();

  Future<void> updateMcqTest(String subjectId, TestItem test) =>
      mcqTests(subjectId).doc(test.id).update({
        ...(test.toMap()..remove('isFreePreview')),
        'isPublished': test.isStudentVisible,
      });

  Future<void> setMcqTestFreePreview(String subjectId, String id, bool value) =>
      mcqTests(subjectId).doc(id).update({'isFreePreview': value});

  Stream<List<CrashCourseItem>> subjects() =>
      _watch(course.collection('subjects'));

  /// Videos for one course subject: the legacy per-subject uploads plus any
  /// shared `pyq_videos` that resolve to the same subject, so videos added
  /// from the PYQ video manager also appear inside the course.
  Stream<List<GroupCCrashCourseVideo>> videos(String subjectId) {
    final legacy = watchAccessibleDocuments(pyqVideos(subjectId)).map((docs) {
      return docs.map(GroupCCrashCourseVideo.fromDocument).toList();
    });
    final shared =
        watchAccessibleDocuments(
              _firestore.collection('pyq_videos'),
              requireWorkflow: true,
            )
            .map((documents) {
              final items = <GroupCCrashCourseVideo>[];
              for (final doc in documents) {
                final item = PyqVideoItem.fromMap(doc.data(), doc.id);
                final videoId = youtubeVideoId(item.videoUrl);
                if (!item.isStudentVisible ||
                    item.year == null ||
                    item.title.trim().isEmpty ||
                    videoId == null ||
                    pyqSubjectFor(
                          subjectId: item.subjectId,
                          subject: item.subject,
                        )?.id !=
                        subjectId) {
                  continue;
                }
                items.add(
                  GroupCCrashCourseVideo(
                    id: doc.id,
                    subjectId: subjectId,
                    title: item.title.trim(),
                    year: item.year!,
                    videoUrl: item.videoUrl.trim(),
                    videoId: videoId,
                    summary: item.description,
                    isFreePreview: item.isFreePreview,
                  ),
                );
              }
              return items;
            })
            .handleError((Object _) {});
    return combineLatest2<
      List<GroupCCrashCourseVideo>,
      List<GroupCCrashCourseVideo>,
      List<GroupCCrashCourseVideo>
    >(
      legacy,
      withInitialValue<List<GroupCCrashCourseVideo>>(shared, const []),
      (legacyVideos, sharedVideos) {
        final items = [...legacyVideos, ...sharedVideos]
          ..sort((a, b) {
            final yearOrder = b.year.compareTo(a.year);
            return yearOrder != 0 ? yearOrder : a.title.compareTo(b.title);
          });
        return items;
      },
    );
  }

  Stream<List<GroupCCrashCourseNote>> notes(String subjectId) =>
      watchAccessibleDocuments(revisionNotes(subjectId)).map((documents) {
        final items = documents.map(GroupCCrashCourseNote.fromDocument).toList()
          ..sort((a, b) {
            final byOrder = (a.order == 0 ? 1 << 30 : a.order).compareTo(
              b.order == 0 ? 1 << 30 : b.order,
            );
            return byOrder != 0 ? byOrder : a.title.compareTo(b.title);
          });
        return items;
      });

  Stream<List<GroupCCrashCourseNote>> watchAllPublishedNotes() =>
      combineLatestLists([
        for (final subject in groupCCrashCourseSubjects)
          notes(subject.id).map(
            (items) => items.where((item) => item.isStudentVisible).toList(),
          ),
      ]).map((groups) => [for (final group in groups) ...group]);

  Stream<List<GroupCMcqTest>> watchAllPublishedMcqTests() =>
      combineLatestLists([
        for (final subject in groupCCrashCourseSubjects)
          watchPublishedMcqTests(subject.id),
      ]).map((groups) => [for (final group in groups) ...group]);

  Future<String> saveVideo({
    String? id,
    required String subjectId,
    required String subjectTitle,
    required int subjectOrder,
    required String title,
    required int year,
    required String videoUrl,
    required String videoId,
    required String summary,
    required bool isFreePreview,
  }) async {
    await _ensureSubject(subjectId, subjectTitle, subjectOrder);
    final reference = id == null
        ? pyqVideos(subjectId).doc()
        : pyqVideos(subjectId).doc(id);
    await reference.set({
      'subjectId': subjectId,
      'subject': subjectTitle,
      'title': title.trim(),
      'year': year,
      'videoUrl': videoUrl.trim(),
      'videoId': videoId,
      'summary': summary.trim(),
      'isFreePreview': isFreePreview,
      'updatedAt': DateTime.now().toIso8601String(),
      if (id == null) 'createdAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    return reference.id;
  }

  Future<void> setVideoFreePreview({
    required String subjectId,
    required String id,
    required bool value,
  }) => pyqVideos(subjectId).doc(id).update({'isFreePreview': value});

  Future<void> deleteVideo(String subjectId, String id) =>
      pyqVideos(subjectId).doc(id).delete();

  Future<String> saveNote({
    String? id,
    required String subjectId,
    required String subjectTitle,
    required int subjectOrder,
    required String title,
    required String markdown,
    required String pdfUrl,
    required String pdfFileName,
    required bool isFreePreview,
    bool? isFreeDemo,
    String chapterTitle = '',
    int? order,
    List<TestQuestion>? practiceQuestions,
  }) async {
    await _ensureSubject(subjectId, subjectTitle, subjectOrder);
    final reference = id == null
        ? revisionNotes(subjectId).doc()
        : revisionNotes(subjectId).doc(id);
    await reference.set({
      'subjectId': subjectId,
      'subject': subjectTitle,
      'title': title.trim(),
      'markdown': markdown.trim(),
      'pdfUrl': pdfUrl.trim(),
      'pdfFileName': pdfFileName.trim(),
      'isFreePreview': isFreePreview,
      'isFreeDemo': ?isFreeDemo,
      if (chapterTitle.isNotEmpty) 'chapterTitle': chapterTitle.trim(),
      'order': ?order,
      if (practiceQuestions != null)
        'practiceQuestions': practiceQuestions.map((q) => q.toMap()).toList(),
      'updatedAt': DateTime.now().toIso8601String(),
      if (id == null) 'createdAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    return reference.id;
  }

  Future<void> setNoteFreePreview({
    required String subjectId,
    required String id,
    required bool value,
  }) => revisionNotes(subjectId).doc(id).update({'isFreePreview': value});

  Future<void> deleteNote(String subjectId, String id) =>
      revisionNotes(subjectId).doc(id).delete();

  Stream<List<CrashCourseItem>> chapters(String subjectId) {
    final uploaded = _watch(
      course.collection('subjects').doc(subjectId).collection('chapters'),
    );
    final uploadedNotes = notes(
      subjectId,
    ).map((items) => items.where((item) => item.isStudentVisible).toList());
    return combineLatest2(uploaded, uploadedNotes, (chapters, notes) {
      final result = [...chapters.where((chapter) => chapter.isStudentVisible)];
      for (final note in notes) {
        final title = note.chapterTitle.trim().isNotEmpty
            ? note.chapterTitle.trim()
            : note.title.trim();
        final id = note.chapterId.trim().isNotEmpty ? note.chapterId : note.id;
        if (result.any(
          (chapter) =>
              chapter.id == id ||
              chapter.title.trim().toLowerCase() == title.toLowerCase(),
        )) {
          continue;
        }
        result.add(
          CrashCourseItem(
            id: id,
            title: title,
            nameEn: note.titleEn,
            order: note.order,
            section: note.section,
            isFreeDemo: note.isFreeDemo,
          ),
        );
      }
      result.sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.title.compareTo(b.title);
      });
      return result;
    });
  }

  Future<void> _ensureSubject(String subjectId, String title, int order) async {
    final reference = course.collection('subjects').doc(subjectId);
    if ((await reference.get()).exists) return;
    await reference.set({'title': title, 'order': order});
  }

  Future<void> ensureSubject({
    required String subjectId,
    required String title,
    required int order,
  }) => _ensureSubject(subjectId, title, order);

  Stream<List<CrashCourseItem>> topics(String subjectId, String chapterId) =>
      _watch(
        course
            .collection('subjects')
            .doc(subjectId)
            .collection('chapters')
            .doc(chapterId)
            .collection('topics'),
      );

  Stream<List<CrashCourseItem>> _watch(
    CollectionReference<Map<String, dynamic>> collection,
  ) => watchAccessibleDocuments(collection).map((documents) {
    final items = documents.map(CrashCourseItem.fromDocument).toList()
      ..sort((a, b) {
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.title.compareTo(b.title);
      });
    return items;
  });

  Stream<_GroupCStudentAccess> _watchStudentAccess() {
    final auth = _resolvedAuth;
    if (auth == null) return const Stream<_GroupCStudentAccess>.empty();
    final source = Stream<_GroupCStudentAccess>.multi((controller) {
      StreamSubscription<User?>? authSubscription;
      final subscriptions = <StreamSubscription<dynamic>>[];
      String? currentUid;
      var authGeneration = 0;
      var enrollmentReady = false;
      var entitlementReady = false;
      var adminReady = false;
      var legacyAdminReady = false;
      var enrollmentExists = false;
      var entitlementExists = false;
      var adminExists = false;
      var legacyAdminExists = false;
      Map<String, dynamic>? enrollmentData;
      Map<String, dynamic>? entitlementData;

      void emit(String uid) {
        if (uid != currentUid) return;
        final ready =
            enrollmentReady &&
            entitlementReady &&
            adminReady &&
            legacyAdminReady;
        final startedAt = enrollmentData?['startedAt'];
        final enrollmentStatus = enrollmentData?['status'];
        final entitlementStatus = entitlementData?['status'];
        final entitled =
            enrollmentExists &&
            entitlementExists &&
            startedAt is String &&
            DateTime.tryParse(startedAt) != null &&
            (enrollmentData != null &&
                (!enrollmentData!.containsKey('status') ||
                    enrollmentStatus == 'PAID')) &&
            entitlementData?['uid'] == uid &&
            entitlementData?['batchId'] == 'mission-24-jan-99' &&
            entitlementData?['unlocked'] == true &&
            (entitlementData != null &&
                (!entitlementData!.containsKey('status') ||
                    entitlementStatus == 'PAID'));
        final state = _GroupCStudentAccess(
          uid: uid,
          ready: ready,
          entitled: entitled,
          admin: adminExists,
          legacyAdmin: legacyAdminExists,
        );
        _latestStudentAccess = state;
        controller.add(state);
      }

      authSubscription = auth.userChanges().listen((user) async {
        final generation = ++authGeneration;
        currentUid = user?.uid;
        final pending = subscriptions.toList();
        subscriptions.clear();
        final initial = _GroupCStudentAccess(
          uid: currentUid,
          ready: false,
          entitled: false,
          admin: false,
          legacyAdmin: false,
        );
        _latestStudentAccess = initial;
        controller.addSync(initial);
        await Future.wait(pending.map((subscription) => subscription.cancel()));
        if (generation != authGeneration) return;
        enrollmentReady = false;
        entitlementReady = false;
        adminReady = false;
        legacyAdminReady = false;
        enrollmentExists = false;
        entitlementExists = false;
        adminExists = false;
        legacyAdminExists = false;
        enrollmentData = null;
        entitlementData = null;
        if (user == null) {
          const state = _GroupCStudentAccess(
            uid: null,
            ready: true,
            entitled: false,
            admin: false,
            legacyAdmin: false,
          );
          _latestStudentAccess = state;
          controller.add(state);
          return;
        }
        final uid = user.uid;
        subscriptions
          ..add(
            _firestore
                .collection('students')
                .doc(uid)
                .collection('revisionCourses')
                .doc('mpsc_group_c_revision_40_day')
                .snapshots()
                .listen((snapshot) {
                  if (generation != authGeneration) return;
                  enrollmentReady = true;
                  enrollmentExists = snapshot.exists;
                  enrollmentData = snapshot.data();
                  emit(uid);
                }),
          )
          ..add(
            _firestore
                .collection('entitlements')
                .doc('${uid}_mission-24-jan-99')
                .snapshots()
                .listen((snapshot) {
                  if (generation != authGeneration) return;
                  entitlementReady = true;
                  entitlementExists = snapshot.exists;
                  entitlementData = snapshot.data();
                  emit(uid);
                }),
          )
          ..add(
            _firestore.collection('admin').doc(uid).snapshots().listen((
              snapshot,
            ) {
              if (generation != authGeneration) return;
              adminReady = true;
              adminExists = snapshot.exists;
              emit(uid);
            }),
          )
          ..add(
            _firestore.collection('admins').doc(uid).snapshots().listen((
              snapshot,
            ) {
              if (generation != authGeneration) return;
              legacyAdminReady = true;
              legacyAdminExists = snapshot.exists;
              emit(uid);
            }),
          );
      });
      controller.onCancel = () async {
        authGeneration++;
        await authSubscription?.cancel();
        final pending = subscriptions.toList();
        subscriptions.clear();
        await Future.wait(pending.map((subscription) => subscription.cancel()));
      };
    });
    StreamSubscription<_GroupCStudentAccess>? upstream;
    late final StreamController<_GroupCStudentAccess> shared;
    shared = StreamController<_GroupCStudentAccess>.broadcast(
      sync: true,
      onListen: () {
        upstream = source.listen(
          shared.add,
          onError: shared.addError,
        );
      },
      onCancel: () {
        _latestStudentAccess = null;
        final subscription = upstream;
        upstream = null;
        subscription?.cancel();
      },
    );
    return shared.stream;
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  watchAccessibleDocuments(
    CollectionReference<Map<String, dynamic>> collection, {
    bool requireWorkflow = false,
  }) {
    if (_resolvedAuth == null) {
      return collection.snapshots().map((snap) => snap.docs);
    }
    return Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>.multi((
      controller,
    ) {
      StreamSubscription<_GroupCStudentAccess>? accessSubscription;
      final contentSubscriptions = <StreamSubscription<dynamic>>[];
      String? currentUid;
      var entitled = false;
      var admin = false;
      var legacyAdmin = false;
      var accessReady = false;
      var cancelled = false;
      var hasEmitted = false;
      var refreshGeneration = 0;
      Future<void> refreshQueue = Future<void>.value();

      Future<void> cancelContent() async {
        final pending = contentSubscriptions.toList();
        contentSubscriptions.clear();
        await Future.wait(pending.map((subscription) => subscription.cancel()));
      }

      List<Query<Map<String, dynamic>>> accessibleQueries() {
        Query<Map<String, dynamic>> workflow(
          Query<Map<String, dynamic>> query,
        ) => requireWorkflow
            ? query
                  .where('published', isEqualTo: true)
                  .where('status', isEqualTo: 'published')
            : query;
        final isCourseContent =
            collection.path.startsWith('crashCourses/group_c/') ||
            collection.path.startsWith('group_c_crash_courses/');
        final isCatalog =
            collection.path == 'subjects' || collection.path == 'chapters';
        if (isCourseContent) {
          return entitled || admin || legacyAdmin
              ? [collection]
              : [
                  collection.where('isFreePreview', isEqualTo: true),
                  collection.where('isFreeDemo', isEqualTo: true),
                ];
        }
        final classificationField = isCatalog ? 'examId' : 'targetGroup';
        final groupBValues = isCatalog
            ? const ['mpsc_combine', 'mpsc_group_b_combined']
            : const ['groupB'];
        final groupCValues = isCatalog
            ? const ['mpsc_group_c_prelims']
            : const ['groupC', 'both'];
        final queries = <Query<Map<String, dynamic>>>[
          for (final value in groupBValues)
            workflow(collection.where(classificationField, isEqualTo: value)),
        ];
        if (entitled || admin || legacyAdmin) {
          queries.addAll([
            for (final value in groupCValues)
              workflow(collection.where(classificationField, isEqualTo: value)),
          ]);
        } else {
          for (final value in groupCValues) {
            queries
              ..add(
                workflow(
                  collection
                      .where(classificationField, isEqualTo: value)
                      .where('isFreePreview', isEqualTo: true),
                ),
              )
              ..add(
                workflow(
                  collection
                      .where(classificationField, isEqualTo: value)
                      .where('isFreeDemo', isEqualTo: true),
                ),
              );
          }
        }
        return queries;
      }

      Future<void> setContentQueries(int generation, String? uid) async {
        if (cancelled || generation != refreshGeneration || uid != currentUid) {
          return;
        }
        await cancelContent();
        if (cancelled || generation != refreshGeneration || uid != currentUid) {
          return;
        }
        if (!accessReady || uid == null) return;
        final queries = accessibleQueries();
        final snapshots = List<List<QueryDocumentSnapshot<Map<String, dynamic>>>?>
            .filled(queries.length, null);
        for (var index = 0; index < queries.length; index++) {
          contentSubscriptions.add(
            queries[index].snapshots().listen((snapshot) {
              if (cancelled ||
                  generation != refreshGeneration ||
                  uid != currentUid) {
                return;
              }
              snapshots[index] = snapshot.docs;
              if (snapshots.any((documents) => documents == null)) return;
              final byPath =
                  <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
              for (final documents in snapshots) {
                for (final document in documents!) {
                  byPath[document.reference.path] = document;
                }
              }
              controller.addSync(
                byPath.values.toList()..sort((a, b) => a.id.compareTo(b.id)),
              );
              hasEmitted = true;
            }, onError: controller.addError),
          );
        }
      }

      void scheduleContentQueries() {
        final generation = ++refreshGeneration;
        final uid = currentUid;
        refreshQueue = refreshQueue.then(
          (_) => setContentQueries(generation, uid),
          onError: (_) => setContentQueries(generation, uid),
        );
      }

      void applyAccess(_GroupCStudentAccess access) {
        if (cancelled) return;
        final invalidated =
            currentUid != access.uid ||
            (accessReady && !access.ready) ||
            (entitled && !access.entitled) ||
            (admin && !access.admin) ||
            (legacyAdmin && !access.legacyAdmin);
        refreshGeneration++;
        currentUid = access.uid;
        accessReady = access.ready;
        entitled = access.entitled;
        admin = access.admin;
        legacyAdmin = access.legacyAdmin;
        if ((invalidated && hasEmitted) ||
            (access.ready && access.uid == null && !hasEmitted)) {
          controller.addSync(const []);
          hasEmitted = true;
        }
        scheduleContentQueries();
      }

      accessSubscription = _studentAccess.listen(applyAccess);
      final initialAccess = _latestStudentAccess;
      if (initialAccess != null) {
        Future<void>.microtask(() {
          if (identical(initialAccess, _latestStudentAccess)) {
            applyAccess(initialAccess);
          }
        });
      }
      controller.onCancel = () async {
        cancelled = true;
        refreshGeneration++;
        await accessSubscription?.cancel();
        await cancelContent();
      };
    });
  }
}

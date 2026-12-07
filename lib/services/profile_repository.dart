import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/student_profile.dart';

/// Reads/writes [StudentProfile] documents in Firestore at
/// `students/{uid}`, keyed by the authenticated user's UID.
class ProfileRepository {
  ProfileRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String studentsCollection = 'students';

  Future<StudentProfile?> getProfile(String uid) async {
    final doc =
        await _firestore.collection(studentsCollection).doc(uid).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return StudentProfile.fromMap(data, uid);
  }

  /// Real-time profile stream — used by [AuthGate] so an admin blocking a
  /// student takes effect immediately, even mid-session.
  Stream<StudentProfile?> watchProfile(String uid) {
    return _firestore.collection(studentsCollection).doc(uid).snapshots().map(
          (doc) {
            final data = doc.data();
            if (!doc.exists || data == null) return null;
            return StudentProfile.fromMap(data, uid);
          },
        );
  }

  /// Every student profile, live — used by Admin Panel Student Management.
  /// Search/filter/pagination are applied client-side on top of this single
  /// stream, which keeps the Admin Panel simple while student counts stay
  /// in the thousands (well within what Firestore + Flutter can hold in
  /// memory comfortably).
  Stream<List<StudentProfile>> watchAllStudents() {
    return _firestore.collection(studentsCollection).snapshots().map(
          (snap) => snap.docs
              .map((d) => StudentProfile.fromMap(d.data(), d.id))
              .toList(),
        );
  }

  Future<void> setBlocked(String uid, bool isBlocked) async {
    await _firestore.collection(studentsCollection).doc(uid).set(
      {'isBlocked': isBlocked, 'updatedAt': DateTime.now().toIso8601String()},
      SetOptions(merge: true),
    );
  }

  Future<void> setAssignedSubjects(String uid, List<String> subjectIds) async {
    await _firestore.collection(studentsCollection).doc(uid).set(
      {'assignedSubjectIds': subjectIds, 'updatedAt': DateTime.now().toIso8601String()},
      SetOptions(merge: true),
    );
  }

  Future<void> saveProfile(StudentProfile profile) async {
    await _firestore
        .collection(studentsCollection)
        .doc(profile.uid)
        .set(profile.toMap(), SetOptions(merge: true));
  }

  Future<void> ensurePhoneProfile({
    required String uid,
    required String phoneNumber,
  }) async {
    final ref = _firestore.collection(studentsCollection).doc(uid);
    final userRef = _firestore.collection('users').doc(uid);
    final now = DateTime.now().toIso8601String();
    await _firestore.runTransaction<void>((transaction) async {
      final existing = await transaction.get(ref);
      final existingUser = await transaction.get(userRef);
      final userData = existingUser.data();
      final updates = <String, Object>{
        'phoneNumber': phoneNumber,
        if (userData == null || userData['role'] == null) 'role': 'student',
        'updatedAt': now,
      };
      if (userData == null) {
        transaction.set(userRef, updates);
      } else {
        transaction.update(userRef, updates);
      }
      if (!existing.exists) {
        transaction.set(ref, {
          'name': '',
          'email': '',
          'mobile': phoneNumber,
          'targetExam': '',
          'onboardingCompleted': false,
          'diagnosticCompleted': false,
          'createdAt': now,
          'updatedAt': now,
        });
      }
    });
  }

  Future<void> completePhoneSignup({
    required String uid,
    required String phoneNumber,
    required String name,
  }) async {
    await ensurePhoneProfile(uid: uid, phoneNumber: phoneNumber);
    await _firestore.collection(studentsCollection).doc(uid).set({
      'name': name,
      'mobile': phoneNumber,
      'phoneNumber': phoneNumber,
      'role': 'student',
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  /// Used by the student-facing Profile screen, which only ever lets a
  /// student edit their own name/mobile/target exam. Writes only those
  /// fields so it can never clobber admin-managed fields (`isBlocked`,
  /// `assignedSubjectIds`) that this screen doesn't know about.
  Future<void> updateSelfEditableFields({
    required String uid,
    required String name,
    required String mobile,
    required String targetExam,
    double? dailyStudyHours,
    String? studyMode,
    String? preparationStage,
    String? preferredLanguage,
  }) async {
    final data = <String, dynamic>{
      'name': name,
      'mobile': mobile,
      'targetExam': targetExam,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    if (dailyStudyHours != null) {
      data['dailyStudyHours'] = dailyStudyHours.clamp(1, 12);
    }
    if (studyMode != null) data['studyMode'] = studyMode;
    if (preparationStage != null) data['preparationStage'] = preparationStage;
    if (preferredLanguage != null) {
      data['preferredLanguage'] = preferredLanguage;
    }
    await _firestore
        .collection(studentsCollection)
        .doc(uid)
        .set(data, SetOptions(merge: true));
  }

  Future<void> saveOnboarding({
    required String uid,
    required String name,
    required String email,
    required String targetExam,
    required double dailyStudyHours,
    required String studyMode,
    required String preparationStage,
    required String preferredLanguage,
  }) async {
    final now = DateTime.now().toIso8601String();
    final existing = await getProfile(uid);
    await _firestore.collection(studentsCollection).doc(uid).set({
      'name': name,
      'email': email,
      'targetExam': targetExam,
      'dailyStudyHours': dailyStudyHours.clamp(1, 12),
      'studyMode': studyMode,
      'preparationStage': preparationStage,
      'preferredLanguage': preferredLanguage,
      'onboardingCompleted': true,
      'diagnosticCompleted': false,
      'createdAt':
          (existing != null && existing.createdAt.isNotEmpty)
              ? existing.createdAt
              : now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  }

  Future<void> markDiagnosticCompleted(String uid) async {
    await _firestore.collection(studentsCollection).doc(uid).set({
      'diagnosticCompleted': true,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  /// Daily planner prefs only — never touches admin fields like isBlocked.
  Future<void> updatePlannerPrefs({
    required String uid,
    required String targetExam,
    required String examDate,
    required double dailyStudyHours,
    int? preparationDurationDays,
  }) async {
    await _firestore.collection(studentsCollection).doc(uid).set({
      'targetExam': targetExam,
      'examDate': examDate,
      'dailyStudyHours': dailyStudyHours.clamp(1, 12),
      'preparationDurationDays': ?preparationDurationDays,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }
}

/// Shared instance used by the Signup/Profile screens.
final ProfileRepository profileRepository = ProfileRepository();

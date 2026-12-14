import 'package:cloud_firestore/cloud_firestore.dart';

/// Identifies admin users for app routing.
///
/// Accepts either `admin/{uid}` (singular — current production) or
/// `admins/{uid}` (plural — older docs/rules), or an admin role in
/// `users/{uid}`.
///
/// Firestore and Storage permissions still require an allow-list document;
/// a role on `users/{uid}` alone does not grant privileged backend access.
class AdminRepository {
  AdminRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String collection = 'admin';
  static const String legacyCollection = 'admins';

  Future<bool> isAdmin(String uid) async {
    const server = GetOptions(source: Source.server);
    final primary = await _firestore
        .collection(collection)
        .doc(uid)
        .get(server);
    if (primary.exists) return true;
    final legacy = await _firestore
        .collection(legacyCollection)
        .doc(uid)
        .get(server);
    if (legacy.exists) return true;
    final user = await _firestore.collection('users').doc(uid).get(server);
    return user.data()?['role'] == 'admin';
  }

  /// Reads the optional `role` field off the admin's allow-list document
  /// (checks singular `admin` first, then plural `admins`). Defaults to
  /// `admin` (full access) when the field is missing.
  Future<String> getRole(String uid) async {
    final primary = await _firestore.collection(collection).doc(uid).get();
    if (primary.exists) {
      return primary.data()?['role'] as String? ?? 'admin';
    }
    final legacy = await _firestore.collection(legacyCollection).doc(uid).get();
    return legacy.data()?['role'] as String? ?? 'admin';
  }

  /// A small number of especially sensitive modules (Student block/unblock,
  /// Notifications) are restricted to `admin`/`superadmin` — an `editor`
  /// role can manage day-to-day content but not student accounts or mass
  /// notifications.
  bool roleCanManageStudents(String role) => role != 'editor';
  bool roleCanSendNotifications(String role) => role != 'editor';
}

/// Shared instance used by the Admin Panel's login gate.
final AdminRepository adminRepository = AdminRepository();

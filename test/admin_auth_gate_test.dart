import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/admin_dashboard_screen.dart';
import 'package:mpsc_combine_ai/admin/auth/admin_auth_gate.dart';
import 'package:mpsc_combine_ai/main.dart';
import 'package:mpsc_combine_ai/screens/auth/auth_gate.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/screens/onboarding/student_onboarding_screen.dart';
import 'package:mpsc_combine_ai/services/admin_dashboard_stats_repository.dart';
import 'package:mpsc_combine_ai/services/admin_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/theme/app_theme.dart';

class _User extends Fake implements User {
  _User(this.uid, {this.phoneNumber});

  @override
  final String uid;

  @override
  final String? phoneNumber;
}

void main() {
  test(
    'admin routing recognizes allow-listed UIDs and users role',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repository = AdminRepository(firestore: firestore);
      await firestore.doc('admin/admin-uid').set({
        'email': 'admin@example.test',
      });
      await firestore.doc('admins/legacy-uid').set({});
      await firestore.doc('users/role-uid').set({'role': 'admin'});
      await firestore.doc('students/student-uid').set({
        'email': 'admin@example.test',
        'role': 'admin',
      });

      expect(await repository.isAdmin('admin-uid'), isTrue);
      expect(await repository.isAdmin('legacy-uid'), isTrue);
      expect(await repository.isAdmin('role-uid'), isTrue);
      expect(await repository.isAdmin('student-uid'), isFalse);
      await firestore.doc('admin/admin-uid').delete();
      expect(await repository.isAdmin('admin-uid'), isFalse);
    },
  );

  for (final route in ['/admin', '/admin/content']) {
    testWidgets('$route signs in directly to the dashboard', (tester) async {
      final changes = StreamController<User?>.broadcast();
      addTearDown(changes.close);
      final firestore = FakeFirebaseFirestore();
      if (route == '/admin') {
        await firestore.doc('users/admin').set({'role': 'admin'});
      } else {
        await firestore.doc('admins/admin').set({});
      }
      final repository = AdminRepository(firestore: firestore);
      final theme = AppThemeController();
      addTearDown(theme.dispose);
      final dashboard = AdminDashboardScreen(
        signedInEmail: 'admin@example.test',
        loadStats: () async => DashboardStats.empty,
        watchActivity: () => Stream.value([]),
      );
      final gate = AdminAuthGate(
        authStateChanges: changes.stream,
        isAdmin: repository.isAdmin,
        signOut: () async {},
        child: AdminNavigator(dashboard: dashboard),
      );
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: route,
          onGenerateRoute: appRoute,
          onGenerateInitialRoutes: (route) =>
              appInitialRoutes(route, adminPage: gate),
          builder: (context, child) =>
              AppThemeScope(controller: theme, child: child!),
        ),
      );
      changes.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      changes.add(_User('admin'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminDashboardScreen), findsOneWidget);
      expect(find.text('Admin Dashboard'), findsOneWidget);
      expect(find.byType(StudentOnboardingScreen), findsNothing);
      expect(find.byType(LoginScreen), findsNothing);
    });
  }

  testWidgets('dashboard reports backend permission errors', (tester) async {
    final theme = AppThemeController();
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppThemeScope(controller: theme, child: child!),
        home: AdminDashboardScreen(
          signedInEmail: 'admin@example.test',
          loadStats: () async => throw StateError('permission denied'),
          watchActivity: () => Stream.error(StateError('permission denied')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load dashboard statistics'), findsOneWidget);
    expect(find.textContaining('Could not load admin activity'), findsOneWidget);
  });

  testWidgets('role admin skips student profile setup from the home route', (
    tester,
  ) async {
    final changes = StreamController<User?>.broadcast();
    addTearDown(changes.close);
    final firestore = FakeFirebaseFirestore();
    await firestore.doc('users/admin').set({'role': 'admin'});
    await firestore.doc('students/student').set({'name': 'Student'});
    final repository = AdminRepository(firestore: firestore);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student home'),
          authStateChanges: changes.stream,
          isAdmin: repository.isAdmin,
          profiles: ProfileRepository(firestore: firestore),
          adminChild: const Text('Admin destination'),
        ),
      ),
    );
    changes.add(_User('admin', phoneNumber: '+919876543210'));
    await tester.pumpAndSettle();
    expect(find.text('Admin destination'), findsOneWidget);
    expect(find.byType(StudentOnboardingScreen), findsNothing);
    expect(find.text('Student home'), findsNothing);
    expect((await firestore.doc('students/admin').get()).exists, isFalse);
    expect((await firestore.doc('users/admin').get()).data()?['role'], 'admin');

    changes.add(_User('student'));
    await tester.pumpAndSettle();
    expect(find.text('Student home'), findsOneWidget);
    expect(find.text('Admin destination'), findsNothing);
  });

  testWidgets('home role lookup errors are shown and retryable', (tester) async {
    final changes = StreamController<User?>.broadcast();
    addTearDown(changes.close);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          loggedInChild: const Text('Student home'),
          adminChild: const Text('Admin destination'),
          authStateChanges: changes.stream,
          isAdmin: (_) async {
            if (attempts++ == 0) throw StateError('offline');
            return true;
          },
        ),
      ),
    );
    changes.add(_User('admin'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not verify account role'), findsOneWidget);
    expect(find.byType(StudentOnboardingScreen), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Admin destination'), findsOneWidget);
  });

  testWidgets('account switch removes open admin routes and denies students', (
    tester,
  ) async {
    final changes = StreamController<User?>();
    addTearDown(changes.close);
    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(body: Text('Admin dashboard')),
        builder: (context, navigator) => AdminAuthGate(
          authStateChanges: changes.stream,
          isAdmin: (uid) async => uid == 'admin',
          signOut: () async {},
          child: navigator!,
        ),
      ),
    );
    changes.add(_User('admin'));
    await tester.pumpAndSettle();
    expect(find.text('Admin dashboard'), findsOneWidget);

    final context = tester.element(find.text('Admin dashboard'));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Private admin route')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Private admin route'), findsOneWidget);

    changes.add(_User('student'));
    await tester.pumpAndSettle();
    expect(find.text('Private admin route'), findsNothing);
    expect(find.text('Admin dashboard'), findsNothing);
    expect(
      find.text('This account is not authorized for the Admin Panel.'),
      findsOneWidget,
    );

    changes.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    changes.add(_User('admin'));
    await tester.pumpAndSettle();
    expect(find.text('Admin dashboard'), findsOneWidget);
    expect(find.text('Private admin route'), findsNothing);
  });

  testWidgets('a late admin result cannot authorize a different user', (
    tester,
  ) async {
    final changes = StreamController<User?>();
    addTearDown(changes.close);
    final pendingAdmin = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(body: Text('Admin dashboard')),
        builder: (context, navigator) => AdminAuthGate(
          authStateChanges: changes.stream,
          isAdmin: (uid) =>
              uid == 'admin' ? pendingAdmin.future : Future.value(false),
          signOut: () async {},
          child: navigator!,
        ),
      ),
    );
    changes.add(_User('admin'));
    await tester.pump();
    changes.add(_User('student'));
    await tester.pumpAndSettle();
    pendingAdmin.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Admin dashboard'), findsNothing);
    expect(
      find.text('This account is not authorized for the Admin Panel.'),
      findsOneWidget,
    );
  });

  testWidgets('verification failures do not grant access and can be retried', (
    tester,
  ) async {
    final changes = StreamController<User?>();
    addTearDown(changes.close);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(body: Text('Admin dashboard')),
        builder: (context, navigator) => AdminAuthGate(
          authStateChanges: changes.stream,
          isAdmin: (_) async {
            if (attempts++ == 0) throw StateError('offline');
            return false;
          },
          signOut: () async {},
          child: navigator!,
        ),
      ),
    );
    changes.add(_User('student'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not verify admin access'),
      findsOneWidget,
    );
    expect(find.text('Admin dashboard'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.text('This account is not authorized for the Admin Panel.'),
      findsOneWidget,
    );
  });
}

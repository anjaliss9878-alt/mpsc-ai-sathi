import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/admin/auth/admin_auth_gate.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/services/admin_repository.dart';

class _User extends Fake implements User {
  _User(this.uid);

  @override
  final String uid;
}

void main() {
  test(
    'admin access uses allow-listed UID, not student role or email',
    () async {
      final firestore = FakeFirebaseFirestore();
      final repository = AdminRepository(firestore: firestore);
      await firestore.doc('admin/admin-uid').set({
        'email': 'admin@example.test',
      });
      await firestore.doc('admins/legacy-uid').set({});
      await firestore.doc('students/student-uid').set({
        'email': 'admin@example.test',
        'role': 'admin',
      });

      expect(await repository.isAdmin('admin-uid'), isTrue);
      expect(await repository.isAdmin('legacy-uid'), isTrue);
      expect(await repository.isAdmin('student-uid'), isFalse);
      await firestore.doc('admin/admin-uid').delete();
      expect(await repository.isAdmin('admin-uid'), isFalse);
    },
  );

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

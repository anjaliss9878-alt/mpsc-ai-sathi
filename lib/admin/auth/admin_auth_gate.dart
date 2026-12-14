import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/admin_dashboard_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/services/admin_repository.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/widgets/app_brand_logo.dart';

/// Gatekeeper for the Admin Panel:
/// 1. Signed out -> the shared [LoginScreen].
/// 2. Signed in -> checks the admin identity on the Firestore server.
/// The gate wraps the navigator so account changes remove all admin routes.
class AdminAuthGate extends StatefulWidget {
  const AdminAuthGate({
    super.key,
    required this.child,
    this.authStateChanges,
    this.isAdmin,
    this.signOut,
  });

  final Widget child;
  final Stream<User?>? authStateChanges;
  final Future<bool> Function(String uid)? isAdmin;
  final Future<void> Function()? signOut;

  @override
  State<AdminAuthGate> createState() => _AdminAuthGateState();
}

class _AdminAuthGateState extends State<AdminAuthGate> {
  late final Stream<User?> _authChanges =
      widget.authStateChanges ?? authService.authStateChanges;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _LoadingScaffold();
        }
        if (snapshot.hasError) {
          return _AccessMessage(
            message: 'Could not check the signed-in account: ${snapshot.error}',
            signOut: widget.signOut ?? _signOutCurrentUser,
          );
        }
        final user = snapshot.data;
        if (user == null) {
          return const LoginScreen();
        }
        return _AdminAccessCheck(
          key: ValueKey(user.uid),
          uid: user.uid,
          isAdmin: widget.isAdmin ?? adminRepository.isAdmin,
          signOut: widget.signOut ?? _signOutCurrentUser,
          child: widget.child,
        );
      },
    );
  }
}

class AdminNavigator extends StatelessWidget {
  const AdminNavigator({
    super.key,
    this.dashboard = const AdminDashboardScreen(),
  });

  final Widget dashboard;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => dashboard,
      ),
    );
  }
}

Future<void> _signOutCurrentUser() => authService.signOut();

class _AdminAccessCheck extends StatefulWidget {
  const _AdminAccessCheck({
    super.key,
    required this.uid,
    required this.isAdmin,
    required this.signOut,
    required this.child,
  });

  final String uid;
  final Future<bool> Function(String uid) isAdmin;
  final Future<void> Function() signOut;
  final Widget child;

  @override
  State<_AdminAccessCheck> createState() => _AdminAccessCheckState();
}

class _AdminAccessCheckState extends State<_AdminAccessCheck> {
  late Future<bool> _check = widget.isAdmin(widget.uid);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _check,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _LoadingScaffold();
        }
        if (snapshot.hasError) {
          return _AccessMessage(
            message: 'Could not verify admin access: ${snapshot.error}',
            signOut: widget.signOut,
            retry: () => setState(() {
              _check = widget.isAdmin(widget.uid);
            }),
          );
        }
        if (snapshot.data == true) return widget.child;
        return _AccessMessage(
          message: 'This account is not authorized for the Admin Panel.',
          signOut: widget.signOut,
        );
      },
    );
  }
}

class _AccessMessage extends StatefulWidget {
  const _AccessMessage({
    required this.message,
    required this.signOut,
    this.retry,
  });

  final String message;
  final Future<void> Function() signOut;
  final VoidCallback? retry;

  @override
  State<_AccessMessage> createState() => _AccessMessageState();
}

class _AccessMessageState extends State<_AccessMessage> {
  String? _signOutError;

  Future<void> _signOut() async {
    try {
      await widget.signOut();
    } catch (error) {
      if (mounted) setState(() => _signOutError = 'Sign out failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.message, textAlign: TextAlign.center),
            if (_signOutError != null) Text(_signOutError!),
            if (widget.retry != null)
              TextButton(onPressed: widget.retry, child: const Text('Retry')),
            TextButton(onPressed: _signOut, child: const Text('Sign out')),
          ],
        ),
      ),
    );
  }
}

class _LoadingScaffold extends StatelessWidget {
  const _LoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            AppBrandLogo(size: 72, borderRadius: 16),
            SizedBox(height: 20),
            CircularProgressIndicator(color: AppColors.orange),
          ],
        ),
      ),
    );
  }
}

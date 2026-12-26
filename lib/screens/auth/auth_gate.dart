import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/auth/admin_auth_gate.dart';
import 'package:mpsc_combine_ai/models/student_profile.dart';
import 'package:mpsc_combine_ai/screens/auth/login_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/phone_otp_screen.dart';
import 'package:mpsc_combine_ai/screens/onboarding/diagnostic_flow_screen.dart';
import 'package:mpsc_combine_ai/screens/onboarding/student_onboarding_screen.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/admin_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';

/// Routes the shared Firebase login to the appropriate app.
/// Sign-in, sign-up and logout all flow back through the auth-state stream.
///
/// Also watches the student's own profile in real time so that an admin
/// blocking the account (Student Management -> Block) takes effect
/// immediately, even for a session that is already open. New students are
/// sent through onboarding and the diagnostic test before Home.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.loggedInChild,
    this.auth,
    this.authStateChanges,
    this.signOut,
    this.profiles,
    this.isAdmin,
    this.adminChild = const AdminNavigator(),
  });

  final Widget loggedInChild;
  final AuthService? auth;
  final Stream<User?>? authStateChanges;
  final Future<void> Function()? signOut;
  final ProfileRepository? profiles;
  final Future<bool> Function(String uid)? isAdmin;
  final Widget adminChild;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: authStateChanges ?? (auth ?? authService).userChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthLoadingScaffold();
        }
        if (snapshot.hasError) {
          return _AuthRouteErrorScreen(
            message: 'Could not check the signed-in account: ${snapshot.error}',
            signOut: signOut ?? () => (auth ?? authService).signOut(),
          );
        }
        final user = snapshot.data;
        if (user == null) {
          return const LoginScreen();
        }
        Widget route() => _RoleRoute(
          key: ValueKey(user.uid),
          uid: user.uid,
          isAdmin: isAdmin ?? adminRepository.isAdmin,
          signOut: signOut ?? () => (auth ?? authService).signOut(),
          adminChild: adminChild,
          studentChild: _StudentRoute(
            uid: user.uid,
            phoneNumber: user.phoneNumber,
            user: user,
            auth: auth,
            signOut: signOut ?? () => (auth ?? authService).signOut(),
            profiles: profiles,
            studentChild: loggedInChild,
          ),
        );
        if (authStateChanges != null) return route();
        return ValueListenableBuilder<bool>(
          valueListenable: (auth ?? authService).phoneFlowActive,
          builder: (context, active, _) =>
              active ? const _AuthLoadingScaffold() : route(),
        );
      },
    );
  }
}

class _RoleRoute extends StatefulWidget {
  const _RoleRoute({
    super.key,
    required this.uid,
    required this.isAdmin,
    required this.signOut,
    required this.adminChild,
    required this.studentChild,
  });

  final String uid;
  final Future<bool> Function(String uid) isAdmin;
  final Future<void> Function() signOut;
  final Widget adminChild;
  final Widget studentChild;

  @override
  State<_RoleRoute> createState() => _RoleRouteState();
}

class _RoleRouteState extends State<_RoleRoute> {
  late Future<bool> _check = widget.isAdmin(widget.uid);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _check,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _AuthLoadingScaffold();
        }
        if (snapshot.hasError) {
          return _AuthRouteErrorScreen(
            message: 'Could not verify account role: ${snapshot.error}',
            signOut: widget.signOut,
            retry: () => setState(() {
              _check = widget.isAdmin(widget.uid);
            }),
          );
        }
        return snapshot.data == true ? widget.adminChild : widget.studentChild;
      },
    );
  }
}

class _StudentRoute extends StatelessWidget {
  const _StudentRoute({
    required this.uid,
    required this.phoneNumber,
    required this.user,
    required this.auth,
    required this.signOut,
    required this.profiles,
    required this.studentChild,
  });

  final String uid;
  final String? phoneNumber;
  final User user;
  final AuthService? auth;
  final Future<void> Function()? signOut;
  final ProfileRepository? profiles;
  final Widget studentChild;

  @override
  Widget build(BuildContext context) {
        if (AuthService.needsPhonePassword(user)) {
          return _AuthRouteErrorScreen(
            message: 'नोंदणी पूर्ण करण्यासाठी मोबाईल नंबर पडताळून पासवर्ड सेट करा.\n'
                '(Verify your mobile number and set a password to finish signup.)',
            signOut: signOut ?? _signOutCurrentUser,
            action: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PhoneOtpScreen(
                    auth: auth,
                    purpose: PhoneOtpPurpose.resetPassword,
                  ),
                ),
              ),
              child: const Text('Verify and set password'),
            ),
          );
        }
        final destination = _BlockedStudentGate(
            uid: uid,
            profiles: profiles ?? profileRepository,
            child: studentChild,
          );
        final phone = phoneNumber;
        if (phone == null || phone.isEmpty) {
          return destination;
        }
        return _PhoneProfileGate(
          uid: uid,
          phoneNumber: phone,
          profiles: profiles ?? profileRepository,
          signOut: signOut ?? _signOutCurrentUser,
          child: destination,
        );
  }
}

class _PhoneProfileGate extends StatefulWidget {
  const _PhoneProfileGate({
    required this.uid,
    required this.phoneNumber,
    required this.profiles,
    required this.signOut,
    required this.child,
  });

  final String uid;
  final String phoneNumber;
  final ProfileRepository profiles;
  final Future<void> Function() signOut;
  final Widget child;

  @override
  State<_PhoneProfileGate> createState() => _PhoneProfileGateState();
}

class _PhoneProfileGateState extends State<_PhoneProfileGate> {
  late Future<void> _sync = _syncProfile();

  Future<void> _syncProfile() => widget.profiles.ensurePhoneProfile(
    uid: widget.uid,
    phoneNumber: widget.phoneNumber,
  );

  @override
  void didUpdateWidget(covariant _PhoneProfileGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid ||
        oldWidget.phoneNumber != widget.phoneNumber ||
        oldWidget.profiles != widget.profiles) {
      _sync = _syncProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _sync,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _AuthLoadingScaffold();
        }
        if (snapshot.hasError) {
          return _AuthRouteErrorScreen(
            message:
                'फोन प्रोफाइल सेव्ह करता आले नाही. कृपया पुन्हा प्रयत्न करा.\n'
                '(Could not save your phone profile. Please retry.)\n'
                '${snapshot.error}',
            signOut: widget.signOut,
            retry: () => setState(() {
              _sync = _syncProfile();
            }),
          );
        }
        return widget.child;
      },
    );
  }
}

Future<void> _signOutCurrentUser() => authService.signOut();

class _BlockedStudentGate extends StatelessWidget {
  const _BlockedStudentGate({
    required this.uid,
    required this.profiles,
    required this.child,
  });

  final String uid;
  final ProfileRepository profiles;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<StudentProfile?>(
      stream: profiles.watchProfile(uid),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData &&
            !snapshot.hasError) {
          return const _AuthLoadingScaffold();
        }
        if (profile != null && profile.isBlocked) {
          return const _BlockedScaffold();
        }
        if (snapshot.hasError) {
          return child;
        }
        if (profile == null || profile.needsOnboarding) {
          return StudentOnboardingScreen(existing: profile);
        }
        if (profile.needsDiagnostic) {
          return DiagnosticFlowScreen(profile: profile);
        }
        return child;
      },
    );
  }
}

class _AuthLoadingScaffold extends StatelessWidget {
  const _AuthLoadingScaffold();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: CircularProgressIndicator(color: AppColors.orange),
      ),
    );
  }
}

class _AuthRouteErrorScreen extends StatefulWidget {
  const _AuthRouteErrorScreen({
    required this.message,
    required this.signOut,
    this.retry,
    this.action,
  });

  final String message;
  final Future<void> Function() signOut;
  final VoidCallback? retry;
  final Widget? action;

  @override
  State<_AuthRouteErrorScreen> createState() => _AuthRouteErrorScreenState();
}

class _AuthRouteErrorScreenState extends State<_AuthRouteErrorScreen> {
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
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.message, textAlign: TextAlign.center),
                if (_signOutError != null) ...[
                  const SizedBox(height: 8),
                  Text(_signOutError!, textAlign: TextAlign.center),
                ],
                if (widget.retry != null)
                  TextButton(onPressed: widget.retry, child: const Text('Retry')),
                if (widget.action != null) widget.action!,
                TextButton(
                  onPressed: _signOut,
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockedScaffold extends StatelessWidget {
  const _BlockedScaffold();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.block_rounded, size: 56, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'हे खाते तात्पुरते बंद केले आहे.\n'
                  '(This account has been blocked.)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                const Text(
                  'अधिक माहितीसाठी सहाय्य टीमशी संपर्क करा.\n'
                  '(Please contact support for more information.)',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => authService.signOut(),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/admin/auth/admin_auth_gate.dart';
import 'package:mpsc_combine_ai/models/exam_item.dart';
import 'package:mpsc_combine_ai/models/daily_study_plan.dart';
import 'package:mpsc_combine_ai/models/student_profile.dart';
import 'package:mpsc_combine_ai/models/continue_session.dart';
import 'package:mpsc_combine_ai/models/study_goal.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_hub_screen.dart';
import 'package:mpsc_combine_ai/screens/auth/auth_gate.dart';
import 'package:mpsc_combine_ai/screens/auth/profile_screen.dart';
import 'package:mpsc_combine_ai/screens/courses/courses_tab_screen.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/current_affairs_screen.dart';
import 'package:mpsc_combine_ai/screens/home/home_main_features.dart';
import 'package:mpsc_combine_ai/widgets/home_featured_cards.dart';
import 'package:mpsc_combine_ai/screens/home/home_upgrade_sections.dart';
import 'package:mpsc_combine_ai/screens/live_classes/live_classes_home_screen.dart';
import 'package:mpsc_combine_ai/screens/mcq_practice_screen.dart';
import 'package:mpsc_combine_ai/screens/mistake_book_screen.dart';
import 'package:mpsc_combine_ai/screens/mock_tests_screen.dart';
import 'package:mpsc_combine_ai/screens/my_performance_screen.dart';
import 'package:mpsc_combine_ai/screens/notifications/notifications_inbox_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/screens/revision/revision_hub_screen.dart';
import 'package:mpsc_combine_ai/screens/search/global_search_screen.dart';
import 'package:mpsc_combine_ai/screens/study_goal_screen.dart';
import 'package:mpsc_combine_ai/screens/subject_notes_screen.dart';
import 'package:mpsc_combine_ai/screens/tests/tests_tab_screen.dart';
import 'package:mpsc_combine_ai/screens/topic_list_screen.dart';
import 'package:mpsc_combine_ai/screens/videos_screen.dart';
import 'package:mpsc_combine_ai/models/notification_item.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/notes_repository.dart';
import 'package:mpsc_combine_ai/services/notification_repository.dart';
import 'package:mpsc_combine_ai/services/profile_repository.dart';
import 'package:mpsc_combine_ai/services/student_progress_repository.dart';
import 'package:mpsc_combine_ai/theme/app_brand.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/theme/app_theme.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/widgets/app_brand_logo.dart';
import 'package:mpsc_combine_ai/widgets/firebase_initializer.dart';

void main() {
  // Required for Flutter web plugins / Firebase before first frame.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MpscCombineApp());
}

// ─── Data Models ──────────────────────────────────────────────────────────────

class FeatureItem {
  const FeatureItem({
    required this.title,
    required this.icon,
    this.screen,
    this.onTap,
  }) : assert(
         screen != null || onTap != null,
         'FeatureItem needs either a screen to push or a custom onTap.',
       );

  final String title;
  final IconData icon;

  /// Pushed via [Navigator] when tapped, unless [onTap] is provided instead
  /// (e.g. to switch bottom-nav tabs, like the Profile card does).
  final Widget? screen;
  final VoidCallback? onTap;
}

class ContinueItem {
  const ContinueItem({
    required this.title,
    required this.subtitle,
    required this.progress,
    required this.icon,
    required this.snackMessage,
    this.session,
  });

  final String title;
  final String subtitle;
  final double progress;
  final IconData icon;
  final String snackMessage;
  final ContinueSession? session;
}

// ─── Root App ─────────────────────────────────────────────────────────────────

class MpscCombineApp extends StatefulWidget {
  const MpscCombineApp({super.key});

  @override
  State<MpscCombineApp> createState() => _MpscCombineAppState();
}

class _MpscCombineAppState extends State<MpscCombineApp> {
  final AppThemeController _themeController = AppThemeController();

  @override
  void initState() {
    super.initState();
    _themeController.addListener(_handleThemeChanged);
  }

  void _handleThemeChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _themeController.removeListener(_handleThemeChanged);
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeController.themeMode,
      initialRoute: kIsWeb && Uri.base.path.startsWith('/admin')
          ? '/admin'
          : null,
      home: const AuthGate(loggedInChild: MainShell()),
      onGenerateInitialRoutes: appInitialRoutes,
      onGenerateRoute: appRoute,
      builder: (context, child) =>
          AppThemeScope(
            controller: _themeController,
            child: FirebaseInitializer(child: child!),
          ),
    );
  }
}

Route<dynamic>? appRoute(RouteSettings settings, {Widget? adminPage}) {
  if (settings.name?.startsWith('/admin') ?? false) {
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (_) => adminPage ?? const AdminAuthGate(child: AdminNavigator()),
    );
  }
  return null;
}

List<Route<dynamic>> appInitialRoutes(String initialRoute, {Widget? adminPage}) {
  final route = appRoute(
    RouteSettings(name: initialRoute),
    adminPage: adminPage,
  );
  return [
    route ??
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/'),
          builder: (_) => const AuthGate(loggedInChild: MainShell()),
        ),
  ];
}

// ─── Main Shell with Bottom Navigation ────────────────────────────────────────

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  void _onNavTap(int index) {
    setState(() => _currentIndex = index);
  }

  /// Lets tab content (e.g. the Home dashboard's Profile card) switch the
  /// bottom-nav tab directly, instead of pushing a second Profile route.
  void _goToTab(int index) => setState(() => _currentIndex = index);

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final tabIndices = [0, 1, if (enableAiVideoFeature) 2, 3, 4];
    final Widget body = switch (tabIndices[_currentIndex]) {
      0 => HomeScreen(onSnack: _showSnack, onNavigateToTab: _goToTab),
      1 => const CoursesTabScreen(),
      2 => const AiTeacherHubScreen(embeddedInTab: true),
      3 => const TestsTabScreen(),
      _ => const ProfileScreen(),
    };

    return Scaffold(
      body: body,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onNavTap,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_outlined),
            activeIcon: Icon(Icons.menu_book_rounded),
            label: 'Courses',
          ),
          if (enableAiVideoFeature)
            BottomNavigationBarItem(
              icon: Icon(Icons.psychology_outlined),
              activeIcon: Icon(Icons.psychology_rounded),
              label: 'AI Teacher',
            ),
          BottomNavigationBarItem(
            icon: Icon(Icons.fact_check_outlined),
            activeIcon: Icon(Icons.fact_check_rounded),
            label: 'Tests',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            activeIcon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// ─── Home Screen ──────────────────────────────────────────────────────────────

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onSnack,
    required this.onNavigateToTab,
  });

  final void Function(String message) onSnack;

  /// Switches the bottom-nav tab (used by the Profile card below).
  final void Function(int tabIndex) onNavigateToTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StudentProfile? _profile;
  bool _isLoadingProfile = true;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final uid = authService.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _isLoadingProfile = false);
      return;
    }
    try {
      final profile = await profileRepository.getProfile(uid);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _isLoadingProfile = false;
      });
    } catch (_) {
      // Dashboard falls back to defaults below — a Firestore hiccup here
      // must never block the Home screen from rendering.
      if (mounted) setState(() => _isLoadingProfile = false);
    }
  }

  Future<void> _openAiClassroom(BuildContext context) async {
    if (!enableAiVideoFeature) return;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AiTeacherHubScreen()));
  }

  Future<void> _openContinueSession(ContinueSession session) async {
    switch (session.type) {
      case 'classroom':
        await _openAiClassroom(context);
        return;
      case 'mcq':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const McqPracticeScreen()),
        );
        return;
      case 'test':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const MockTestsScreen()),
        );
        return;
      case 'revision':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const RevisionHubScreen()),
        );
        return;
      case 'current_affairs':
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CurrentAffairsScreen()),
        );
        return;
      case 'video':
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const VideosScreen()));
        return;
      case 'notes':
      case 'chapter':
      default:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const SubjectNotesScreen()),
        );
    }
  }

  IconData _iconForContinue(String type) => switch (type) {
    'mcq' => Icons.quiz_rounded,
    'classroom' => Icons.co_present_rounded,
    'test' => Icons.assignment_rounded,
    'revision' => Icons.style_rounded,
    'current_affairs' => Icons.newspaper_rounded,
    'video' => Icons.smart_display_rounded,
    _ => Icons.menu_book_rounded,
  };

  List<FeatureItem> _buildFeatures() {
    return [
      if (enableAiVideoFeature)
        FeatureItem(
          title: 'AI Teacher',
          icon: Icons.psychology_rounded,
          onTap: () => widget.onNavigateToTab(2),
        ),
      FeatureItem(
        title: 'Courses',
        icon: Icons.menu_book_rounded,
        onTap: () => widget.onNavigateToTab(1),
      ),
      const FeatureItem(
        title: 'Notes',
        icon: Icons.library_books_rounded,
        screen: SubjectNotesScreen(),
      ),
      const FeatureItem(
        title: 'Practice',
        icon: Icons.quiz_rounded,
        screen: McqPracticeScreen(),
      ),
      FeatureItem(
        title: 'Tests',
        icon: Icons.fact_check_rounded,
        onTap: () => widget.onNavigateToTab(3),
      ),
      const FeatureItem(
        title: 'PYQ',
        icon: Icons.history_edu_rounded,
        screen: PyqScreen(),
      ),
      const FeatureItem(
        title: 'Revision',
        icon: Icons.style_rounded,
        screen: RevisionHubScreen(),
      ),
      const FeatureItem(
        title: 'Live Classes',
        icon: Icons.live_tv_rounded,
        screen: LiveClassesHomeScreen(),
      ),
      const FeatureItem(
        title: 'My Progress',
        icon: Icons.insights_rounded,
        screen: MyPerformanceScreen(),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth > 600 ? 24.0 : 16.0;
    final maxContentWidth = screenWidth > 800 ? 800.0 : double.infinity;
    final features = _buildFeatures();
    final featureColumns = switch (screenWidth) {
      >= 1100 => 4,
      >= 650 => 3,
      _ => 2,
    };
    final featureAspectRatio = screenWidth >= 650 ? 1.2 : 1.25;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentWidth),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _HomeHeader(horizontalPadding: horizontalPadding),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  child: _WelcomeSection(
                    studentName: _profile?.name,
                    targetExam: _profile?.targetExam,
                    isLoadingProfile: _isLoadingProfile,
                    onQuickStart: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const StudyGoalScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    14,
                    horizontalPadding,
                    0,
                  ),
                  child: const HomeFeaturedCards(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    20,
                    horizontalPadding,
                    0,
                  ),
                  child: _SearchBar(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const GlobalSearchScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    0,
                  ),
                  child: Builder(
                    builder: (context) {
                      final uid = authService.currentUser?.uid;
                      if (uid == null) {
                        return _DailyTargetAndStreak(
                          onTap: () => widget.onSnack(
                            'Sign in to track daily targets and streaks.',
                          ),
                        );
                      }
                      return _DailyTargetAndStreak(
                        uid: uid,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const StudyGoalScreen(),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    24,
                    horizontalPadding,
                    0,
                  ),
                  child: const _SectionTitle(title: 'Continue Studying'),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    12,
                    horizontalPadding,
                    0,
                  ),
                  child: Builder(
                    builder: (context) {
                      final uid = authService.currentUser?.uid;
                      if (uid == null) {
                        return _ContinueStudyingHero(
                          onResume: () => widget.onNavigateToTab(1),
                        );
                      }
                      return StreamBuilder<List<ContinueSession>>(
                        stream: studentProgressRepository.watchContinueSessions(
                          uid,
                        ),
                        builder: (context, snapshot) {
                          final sessions =
                              (snapshot.data ?? const <ContinueSession>[])
                                  .where(
                                    (session) =>
                                        enableAiVideoFeature ||
                                        session.type != 'classroom',
                                  )
                                  .toList();
                          final latestSession = sessions.isEmpty
                              ? null
                              : sessions.first;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _ContinueStudyingHero(
                                session: latestSession,
                                hasError: snapshot.hasError,
                                onResume: latestSession == null
                                    ? () => widget.onNavigateToTab(1)
                                    : () => _openContinueSession(latestSession),
                              ),
                              if (sessions.length > 1) ...[
                                const SizedBox(height: 16),
                                Text(
                                  'Recent sessions',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 148,
                                  child: ListView.separated(
                                    padding: EdgeInsets.zero,
                                    scrollDirection: Axis.horizontal,
                                    itemCount: sessions.length > 8
                                        ? 7
                                        : sessions.length - 1,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 12),
                                    itemBuilder: (context, index) {
                                      final session = sessions[index + 1];
                                      final item = ContinueItem(
                                        title: session.title,
                                        subtitle: session.subtitle,
                                        progress: session.progress,
                                        icon: _iconForContinue(session.type),
                                        snackMessage: '',
                                        session: session,
                                      );
                                      return ContinueLearningCard(
                                        item: item,
                                        onTap: () =>
                                            _openContinueSession(session),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    24,
                    horizontalPadding,
                    0,
                  ),
                  child: const GroupCCrashCourseCard(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPadding, 16, horizontalPadding, 0),
                  child: Builder(builder: (context) {
                    final uid = authService.currentUser?.uid;
                    return uid == null ? const SizedBox.shrink() : MistakeBookEntry(uid: uid);
                  }),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    24,
                    horizontalPadding,
                    0,
                  ),
                  child: const HomeMainFeaturesSection(),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    28,
                    horizontalPadding,
                    0,
                  ),
                  child: const _SectionTitle(title: 'Start Learning'),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  12,
                  horizontalPadding,
                  0,
                ),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: featureColumns,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: featureAspectRatio,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final feature = features[index];
                    return FeatureCard(
                      feature: feature,
                      onTap: () {
                        if (feature.onTap != null) {
                          feature.onTap!();
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => feature.screen!,
                            ),
                          );
                        }
                      },
                    );
                  }, childCount: features.length),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    28,
                    horizontalPadding,
                    0,
                  ),
                  child: Row(
                    children: [
                      const Expanded(child: _SectionTitle(title: 'Subjects')),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SubjectNotesScreen(),
                            ),
                          );
                        },
                        child: const Text('See All'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 112,
                  child: StreamBuilder<List<SubjectItem>>(
                    stream: notesRepository.watchPublishedSubjects(
                      examId: kGroupBCombinedExamId,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            12,
                            horizontalPadding,
                            0,
                          ),
                          child: Text(
                            'Subjects could not be loaded. Please try again.',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      }
                      final subjects = snapshot.data ?? const <SubjectItem>[];
                      if (!snapshot.hasData) {
                        return const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      if (subjects.isEmpty) {
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            12,
                            horizontalPadding,
                            0,
                          ),
                          child: Text(
                            'No published subjects yet.',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                        );
                      }
                      return ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          12,
                          horizontalPadding,
                          0,
                        ),
                        scrollDirection: Axis.horizontal,
                        itemCount: subjects.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (context, index) {
                          final subject = subjects[index];
                          return ActionChip(
                            avatar: Icon(
                              subject.icon,
                              size: 18,
                              color: AppColors.navy,
                            ),
                            label: Text(subject.title),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      TopicListScreen(subject: subject),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: HomeUpgradeSections(
                  horizontalPadding: horizontalPadding,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Reusable Widgets ─────────────────────────────────────────────────────────

/// Bell icon with a live unread-count badge, sourced from the same
/// `students/{uid}/inbox` stream the [NotificationsInboxScreen] reads —
/// so it updates instantly whenever the Admin Panel sends a notification.
class _NotificationsBellButton extends StatelessWidget {
  const _NotificationsBellButton();

  @override
  Widget build(BuildContext context) {
    final uid = authService.currentUser?.uid;
    return IconButton(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const NotificationsInboxScreen(),
        ),
      ),
      icon: uid == null
          ? const Icon(Icons.notifications_outlined, color: Colors.white)
          : StreamBuilder<List<NotificationItem>>(
              stream: notificationRepository.watchInbox(uid),
              builder: (context, snapshot) {
                final unread = (snapshot.data ?? const <NotificationItem>[])
                    .where((n) => !n.isRead)
                    .length;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.notifications_outlined,
                      color: Colors.white,
                    ),
                    if (unread > 0)
                      Positioned(
                        right: -4,
                        top: -4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          decoration: const BoxDecoration(
                            color: AppColors.sky,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            unread > 9 ? '9+' : '$unread',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({required this.horizontalPadding});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navyDark, AppColors.navy, AppColors.navyLight],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          20,
          horizontalPadding,
          28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const AppBrandLogo(size: 48, borderRadius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kAppName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        kAppTagline,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const _NotificationsBellButton(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeSection extends StatelessWidget {
  const _WelcomeSection({
    required this.onQuickStart,
    required this.studentName,
    required this.targetExam,
    required this.isLoadingProfile,
  });

  final VoidCallback onQuickStart;
  final String? studentName;
  final String? targetExam;
  final bool isLoadingProfile;

  @override
  Widget build(BuildContext context) {
    final name = (studentName != null && studentName!.trim().isNotEmpty)
        ? studentName!.trim()
        : 'Student';
    final hasTargetExam = targetExam != null && targetExam!.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hello, $name!',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                if (!isLoadingProfile && hasTargetExam)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sky.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.flag_rounded,
                          size: 13,
                          color: AppColors.sky,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Target: ${targetExam!.trim()}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.sky,
                                  fontWeight: FontWeight.w700,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    'Ready to crack the MPSC Combine exam?',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: AppColors.sky,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: onQuickStart,
              borderRadius: BorderRadius.circular(14),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Start',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 1,
      shadowColor: scheme.shadow.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Search subjects, notes, or questions',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyTargetAndStreak extends StatefulWidget {
  const _DailyTargetAndStreak({this.uid, required this.onTap});

  final String? uid;
  final VoidCallback onTap;

  @override
  State<_DailyTargetAndStreak> createState() => _DailyTargetAndStreakState();
}

class _DailyTargetAndStreakState extends State<_DailyTargetAndStreak> {
  Stream<StudyGoal>? _goalStream;
  Stream<int>? _streakStream;
  Stream<DailyStudyPlan?>? _dailyPlanStream;
  Stream<List<PersistedTestAttempt>>? _attemptStream;

  @override
  void initState() {
    super.initState();
    final uid = widget.uid;
    if (uid != null) {
      _goalStream = studentProgressRepository.watchTodayGoal(uid);
      _streakStream = studentProgressRepository.watchStudyStreak(uid);
      _dailyPlanStream = studentProgressRepository.watchDailyPlan(uid);
      _attemptStream = studentProgressRepository.watchTestAttempts(uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.uid == null) {
      return _DailyTargetCard(
        goal: StudyGoal.emptyForToday(),
        streakDays: 0,
        completedMcqs: 0,
        studyMinutes: 0,
        onTap: widget.onTap,
      );
    }

    return StreamBuilder<StudyGoal>(
      stream: _goalStream,
      builder: (context, goalSnapshot) {
        return StreamBuilder<int>(
          stream: _streakStream,
          builder: (context, streakSnapshot) {
            return StreamBuilder<DailyStudyPlan?>(
              stream: _dailyPlanStream,
              builder: (context, planSnapshot) {
                return StreamBuilder<List<PersistedTestAttempt>>(
                  stream: _attemptStream,
                  builder: (context, attemptSnapshot) {
                    final todayKey = StudyGoal.todayKey();
                    final completedMcqs =
                        (attemptSnapshot.data ?? const <PersistedTestAttempt>[])
                            .where(
                              (attempt) =>
                                  attempt.kind.toLowerCase() == 'mcq' &&
                                  StudyGoal.todayKey(attempt.dateTime) ==
                                      todayKey,
                            )
                            .fold<int>(
                              0,
                              (total, attempt) => total + attempt.attempted,
                            );
                    final completedTasks =
                        planSnapshot.data?.completedTasks ?? const [];
                    final studyMinutes = completedTasks.fold<int>(0, (
                      total,
                      task,
                    ) {
                      final recordedMinutes =
                          task.studyMinutes +
                          task.revisionMinutes +
                          task.practiceMinutes;
                      return total +
                          (recordedMinutes > 0
                              ? recordedMinutes
                              : task.durationMinutes);
                    });
                    final hasError =
                        goalSnapshot.hasError ||
                        streakSnapshot.hasError ||
                        planSnapshot.hasError ||
                        attemptSnapshot.hasError;

                    return _DailyTargetCard(
                      goal: goalSnapshot.data ?? StudyGoal.emptyForToday(),
                      streakDays: streakSnapshot.data ?? 0,
                      completedMcqs: completedMcqs,
                      studyMinutes: studyMinutes,
                      hasError: hasError,
                      onTap: widget.onTap,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _DailyTargetCard extends StatelessWidget {
  const _DailyTargetCard({
    required this.goal,
    required this.streakDays,
    required this.completedMcqs,
    required this.studyMinutes,
    required this.onTap,
    this.hasError = false,
  });

  final StudyGoal goal;
  final int streakDays;
  final int completedMcqs;
  final int studyMinutes;
  final VoidCallback onTap;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final studyHours = (studyMinutes / 60).toStringAsFixed(1);

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily Target & Study Streak',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${goal.completedCount} of ${goal.totalCount} daily targets complete',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 64,
                    height: 64,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: goal.progress,
                            strokeWidth: 6,
                            strokeCap: StrokeCap.round,
                            backgroundColor: scheme.primary.withValues(
                              alpha: 0.12,
                            ),
                            color: scheme.primary,
                            semanticsLabel: 'Daily target progress',
                          ),
                        ),
                        Text(
                          '${(goal.progress * 100).round()}%',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _DailyMetric(
                      icon: Icons.quiz_outlined,
                      value: hasError ? '—' : '$completedMcqs',
                      label: 'MCQs solved',
                    ),
                  ),
                  _MetricDivider(color: scheme.outlineVariant),
                  Expanded(
                    child: _DailyMetric(
                      icon: Icons.schedule_rounded,
                      value: hasError ? '—' : '${studyHours}h',
                      label: 'Study hours',
                    ),
                  ),
                  _MetricDivider(color: scheme.outlineVariant),
                  Expanded(
                    child: _DailyMetric(
                      icon: Icons.local_fire_department_rounded,
                      value: hasError ? '—' : '$streakDays',
                      label: 'Day streak',
                    ),
                  ),
                ],
              ),
              if (hasError) ...[
                const SizedBox(height: 12),
                Text(
                  'Some progress details could not be loaded.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyMetric extends StatelessWidget {
  const _DailyMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(icon, size: 19, color: theme.colorScheme.primary),
        const SizedBox(height: 6),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 42, color: color);
  }
}

class _ContinueStudyingHero extends StatelessWidget {
  const _ContinueStudyingHero({
    this.session,
    this.hasError = false,
    required this.onResume,
  });

  final ContinueSession? session;
  final bool hasError;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSession = session != null && !hasError;
    final title = hasError
        ? 'Could not load your recent session'
        : hasSession
        ? session!.title
        : 'Ready for your next topic?';
    final subtitle = hasError
        ? 'Open your courses to continue preparing.'
        : hasSession
        ? session!.subtitle
        : 'Choose a subject or chapter and start studying.';
    final progress = hasSession
        ? session!.progress.clamp(0.0, 1.0).toDouble()
        : 0.0;

    return Card(
      clipBehavior: Clip.antiAlias,
      color: scheme.surfaceContainerHighest,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    hasSession
                        ? _continueIconForType(session!.type)
                        : Icons.auto_stories_rounded,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hasSession ? 'LAST STUDIED' : 'YOUR NEXT STUDY SESSION',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
                if (hasSession)
                  Text(
                    '${(progress * 100).round()}%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (hasSession) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: scheme.primary.withValues(alpha: 0.12),
                  color: scheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: onResume,
                icon: Icon(
                  hasSession
                      ? Icons.play_arrow_rounded
                      : Icons.menu_book_rounded,
                ),
                label: Text(hasSession ? 'Resume' : 'Browse Courses'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

IconData _continueIconForType(String type) => switch (type) {
  'mcq' => Icons.quiz_rounded,
  'classroom' => Icons.co_present_rounded,
  'test' => Icons.assignment_rounded,
  'revision' => Icons.style_rounded,
  'current_affairs' => Icons.newspaper_rounded,
  'video' => Icons.smart_display_rounded,
  _ => Icons.menu_book_rounded,
};

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
      ],
    );
  }
}

class TappableCard extends StatelessWidget {
  const TappableCard({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

class FeatureCard extends StatelessWidget {
  const FeatureCard({super.key, required this.feature, required this.onTap});

  final FeatureItem feature;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(feature.icon, color: AppColors.navy, size: 23),
              ),
              const Spacer(),
              Text(
                feature.title,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                  height: 1.25,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 12,
                color: AppColors.gold,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ContinueLearningCard extends StatelessWidget {
  const ContinueLearningCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  final ContinueItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 220,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(item.icon, color: scheme.primary, size: 20),
                    ),
                    const Spacer(),
                    Text(
                      '${(item.progress * 100).toInt()}%',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                    height: 1.25,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: item.progress,
                    minHeight: 4,
                    backgroundColor: scheme.primary.withValues(alpha: 0.12),
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

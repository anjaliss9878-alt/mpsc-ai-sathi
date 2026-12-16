import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/main.dart';
import 'package:mpsc_combine_ai/models/chapter_item.dart';
import 'package:mpsc_combine_ai/models/subject_item.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_hub_screen.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_classroom/ai_teacher_classroom_screen.dart';
import 'package:mpsc_combine_ai/screens/ai_teacher_screen.dart';
import 'package:mpsc_combine_ai/screens/current_affairs_screen.dart';
import 'package:mpsc_combine_ai/screens/home/home_main_features.dart';
import 'package:mpsc_combine_ai/screens/home/home_group_c_subjects.dart';
import 'package:mpsc_combine_ai/screens/jobs/job_alerts_screen.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/screens/practice/smart_practice_test_series_screen.dart';
import 'package:mpsc_combine_ai/screens/pyq_screen.dart';
import 'package:mpsc_combine_ai/screens/study_content/study_content_screen.dart';
import 'package:mpsc_combine_ai/screens/study_planner_screen.dart';
import 'package:mpsc_combine_ai/screens/syllabus/syllabus_tracker_screen.dart';
import 'package:mpsc_combine_ai/screens/videos_screen.dart';
import 'package:mpsc_combine_ai/screens/weakness/ai_weakness_tracker_screen.dart';
import 'package:mpsc_combine_ai/utils/feature_flags.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('AI Video Home exposure follows its feature flag', () {
    expect(
      kMainFeatures.any(
        (feature) => feature.id == MainFeatureId.onDemandAiVideo,
      ),
      isTrue,
    );
    expect(
      homeMainFeatures().any(
        (feature) => feature.id == MainFeatureId.onDemandAiVideo,
      ),
      enableAiVideoFeature,
    );
    expect(
      homeMainFeatures().any(
        (feature) => feature.id == MainFeatureId.videoLibrary,
      ),
      isFalse,
    );
  });

  testWidgets('disabled AI Teacher hub does not load its classroom', (
    tester,
  ) async {
    if (enableAiVideoFeature) return;
    await tester.pumpWidget(const MaterialApp(home: AiTeacherHubScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('AI शिक्षक'), findsNothing);
  });

  testWidgets('disabled classroom route does not render video UI', (
    tester,
  ) async {
    if (enableAiVideoFeature) return;
    await tester.pumpWidget(
      const MaterialApp(
        home: AiTeacherClassroomScreen(initialTopic: 'Indian polity'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('AI शिक्षक'), findsNothing);
  });

  testWidgets('Home Main Features shows enabled Home cards only', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: HomeMainFeaturesSection(),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Main Features'), findsOneWidget);
    expect(
      find.byType(MainFeatureCard),
      findsNWidgets(homeMainFeatures().length),
    );

    for (final feature in homeMainFeatures()) {
      expect(find.text(feature.title), findsOneWidget);
      expect(find.byKey(ValueKey<String>(feature.cardKey)), findsOneWidget);
    }

    expect(find.text('Previous Year Questions (PYQ)'), findsNothing);
    expect(find.text('Current Affairs + Daily Quiz'), findsNothing);
    expect(find.text('Smart Practice + Test Series'), findsNothing);
    expect(find.text('Instant Doubt Solving'), findsNothing);
    expect(find.text('Syllabus Tracker + Progress'), findsNothing);
    expect(
      find.text('On-Demand AI Video'),
      enableAiVideoFeature ? findsOneWidget : findsNothing,
    );
    expect(find.text('Study Videos'), findsNothing);
    expect(find.text('Job Alerts'), findsNothing);
  });

  testWidgets('Main Features grid fits a phone-width Home layout', (
    tester,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final old = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details);
      old?.call(details);
    };
    addTearDown(() => FlutterError.onError = old);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: HomeMainFeaturesSection(),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Main Features'), findsOneWidget);
    expect(
      find.byType(MainFeatureCard),
      findsNWidgets(homeMainFeatures().length),
    );
    expect(errors.where((e) => e.toString().contains('overflowed')), isEmpty);
  });

  test('Home Main Feature cards open their existing screens', () {
    final visible = homeMainFeatures();
    expect(visible[0].buildScreen(), isA<StudyPlannerScreen>());
    expect(visible[1].buildScreen(), isA<AiWeaknessTrackerScreen>());
    expect(visible.any((feature) => feature.id == MainFeatureId.jobAlerts), isFalse);
    expect(visible.any((feature) => feature.id == MainFeatureId.videoLibrary), isFalse);
  });

  test('other existing feature screens remain available', () {
    expect(kMainFeatures[1].buildScreen(), isA<PyqScreen>());
    expect(kMainFeatures[2].buildScreen(), isA<CurrentAffairsScreen>());
    expect(
      kMainFeatures[3].buildScreen(),
      isA<SmartPracticeTestSeriesScreen>(),
    );
    expect(kMainFeatures[5].buildScreen(), isA<AiTeacherScreen>());
    expect(kMainFeatures[6].buildScreen(), isA<SyllabusTrackerScreen>());
    expect(kMainFeatures[8].buildScreen(), isA<AiTeacherHubScreen>());
    expect(
      kMainFeatures.firstWhere((feature) => feature.id == MainFeatureId.jobAlerts).buildScreen(),
      isA<JobAlertsScreen>(),
    );
    expect(
      kMainFeatures
          .firstWhere((feature) => feature.id == MainFeatureId.videoLibrary)
          .buildScreen(),
      isA<VideosScreen>(),
    );
    expect(kMainFeatures.last.buildScreen(), isA<StudyContentScreen>());
  });

  testWidgets('every Main Feature card is tappable', (tester) async {
    final opened = <MainFeatureId>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HomeMainFeaturesSection(
                onOpen: (feature) => opened.add(feature.id),
              ),
            ),
          ),
        ),
      ),
    );

    for (final feature in homeMainFeatures()) {
      await tester.ensureVisible(find.byKey(ValueKey<String>(feature.cardKey)));
      await tester.tap(find.byKey(ValueKey<String>(feature.cardKey)));
      await tester.pump();
    }

    expect(opened, homeMainFeatures().map((f) => f.id).toList());
  });

  testWidgets('Job Alerts shows published-feed empty state, not a fake list', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: JobAlertsScreen()));
    expect(find.text('Job Alerts'), findsWidgets);
    expect(find.text('Coming Soon'), findsNothing);
    expect(find.textContaining('Automatic external job feeds'), findsOneWidget);
  });

  testWidgets('Smart Practice hub does not show Coming Soon', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SmartPracticeTestSeriesScreen()),
    );
    expect(find.text('Smart Practice + Test Series'), findsWidgets);
    expect(find.text('Coming Soon'), findsNothing);
    expect(find.text('Smart Practice'), findsOneWidget);
    expect(find.text('Test Series'), findsOneWidget);
  });

  testWidgets('Home shows Group C subjects and tappable Coming Soon upcoming courses',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await courseLanguageController.select(CourseLanguage.marathi);
    addTearDown(() => courseLanguageController.select(CourseLanguage.marathi));
    tester.view.physicalSize = const Size(1200, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: HomeScreen(
        onSnack: (_) {},
        onNavigateToTab: (_) {},
        currentUid: () => null,
      )),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Live Classes'), findsNothing);
    expect(find.text('Study Videos'), findsNothing);
    expect(find.text('Job Alerts'), findsNothing);
    expect(find.text('Personalized Daily Planner'), findsOneWidget);
    expect(find.text('AI Weakness Tracker'), findsOneWidget);
    expect(find.text('Continue Studying'), findsOneWidget);
    expect(find.text('General Ability Test'), findsNothing);
    expect(find.textContaining('0/390 topics'), findsNothing);

    for (final subject in homeGroupCSubjects) {
      final row = find.byKey(ValueKey('home-progress-${subject.id}'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text(subject.marathi)), findsOneWidget);
    }

    final banner = find.byKey(const ValueKey('home-upcoming-batches'));
    expect(banner, findsOneWidget);
    expect(find.text('आगामी कोर्सेस'), findsOneWidget);
    for (final course in upcomingCourses) {
      final card = find.byKey(ValueKey('home-upcoming-${course.id}'));
      await tester.ensureVisible(card);
      expect(find.descendant(of: card, matching: find.text(course.marathi)), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('लवकरच')), findsOneWidget);
    }

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming Courses'), findsOneWidget);
    for (final course in upcomingCourses) {
      final card = find.byKey(ValueKey('home-upcoming-${course.id}'));
      await tester.ensureVisible(card);
      expect(find.descendant(of: card, matching: find.text(course.english)), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Coming Soon')), findsOneWidget);
    }
    for (final course in upcomingCourses) {
      final card = find.byKey(ValueKey('home-upcoming-${course.id}'));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Coming Soon! We will notify you as soon as this batch launches.'),
        findsOneWidget,
      );
      expect(find.byType(GroupCCrashCourseNotesScreen), findsNothing);
    }
    for (final subject in homeGroupCSubjects) {
      final row = find.byKey(ValueKey('home-progress-${subject.id}'));
      expect(find.descendant(of: row, matching: find.text(subject.english)), findsOneWidget);
    }
    await tester.tap(find.text('Marathi'));
    await tester.pumpAndSettle();
    expect(find.text('राज्यशास्त्र'), findsWidgets);
  });

  testWidgets('Group C progress combines maths and reasoning topics',
      (tester) async {
    SyllabusTopicProgress topic(String id, SyllabusTopicStatus status) =>
        SyllabusTopicProgress(
          subject: SubjectItem(id: id, title: id, subtitle: '', iconName: '', order: 0),
          chapter: ChapterItem(id: id, subjectId: id, title: id, order: 0),
          status: status,
        );
    final opened = <String>[];
    final snapshot = SyllabusProgressSnapshot(topics: [
      topic('group_c_prelims_ankganit', SyllabusTopicStatus.completed),
      topic('group_c_prelims_buddhibatta', SyllabusTopicStatus.pending),
      topic('mpsc_group_b_mains_paper1_marathi', SyllabusTopicStatus.completed),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: HomeGroupCProgress(
        snapshot: snapshot,
        onOpen: (subject) => opened.add(subject.id),
      )),
    ));
    final aptitude = find.byKey(const ValueKey('home-progress-aptitude'));
    final bar = tester.widget<LinearProgressIndicator>(
      find.descendant(of: aptitude, matching: find.byType(LinearProgressIndicator)),
    );
    expect(bar.value, 0.5);
    expect(find.descendant(
      of: find.byKey(const ValueKey('home-progress-polity')),
      matching: find.text('—'),
    ), findsOneWidget);
    await tester.tap(aptitude);
    expect(opened, ['aptitude']);
    expect(homeGroupCSubjects.every((subject) => subject.courseSubject.id == subject.id), isTrue);
  });

  testWidgets('each Group C subject chip opens its corresponding subject',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await courseLanguageController.select(CourseLanguage.english);
    addTearDown(() => courseLanguageController.select(CourseLanguage.marathi));
    tester.view.physicalSize = const Size(1800, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HomeGroupCSubjectChips(
          horizontalPadding: 16,
          onOpen: (subject) => opened.add(subject.courseSubject.id),
        ),
      ),
    ));
    for (final subject in homeGroupCSubjects) {
      final chip = find.byKey(ValueKey('home-subject-${subject.id}'));
      expect(find.descendant(of: chip, matching: find.text(subject.english)), findsOneWidget);
      await tester.tap(chip);
    }
    expect(opened, homeGroupCSubjects.map((subject) => subject.id).toList());
  });
}

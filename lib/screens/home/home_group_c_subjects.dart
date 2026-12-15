import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/syllabus_progress_tracker.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';

class HomeGroupCSubject {
  const HomeGroupCSubject(this.id, this.marathi, this.english, this.icon);

  final String id;
  final String marathi;
  final String english;
  final IconData icon;

  GroupCCrashCourseSubject get courseSubject =>
      groupCCrashCourseSubjects.firstWhere((subject) => subject.id == id);
}

const homeGroupCSubjects = <HomeGroupCSubject>[
  HomeGroupCSubject('polity', 'राज्यशास्त्र', 'Polity', Icons.account_balance),
  HomeGroupCSubject('geography', 'भूगोल', 'Geography', Icons.public),
  HomeGroupCSubject('history', 'इतिहास', 'History', Icons.history_edu),
  HomeGroupCSubject('economy', 'अर्थशास्त्र', 'Economics', Icons.trending_up),
  HomeGroupCSubject('science', 'सामान्य विज्ञान', 'General Science', Icons.science),
  HomeGroupCSubject('aptitude', 'अंकगणित व बुद्धिमत्ता', 'Maths & Reasoning', Icons.calculate),
  HomeGroupCSubject('current_affairs', 'चालू घडामोडी', 'Current Affairs', Icons.newspaper),
];

void openHomeGroupCSubject(BuildContext context, HomeGroupCSubject subject) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => GroupCCrashCourseNotesScreen(
      subject: subject.courseSubject,
      repository: CrashCourseRepository(),
    ),
  ));
}

class HomeGroupCSubjectChips extends StatelessWidget {
  const HomeGroupCSubjectChips({super.key, required this.horizontalPadding, this.onOpen});

  final double horizontalPadding;
  final void Function(HomeGroupCSubject subject)? onOpen;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 112,
    child: ListView.separated(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 0),
      scrollDirection: Axis.horizontal,
      itemCount: homeGroupCSubjects.length,
      separatorBuilder: (_, _) => const SizedBox(width: 10),
      itemBuilder: (context, index) {
        final subject = homeGroupCSubjects[index];
        return ActionChip(
          key: ValueKey('home-subject-${subject.id}'),
          avatar: Icon(subject.icon, size: 18, color: AppColors.navy),
          label: CourseText(subject.marathi, english: subject.english),
          onPressed: () => onOpen == null
              ? openHomeGroupCSubject(context, subject)
              : onOpen!(subject),
        );
      },
    ),
  );
}

class HomeGroupCProgress extends StatelessWidget {
  const HomeGroupCProgress({super.key, this.snapshot, this.onOpen});

  final SyllabusProgressSnapshot? snapshot;
  final void Function(HomeGroupCSubject subject)? onOpen;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final subject in homeGroupCSubjects)
        Builder(builder: (context) {
          final ids = {subject.id, ...subject.courseSubject.pyqSubjectIds};
          final topics = snapshot?.topics.where((topic) => ids.contains(topic.subjectId)).toList();
          final fraction = topics == null || topics.isEmpty
              ? null
              : topics.where((topic) => topic.isCompleted).length / topics.length;
          return InkWell(
            key: ValueKey('home-progress-${subject.id}'),
            onTap: () => onOpen == null
                ? openHomeGroupCSubject(context, subject)
                : onOpen!(subject),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(child: CourseText(subject.marathi, english: subject.english)),
                const SizedBox(width: 12),
                if (fraction == null)
                  const Text('—', style: TextStyle(color: AppColors.textSecondary))
                else
                  SizedBox(
                    width: 88,
                    child: LinearProgressIndicator(
                      value: fraction,
                      minHeight: 6,
                      backgroundColor: AppColors.navy.withValues(alpha: 0.08),
                      color: AppColors.orange,
                    ),
                  ),
              ]),
            ),
          );
        }),
    ],
  );
}

class UpcomingBatchesBanner extends StatelessWidget {
  const UpcomingBatchesBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('home-upcoming-batches'),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.navy,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.gold.withValues(alpha: 0.65)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text('COMING SOON', style: TextStyle(
            color: AppColors.gold, fontSize: 10, fontWeight: FontWeight.w700,
          )),
        ),
        const SizedBox(height: 8),
        const Text('Upcoming Batches — Coming Soon',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('MPSC Combine Group B & Rajyaseva 2027 batches launching soon.',
          style: TextStyle(color: Colors.white70)),
      ],
    ),
  );
}

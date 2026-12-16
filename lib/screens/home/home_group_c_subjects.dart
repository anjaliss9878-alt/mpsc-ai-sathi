import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/crash_course/group_c_crash_course_screen.dart';
import 'package:mpsc_combine_ai/services/crash_course_repository.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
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

class UpcomingCourse {
  const UpcomingCourse(this.id, this.marathi, this.english, this.icon);

  final String id;
  final String marathi;
  final String english;
  final IconData icon;
}

const upcomingCourses = <UpcomingCourse>[
  UpcomingCourse('group-c-mains', 'एमपीएससी गट क मुख्य', 'MPSC Group C Mains', Icons.edit_note_rounded),
  UpcomingCourse('group-b', 'एमपीएससी गट ब पूर्व व मुख्य', 'MPSC Group B Pre & Mains', Icons.menu_book_rounded),
  UpcomingCourse('rajyaseva', 'एमपीएससी राज्यसेवा', 'MPSC Rajyaseva', Icons.account_balance_rounded),
  UpcomingCourse('banking', 'बँकिंग', 'Banking', Icons.account_balance_wallet_rounded),
  UpcomingCourse('ssc', 'एसएससी', 'SSC', Icons.school_rounded),
];

const _comingSoonMessage = 'Coming Soon! We will notify you as soon as this batch launches.';
const _comingSoonMessageMr = 'लवकरच येत आहे! हा बॅच सुरू होताच आम्ही तुम्हाला कळवू.';

void showUpcomingCourseComingSoon(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(courseLanguageController.isEnglish ? _comingSoonMessage : _comingSoonMessageMr),
  ));
}

/// Home "Upcoming Courses" strip. Cards are never routed to an empty course
/// screen; tapping one only shows the Coming Soon message.
class UpcomingBatchesBanner extends StatelessWidget {
  const UpcomingBatchesBanner({super.key, this.horizontalPadding = 0});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('home-upcoming-batches'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: const CourseText(
          'आगामी कोर्सेस',
          english: 'Upcoming Courses',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      SizedBox(
        height: 132,
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(horizontalPadding, 12, horizontalPadding, 0),
          scrollDirection: Axis.horizontal,
          itemCount: upcomingCourses.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final course = upcomingCourses[index];
            return SizedBox(
              width: 168,
              child: Material(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('home-upcoming-${course.id}'),
                  onTap: () => showUpcomingCourseComingSoon(context),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.65)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(course.icon, color: Colors.white, size: 22),
                        const SizedBox(height: 8),
                        Expanded(
                          child: CourseText(
                            course.marathi,
                            english: course.english,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const CourseText(
                            'लवकरच',
                            english: 'Coming Soon',
                            style: TextStyle(
                              color: AppColors.gold,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

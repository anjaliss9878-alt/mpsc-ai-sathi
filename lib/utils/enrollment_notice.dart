import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';
import 'package:mpsc_combine_ai/widgets/mission_enroll/mission_enroll.dart';
import 'package:mpsc_combine_ai/widgets/play_course_offer.dart';

const kEnrollmentOpensLabel = 'Join today and start from Day 1';
const kEnrollmentOpensLabelMr =
    'आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा';
const kEnrollmentOpensMessage = 'Join today and start from Day 1.';
const kEnrollmentOpensMessageMr =
    'आजच जॉईन करा आणि पहिल्या दिवसापासून तयारी सुरू करा.';

/// Replaces the former "View ₹99 Mission" button label.
const kViewMissionLabel = '30-Day MPSC Group C Crash Course';
const kViewMissionLabelMr = '30 दिवसांचा MPSC Group C क्रॅश कोर्स';

class ViewMissionLabel extends StatelessWidget {
  const ViewMissionLabel({super.key});

  @override
  Widget build(BuildContext context) =>
      const CourseText(kViewMissionLabelMr, english: kViewMissionLabel);
}

void showEnrollmentOpensNotice(
  BuildContext context, {
  String? marathiMessage,
  String? englishMessage,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: AppColors.navy,
      content: Text(
        courseLanguageController.isEnglish
            ? englishMessage ?? kEnrollmentOpensMessage
            : marathiMessage ??
                  '$kEnrollmentOpensMessageMr\n$kEnrollmentOpensMessage',
        style: const TextStyle(color: Colors.white),
      ),
    ),
  );
}

void showEnrollmentOffer(BuildContext context, {VoidCallback? onVerified}) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: kIsWeb
          ? const MissionWebOffer()
          : PlayCourseOffer(onVerified: onVerified),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const CourseText('बंद करा', english: 'Close'),
        ),
      ],
    ),
  );
}

class EnrollmentOpensButton extends StatelessWidget {
  const EnrollmentOpensButton({super.key, this.expanded = false});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: () => showEnrollmentOffer(context),
      icon: const Icon(Icons.event_available_rounded),
      label: const CourseText(
        kEnrollmentOpensLabelMr,
        english: kEnrollmentOpensLabel,
      ),
    );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

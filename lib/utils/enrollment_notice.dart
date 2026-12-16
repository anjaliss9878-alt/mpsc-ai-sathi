import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/services/course_language_controller.dart';
import 'package:mpsc_combine_ai/utils/course_labels.dart';

/// Paid enrollment is not live for the first release: every paid trigger shows
/// this notice instead of a checkout. Remove once the payment gateway ships.
const kEnrollmentOpensLabel = 'Enrollment Opens 22 Dec';
const kEnrollmentOpensLabelMr = 'नोंदणी २२ डिसेंबरपासून सुरू';
const kEnrollmentOpensMessage =
    'Enrollment opens on 22 December! Batch starts 23 Dec.';
const kEnrollmentOpensMessageMr =
    'नोंदणी २२ डिसेंबरपासून सुरू होत आहे! बॅच २३ डिसेंबरपासून सुरू.';

/// Replaces the former "View ₹99 Mission" button label.
const kViewMissionLabel = 'View Mission 24 Jan · Starts 23 Dec';
const kViewMissionLabelMr = 'मिशन २४ जाने पहा · २३ डिसेंबरपासून सुरू';

class ViewMissionLabel extends StatelessWidget {
  const ViewMissionLabel({super.key});

  @override
  Widget build(BuildContext context) =>
      const CourseText(kViewMissionLabelMr, english: kViewMissionLabel);
}

void showEnrollmentOpensNotice(BuildContext context) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        courseLanguageController.isEnglish
            ? kEnrollmentOpensMessage
            : '$kEnrollmentOpensMessageMr\n$kEnrollmentOpensMessage',
      ),
    ),
  );
}

/// Replaces "Buy Now" / "Enroll Now" buttons; tapping shows the notice.
class EnrollmentOpensButton extends StatelessWidget {
  const EnrollmentOpensButton({super.key, this.expanded = false});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: () => showEnrollmentOpensNotice(context),
      icon: const Icon(Icons.event_available_rounded),
      label: const CourseText(
        kEnrollmentOpensLabelMr,
        english: kEnrollmentOpensLabel,
      ),
    );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

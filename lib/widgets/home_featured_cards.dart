import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/screens/revision/group_c_revision_course_screen.dart';
import 'package:mpsc_combine_ai/widgets/free_pyq_batch_home_card.dart';

class HomeFeaturedCards extends StatelessWidget {
  const HomeFeaturedCards({super.key, this.uid});

  final String? uid;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final courseCard = GroupCRevisionCourseHeroCard(uid: uid);
      final pyqCard = const FreePyqBatchHomeCard();
      if (constraints.maxWidth < 640) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [courseCard, const SizedBox(height: 12), pyqCard],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: courseCard),
          const SizedBox(width: 10),
          Expanded(child: pyqCard),
        ],
      );
    },
  );
}

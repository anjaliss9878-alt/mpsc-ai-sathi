import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
void showLessonTranscript(BuildContext context, GeneratedLesson lesson) {
  final script = lesson.script.where((s) => s.trim().isNotEmpty).toList();
  final narration = lesson.slides
      .map((s) => s.narration)
      .where((s) => s.trim().isNotEmpty)
      .toList();
  final lines = script.isNotEmpty
      ? script
      : narration.isNotEmpty
      ? narration
      : [
          if (lesson.summary.trim().isNotEmpty) lesson.summary,
          ...lesson.notes.where((s) => s.trim().isNotEmpty),
        ];
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          const Text(
            'व्याख्यान Transcript',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 12),
          if (lines.isEmpty) const Text('या धड्यासाठी मजकूर उपलब्ध नाही.'),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(line, style: const TextStyle(height: 1.45)),
            ),
        ],
      );
    },
  );
}

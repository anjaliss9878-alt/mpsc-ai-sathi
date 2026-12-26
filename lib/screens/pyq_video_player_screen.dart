import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/models/video_item.dart'
    show youtubeThumbnailFor;
import 'package:mpsc_combine_ai/services/link_launcher.dart';
import 'package:mpsc_combine_ai/widgets/lesson_video_player.dart';

class PyqVideoPlayerScreen extends StatelessWidget {
  const PyqVideoPlayerScreen({super.key, required this.video, this.openVideo});

  final PyqVideoItem video;
  final Future<void> Function(BuildContext context, String url)? openVideo;

  @override
  Widget build(BuildContext context) {
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            video.subject,
            if (video.year != null) '${video.year}',
            if (video.topic.isNotEmpty) video.topic,
          ].join(' · '),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (video.description.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(video.description),
        ],
      ],
    );

    return Scaffold(
      appBar: AppBar(title: Text(video.title)),
      body: kIsWeb
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, constraints) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, playerConstraints) => Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: playerConstraints.maxWidth,
                              child: LessonVideoPlayer(
                                source: video.videoUrl,
                                progressId: 'pyq-video-${video.id}',
                                title: video.title,
                                subjectTitle: video.subject,
                                thumbnailUrl:
                                    youtubeThumbnailFor(video.videoUrl) ?? '',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight / 4,
                      ),
                      child: SingleChildScrollView(child: details),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  key: const ValueKey('open-pyq-youtube'),
                  onPressed: () =>
                      (openVideo ?? openExternalLink)(context, video.videoUrl),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Watch on YouTube'),
                ),
                const SizedBox(height: 16),
                details,
              ],
            ),
    );
  }
}

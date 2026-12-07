import 'package:mpsc_combine_ai/services/ai_teacher_system/speakable_marathi.dart';
import 'package:mpsc_combine_ai/utils/json_list.dart';

/// One teaching slide in the classroom video pipeline.
class ClassroomSlide {
  const ClassroomSlide({
    required this.heading,
    required this.points,
    required this.spoken,
    this.durationSeconds,
  });

  final String heading;
  final List<String> points;
  final String spoken;
  /// Shared audio-timeline hold for this slide, when the client already
  /// generated TTS. Null → derive from spoken length.
  final double? durationSeconds;

  factory ClassroomSlide.fromMap(Map<String, dynamic> map) {
    final spoken = speakableMarathi(
      (map['spoken'] as String?) ??
          (map['narration'] as String?) ??
          '',
    );
    final heading = cleanBoardText(
      (map['heading'] as String?) ?? (map['title'] as String?) ?? '',
    );
    final points = asStringList(map['points'] ?? map['bullets'])
        .map(cleanBoardText)
        .where((s) => s.isNotEmpty)
        .take(5)
        .toList();
    final raw = map['durationSeconds'] ?? map['duration'];
    final seconds = raw is num ? raw.toDouble() : double.tryParse('$raw');
    return ClassroomSlide(
      heading: heading,
      points: points,
      spoken: spoken,
      durationSeconds: seconds != null && seconds > 0 ? seconds : null,
    );
  }
}

/// Topic-grounded Marathi lecture: one narration + 8–12 slides.
class ClassroomLecture {
  const ClassroomLecture({
    required this.title,
    required this.narration,
    required this.slides,
  });

  final String title;
  final String narration;
  final List<ClassroomSlide> slides;

  factory ClassroomLecture.fromMap(Map<String, dynamic> map) {
    var slides = asMapList(map['slides']).map(ClassroomSlide.fromMap).toList();
    slides = slides
        .where((s) => s.heading.isNotEmpty || s.spoken.isNotEmpty)
        .toList();
    if (slides.length > 12) {
      slides = slides.sublist(0, 12);
    }

    final fromSlides = speakableMarathi(
      slides.map((s) => s.spoken).where((s) => s.isNotEmpty).join(' '),
    );
    final top = speakableMarathi((map['narration'] as String?) ?? '');
    final narration = fromSlides.isNotEmpty ? fromSlides : top;
    final title = cleanBoardText(
      (map['title'] as String?) ?? (map['topic'] as String?) ?? '',
    );

    return ClassroomLecture(
      title: title,
      narration: narration,
      slides: slides,
    );
  }

  /// Character-weighted slide durations that sum to [total].
  ///
  /// When every slide carries [ClassroomSlide.durationSeconds] from the
  /// generated TTS timeline, those holds are used (rescaled to [total]).
  List<Duration> slideDurations(Duration total) {
    if (slides.isEmpty) return const [];
    final ms = total.inMilliseconds;
    if (ms <= 0) throw ArgumentError.value(total, 'total', 'Must be positive');
    final hasExplicit = slides.every((slide) =>
        slide.durationSeconds != null &&
        slide.durationSeconds!.isFinite &&
        slide.durationSeconds! > 0);
    final weights = hasExplicit
        ? [for (final slide in slides) slide.durationSeconds!]
        : [
      for (final s in slides)
        (s.spoken.trim().isEmpty
                ? s.heading.length.clamp(1, 80)
                : s.spoken.length)
            .toDouble(),
    ];
    final sum = weights.fold<double>(0, (a, b) => a + b);
    final out = <Duration>[];
    var cumulative = 0.0;
    var previous = 0;
    for (var i = 0; i < slides.length; i++) {
      cumulative += weights[i];
      final end = i == slides.length - 1 ? ms : (ms * cumulative / sum).round();
      out.add(Duration(milliseconds: end - previous));
      previous = end;
    }
    return out;
  }
}

String stripJsonFences(String text) {
  var result = text.trim();
  if (result.startsWith('```')) {
    result = result.substring(3);
    final langBreak = result.indexOf('\n');
    if (langBreak != -1 && langBreak < 12) {
      result = result.substring(langBreak + 1);
    }
  }
  if (result.endsWith('```')) {
    result = result.substring(0, result.length - 3);
  }
  final start = result.indexOf('{');
  final end = result.lastIndexOf('}');
  if (start >= 0 && end > start) {
    result = result.substring(start, end + 1);
  }
  return result.trim();
}

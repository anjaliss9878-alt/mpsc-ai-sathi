import 'dart:convert';
import 'dart:io';

Future<Duration> probeNarrationDuration(String ffprobe, String path) async {
  final result = await Process.run(ffprobe, [
    '-v', 'error', '-show_entries', 'format=duration',
    '-of', 'default=noprint_wrappers=1:nokey=1', path,
  ]);
  final seconds = double.tryParse('${result.stdout}'.trim());
  if (result.exitCode != 0 ||
      seconds == null ||
      !seconds.isFinite ||
      seconds <= 0) {
    throw StateError('Could not measure narration duration: ${result.stderr}');
  }
  return Duration(microseconds: (seconds * 1000000).round());
}

Future<void> verifyClassroomVideoTracks(
  String ffprobe,
  String path,
  Duration expected,
) async {
  final result = await Process.run(ffprobe, [
    '-v', 'error', '-show_entries', 'stream=codec_type,duration',
    '-of', 'json', path,
  ]);
  if (result.exitCode != 0) {
    throw StateError('Could not inspect rendered video: ${result.stderr}');
  }
  final decoded = jsonDecode('${result.stdout}');
  if (decoded is! Map || decoded['streams'] is! List) {
    throw StateError('Rendered video has no track information');
  }
  final minimum = expected.inMicroseconds / 1000000 - 0.2;
  final valid = <String>{};
  for (final stream in decoded['streams'] as List) {
    if (stream is! Map) continue;
    final duration = double.tryParse('${stream['duration'] ?? ''}');
    if (duration != null && duration.isFinite && duration > 0 && duration >= minimum) {
      valid.add('${stream['codec_type']}');
    }
  }
  if (!valid.contains('video') || !valid.contains('audio')) {
    throw StateError('Rendered tracks are missing or shorter than narration');
  }
}

/// Muxes timed stills with the complete narration using a bounded audio timeline.
Future<void> muxClassroomVideo({
  required String ffmpeg,
  required String workDir,
  required List<({String path, double seconds})> slides,
  required String audioPath,
  required Duration audioDuration,
  required String outputPath,
}) async {
  if (slides.isEmpty || audioDuration <= Duration.zero) {
    throw ArgumentError('Slides and a positive audio duration are required');
  }
  if (!await File(audioPath).exists() || await File(audioPath).length() < 400) {
    throw StateError('Generated audio missing for FFmpeg mux');
  }

  String ff(String path) => File(path).absolute.path.replaceAll(r'\', '/');
  String quote(String path) => ff(path).replaceAll("'", r"'\''");
  final listPath = '$workDir${Platform.pathSeparator}slides_concat.txt';
  final sink = File(listPath).openWrite();
  for (final slide in slides) {
    if (!slide.seconds.isFinite || slide.seconds < 0) {
      await sink.close();
      throw ArgumentError('Invalid slide duration');
    }
    sink.writeln("file '${quote(slide.path)}'");
    sink.writeln('duration ${slide.seconds.toStringAsFixed(3)}');
  }
  sink.writeln("file '${quote(slides.last.path)}'");
  await sink.close();

  final args = [
    '-y', '-nostdin', '-loglevel', 'error',
    '-f', 'concat', '-safe', '0', '-i', ff(listPath),
    '-i', ff(audioPath),
    '-vf', 'fps=30,format=yuv420p,tpad=stop_mode=clone:stop=-1',
    '-map', '0:v:0', '-map', '1:a:0',
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '22',
    '-c:a', 'aac', '-b:a', '128k',
    '-t', (audioDuration.inMicroseconds / 1000000).toStringAsFixed(6),
    '-movflags', '+faststart', ff(outputPath),
  ];
  final result = await Process.run(ffmpeg, args, workingDirectory: workDir);
  final out = File(outputPath);
  if (result.exitCode != 0 || !await out.exists() || await out.length() < 8000) {
    throw StateError('FFmpeg failed (code ${result.exitCode}): ${result.stderr}');
  }
}

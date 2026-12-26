import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
import '../tts_io_stub.dart' if (dart.library.io) '../tts_io_impl.dart' as tts_io;

/// Cached completed AI video lesson for fast replay (any dynamic topic).
class CachedVideoLesson {
  const CachedVideoLesson({
    required this.topic,
    required this.lesson,
    this.videoPath,
    this.videoMimeType = 'video/mp4',
    this.hasRenderedVideo = false,
  });

  final String topic;
  final GeneratedLesson lesson;
  final String? videoPath;
  final String videoMimeType;
  final bool hasRenderedVideo;
}

/// Stores Gemini lesson JSON + completed MP4 under the current account.
///
/// Cache hit = faster playback. Cache miss / force = fresh Gemini generation.
class VideoLessonCacheService {
  VideoLessonCacheService({@visibleForTesting String? Function()? currentUid})
      : _currentUidOverride = currentUid;

  final String? Function()? _currentUidOverride;
  final Map<String, CachedVideoLesson> _memory = {};

  String? get currentUid {
    try {
      return _currentUidOverride != null
          ? _currentUidOverride()
          : FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  String keyForTopic(String topic) {
    final material = 'dynvideo|${topic.trim().toLowerCase()}';
    return sha256.convert(utf8.encode(material)).toString().substring(0, 32);
  }

  String _ownerKey(String uid, String topic) => sha256
      .convert(utf8.encode(jsonEncode([uid, keyForTopic(topic)])))
      .toString();

  bool _isCurrent(String uid) => uid.isNotEmpty && currentUid == uid;

  Future<CachedVideoLesson?> read(String topic, {String? expectedUid}) async {
    final uid = expectedUid ?? currentUid;
    if (uid == null || !_isCurrent(uid)) return null;
    final key = _ownerKey(uid, topic);
    final mem = _memory[key];
    if (mem != null && mem.lesson.slides.length >= 8) {
      // Re-validate video file on IO when present.
      if (mem.hasRenderedVideo && mem.videoPath != null && !kIsWeb) {
        final ok = await tts_io.cacheFileExists(mem.videoPath!);
        if (!_isCurrent(uid)) return null;
        if (!ok) {
          return CachedVideoLesson(
            topic: mem.topic,
            lesson: mem.lesson,
            hasRenderedVideo: false,
          );
        }
      }
      return mem;
    }

    if (kIsWeb) return null;
    try {
      final file = await tts_io.readTtsCacheFile('videolesson_$key', ext: 'json');
      if (!_isCurrent(uid) || file == null) return null;
      final map = jsonDecode(utf8.decode(file.bytes)) as Map<String, dynamic>;
      final lessonMap = Map<String, dynamic>.from(map['lesson'] as Map);
      final lesson = GeneratedLesson.fromMap(lessonMap, lessonMap['id'] as String? ?? key);
      if (lesson.slides.length < 8) return null;
      final video = await tts_io.readTtsCacheFile('lessonvideo_$key', ext: 'mp4');
      if (!_isCurrent(uid)) return null;
      final path = video != null && video.bytes.length > 10000 ? video.path : null;
      final cached = CachedVideoLesson(
        topic: topic.trim(),
        lesson: lesson,
        videoPath: path,
        videoMimeType: map['mimeType'] as String? ?? 'video/mp4',
        hasRenderedVideo: path != null,
      );
      _memory[key] = cached;
      return cached;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeLesson(String topic, GeneratedLesson lesson, {String? expectedUid}) async {
    final uid = expectedUid ?? currentUid;
    if (uid == null || !_isCurrent(uid)) return;
    final key = _ownerKey(uid, topic);
    final prev = _memory[key];
    final cached = CachedVideoLesson(
      topic: topic.trim(),
      lesson: lesson,
      videoPath: prev?.videoPath,
      videoMimeType: prev?.videoMimeType ?? 'video/mp4',
      hasRenderedVideo: prev?.hasRenderedVideo ?? false,
    );
    if (!kIsWeb) {
      try {
        await tts_io.writeTtsCacheFile(
          'videolesson_$key',
          utf8.encode(jsonEncode({
            'lesson': {...lesson.toMap(), 'id': lesson.id.isNotEmpty ? lesson.id : key},
            'mimeType': cached.videoMimeType,
          })),
          ext: 'json',
        );
      } catch (_) {}
    }
    if (_isCurrent(uid)) _memory[key] = cached;
  }

  Future<void> writeVideo({
    required String topic,
    required GeneratedLesson lesson,
    required String videoPath,
    String mimeType = 'video/mp4',
    String? expectedUid,
  }) async {
    final uid = expectedUid ?? currentUid;
    if (uid == null || !_isCurrent(uid)) return;
    final key = _ownerKey(uid, topic);
    await writeLesson(topic, lesson, expectedUid: uid);
    if (!_isCurrent(uid) || kIsWeb) return;

    try {
      final bytes = await tts_io.readFileBytes(videoPath);
      if (!_isCurrent(uid) || bytes == null || bytes.length <= 10000) return;
      final path = await tts_io.writeTtsCacheFile('lessonvideo_$key', bytes, ext: 'mp4');
      if (!_isCurrent(uid) || path == null) return;
      await tts_io.writeTtsCacheFile(
        'videolesson_$key',
        utf8.encode(jsonEncode({
          'lesson': {...lesson.toMap(), 'id': lesson.id.isNotEmpty ? lesson.id : key},
          'mimeType': mimeType,
        })),
        ext: 'json',
      );
      if (_isCurrent(uid)) {
        _memory[key] = CachedVideoLesson(
          topic: topic.trim(),
          lesson: lesson,
          videoPath: path,
          videoMimeType: mimeType,
          hasRenderedVideo: true,
        );
      }
    } catch (_) {
      debugPrint('VideoLessonCacheService writeVideo skipped');
    }
  }
}

final VideoLessonCacheService videoLessonCacheService = VideoLessonCacheService();

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:mpsc_combine_ai/models/ai_lesson.dart';
import 'package:mpsc_combine_ai/rag/rag_domain.dart';
import 'package:mpsc_combine_ai/rag/rag_source_filter.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/ai_chapter_debug.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/ai_lesson_repository.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/full_lesson_narration.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/generated_lesson.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lecture_lesson_sanitizer.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lesson_cache_service.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/lesson_generation_service.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/media_bytes_cache.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/subject_teacher.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_generation_pipeline.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_rag_context.dart';
import 'package:mpsc_combine_ai/services/auth_service.dart';
import 'package:mpsc_combine_ai/services/ai_tts_service.dart';
import 'package:mpsc_combine_ai/services/rag_retrieval_service.dart';

/// Production AI learning pack: video lecture + notes + MCQs + PYQs + revision.
class AiLearningPack {
  const AiLearningPack({
    required this.lesson,
    required this.subject,
    this.audio,
    this.fromCache = false,
  });

  final GeneratedLesson lesson;
  final MpscTeachingSubject subject;
  final LessonAudioBundle? audio;
  final bool fromCache;

  bool get hasAudio => audio != null && audio!.bytes.isNotEmpty;
}

/// Topic → subject teacher → Gemini lesson → cleaned script → Gemini TTS.
///
/// No PDF upload. No student-visible backend stages. Cached lessons replay
/// instantly. MP4 ffmpeg is never on the student wait path.
class AiLearningEngine {
  AiLearningEngine({
    VideoGenerationPipeline? pipeline,
    LessonGenerationService? generation,
    FullLessonNarrationService? narration,
    LessonCacheService? cache,
    AiLessonRepository? lessons,
    this._rag,
  }) : _generation = generation ?? lessonGenerationService,
       _narration = narration ?? fullLessonNarrationService,
       _cache = cache ?? lessonCacheService,
       _lessons = lessons ?? aiLessonRepository {
    // Named [pipeline] stays in the public constructor for call-site /
    // test compatibility. Video orchestration uses dedicated render services.
    assert(() {
      pipeline;
      return true;
    }());
  }

  final LessonGenerationService _generation;
  final FullLessonNarrationService _narration;
  final LessonCacheService _cache;
  final AiLessonRepository _lessons;
  final RagRetrievalService? _rag;

  static const int targetMcqCount = 20;
  static const int targetPyqCount = 10;

  String cacheKeyFor({
    required String topic,
    String chapterId = '',
    String subjectId = '',
  }) {
    return _cache.keyFor(
      question: topic,
      chapterId: chapterId,
      subjectId: subjectId,
    );
  }

  Future<GeneratedLesson> buildLesson({
    required String topic,
    String? subjectContext,
    String chapterId = '',
    String subjectId = '',
    bool forceRegenerate = false,
    MpscTeachingSubject? teachingSubject,
  }) async {
    final trimmed = topic.trim();
    if (trimmed.isEmpty) {
      throw const LessonGenerationException(
        'कृपया विषय लिहा. (Please enter a topic.)',
      );
    }

    final detected =
        teachingSubject ??
        detectMpscTeachingSubject(trimmed, hint: subjectContext);
    aiChapterLog('topic_received', {
      'topic': trimmed,
      'detected_subject': detected.nameEn,
    });

    final key = cacheKeyFor(
      topic: trimmed,
      chapterId: chapterId,
      subjectId: subjectId.isNotEmpty ? subjectId : detected.id,
    );
    final uid = authService.currentUser?.uid;
    final context = uid == null || uid.isEmpty
        ? <Map<String, dynamic>>[]
        : videoRagContext(
            await (_rag ?? ragRetrievalService).retrieve(
              query: trimmed,
              filter: RagSourceFilter(
                subjectId: subjectId,
                chapterId: chapterId,
                scope: subjectId.isNotEmpty || chapterId.isNotEmpty
                    ? RagSourceScope.subjectChapter
                    : RagSourceScope.allPublished,
                domains: const [RagDomain.notes, RagDomain.syllabus],
                topK: 4,
              ),
            ),
          );

    // Topic-only cached lessons cannot establish which PDF excerpts they used.
    if (!forceRegenerate && context.isEmpty) {
      final cached = await _cache.read(key);
      if (cached != null &&
          _hasDisplayableChapter(cached) &&
          !isPlaceholderLesson(cached, topic: trimmed)) {
        aiChapterLog('cache_hit_local', {'title': cached.topicName});
        return ensureClassroomVideoScenes(
          _withIds(cached, chapterId: chapterId, subjectId: subjectId),
        );
      }
      if (uid != null) {
        try {
          final remote = await _lessons.get(
            _lessons.docIdFor(uid: uid, topic: trimmed),
          );
          if (remote != null &&
              remote.isReady &&
              remote.lesson != null &&
              _hasDisplayableChapter(remote.lesson!) &&
              !isPlaceholderLesson(remote.lesson!, topic: trimmed)) {
            final lesson = _withIds(
              remote.lesson!,
              chapterId: chapterId.isNotEmpty ? chapterId : remote.chapterId,
              subjectId: subjectId.isNotEmpty ? subjectId : remote.subjectId,
            );
            unawaited(_cache.write(key, lesson));
            aiChapterLog('cache_hit_firestore', {'title': lesson.topicName});
            return ensureClassroomVideoScenes(lesson);
          }
        } catch (e) {
          aiChapterLog('firestore_cache_skip', {'error': '$e'});
        }
      }
    }

    aiChapterLog('gemini_generate_start', {
      'topic': trimmed,
      'subject': detected.nameEn,
    });
    final generated = await _generation.generateLesson(
      question: trimmed,
      subjectContext: subjectContext ?? detected.displayName,
      teachingSubject: detected,
      ragContext: context,
    );
    final lesson = ensureClassroomVideoScenes(
      _withIds(generated, chapterId: chapterId, subjectId: subjectId),
    );
    _logChapter(lesson);
    try {
      await _cache.write(key, lesson);
    } catch (e) {
      aiChapterLog('local_cache_write_fail', {'error': '$e'});
    }
    unawaited(_persistLesson(lesson, trimmed));
    return lesson;
  }

  bool _hasDisplayableChapter(GeneratedLesson lesson) {
    return lesson.slides.isNotEmpty ||
        lesson.notes.isNotEmpty ||
        lesson.summary.trim().isNotEmpty ||
        lesson.premium.introduction.trim().isNotEmpty;
  }

  void _logChapter(GeneratedLesson lesson) {
    aiChapterLog('chapter_object', {
      'title': lesson.topicName,
      'subject': lesson.subjectName,
      'sections': lesson.slides.length,
      'notes':
          lesson.notes.isNotEmpty ||
          lesson.summary.trim().isNotEmpty ||
          lesson.premium.introduction.trim().isNotEmpty,
      'tricks': lesson.premium.memoryTricks.isNotEmpty,
      'revision': lesson.premium.quickRevision.trim().isNotEmpty,
      'mcqs': lesson.mcqs.length,
      'pyqs': lesson.pyqs.length,
    });
  }

  Future<LessonAudioBundle> narrate({
    required GeneratedLesson lesson,
    required String topic,
    MpscTeachingSubject? subject,
  }) async {
    final style =
        subject ?? detectMpscTeachingSubject(topic, hint: lesson.subjectName);
    final staged = ensureClassroomVideoScenes(lesson);
    final cues = _narration.lessonSpeakCues(staged);
    final scriptLines = [for (final cue in cues) cue.text];
    final slideIndices = [for (final cue in cues) cue.slideIndex];
    final script = _narration.buildLectureScript(scriptLines: scriptLines);
    if (script.trim().isEmpty) {
      throw const AiTtsException('Empty lesson script', statusCode: 400);
    }
    final audioKey = AiTtsService.cacheKey(
      text: script,
      voiceId: 'Kore',
      modelId: kGeminiTtsModel,
    );
    final cachedClip = AiTtsService.cachedAudio(audioKey);
    if (cachedClip != null && cachedClip.bytes.isNotEmpty) {
      return LessonAudioBundle(
        bytes: cachedClip.bytes,
        mimeType: cachedClip.mimeType,
        duration: cachedClip.duration,
        script: script,
        spans: cachedClip.hasAlignment
            ? beatSpansFromAlignment(
                texts: scriptLines,
                script: script,
                characters: cachedClip.characters,
                starts: cachedClip.charStartSeconds,
                ends: cachedClip.charEndSeconds,
                total: cachedClip.duration,
                slideIndices: slideIndices,
              )
            : beatSpansFor(
                texts: scriptLines.isNotEmpty ? scriptLines : [script],
                total: cachedClip.duration,
                slideIndices: slideIndices,
              ),
      );
    }
    final cachedBytes = mediaBytesCache.read(audioKey);
    if (cachedBytes != null && cachedBytes.isNotEmpty) {
      final duration =
          cachedClip?.duration ??
          Duration(milliseconds: (script.length * 72).clamp(8000, 240000));
      return LessonAudioBundle(
        bytes: cachedBytes,
        mimeType: 'audio/wav',
        duration: duration,
        script: script,
        spans: beatSpansFor(
          texts: scriptLines.isNotEmpty ? scriptLines : [script],
          total: duration,
          slideIndices: slideIndices,
        ),
      );
    }

    final audio = await _narration.synthesize(
      scriptLines: scriptLines,
      slideIndices: slideIndices,
      subject: style,
      topic: topic,
    );
    mediaBytesCache.write(audioKey, audio.bytes);
    return audio;
  }

  /// Interactive playback can use device speech when file synthesis fails.
  /// Render and upload callers still use [narrate] and require actual bytes.
  Future<LessonAudioBundle> narrateForPlayback({
    required GeneratedLesson lesson,
    required String topic,
    MpscTeachingSubject? subject,
    Duration? timeout,
  }) async {
    try {
      final pending = narrate(
        lesson: lesson,
        topic: topic,
        subject: subject,
      );
      final audio = await (timeout == null ? pending : pending.timeout(timeout));
      if (audio.bytes.isEmpty) {
        throw const AiTtsException('AI TTS returned empty audio');
      }
      return audio;
    } catch (e) {
      debugPrint(
        '[TTS] AI narration failed or timed out ($e); '
        'falling back to device speech.',
      );
      final cues = _narration.lessonSpeakCues(
        ensureClassroomVideoScenes(lesson),
      );
      final lines = [for (final cue in cues) cue.text];
      final script = _narration.buildLectureScript(scriptLines: lines);
      if (script.trim().isEmpty) {
        throw const AiTtsException('Empty lesson script', statusCode: 400);
      }
      final duration = Duration(
        milliseconds: (script.length / 14 * 1000).round().clamp(1200, 3600000),
      );
      return LessonAudioBundle(
        bytes: Uint8List(0),
        mimeType: '',
        duration: duration,
        script: script,
        spans: beatSpansFor(
          texts: lines,
          total: duration,
          slideIndices: [for (final cue in cues) cue.slideIndex],
        ),
        useDeviceSpeech: true,
      );
    }
  }

  Future<AiLearningPack> generatePack({
    required String topic,
    String? subjectContext,
    String chapterId = '',
    String subjectId = '',
    bool forceRegenerate = false,
    MpscTeachingSubject? teachingSubject,
  }) async {
    final lesson = await buildLesson(
      topic: topic,
      subjectContext: subjectContext,
      chapterId: chapterId,
      subjectId: subjectId,
      forceRegenerate: forceRegenerate,
      teachingSubject: teachingSubject,
    );
    final subject =
        teachingSubject ??
        detectMpscTeachingSubject(
          topic,
          hint: subjectContext ?? lesson.subjectName,
        );
    LessonAudioBundle? audio;
    audio = await narrate(lesson: lesson, topic: topic, subject: subject);
    return AiLearningPack(
      lesson: lesson,
      subject: subject,
      audio: audio,
      fromCache: false,
    );
  }

  GeneratedLesson _withIds(
    GeneratedLesson lesson, {
    required String chapterId,
    required String subjectId,
  }) {
    return lesson.copyWith(
      chapterId: chapterId.isNotEmpty ? chapterId : lesson.chapterId,
      subjectId: subjectId.isNotEmpty ? subjectId : lesson.subjectId,
    );
  }

  Future<void> _persistLesson(GeneratedLesson lesson, String topic) async {
    final uid = authService.currentUser?.uid;
    if (uid == null) {
      aiChapterLog('firestore_save', {
        'success': false,
        'error': 'not_signed_in',
      });
      return;
    }
    try {
      final id = await _lessons.enqueue(
        uid: uid,
        topic: topic,
        chapterId: lesson.chapterId,
        subjectId: lesson.subjectId,
        subjectTitle: lesson.subjectName,
      );
      await _lessons.updateProgress(
        id: id,
        status: AiLessonStatus.generating,
        stage: AiLessonStage.creatingScenes,
        progress: 35,
        friendlyMessage: 'Generating slides...',
        logMessage: 'Slides saved; waiting for audio and final video',
      );
      await _lessons.doc(id).set({
        'subject': lesson.subjectName,
        'userId': uid,
        'status': AiLessonStatus.generating.wire,
        'lesson': lesson.toMap(),
        'notes': lesson.notes,
        'memoryTricks': lesson.premium.memoryTricks,
        'revision': lesson.premium.quickRevision,
        'mcqs': lesson.mcqs.map((m) => m.toMap()).toList(),
        'pyqs': lesson.pyqs.map((p) => p.toMap()).toList(),
        'slides': lesson.slides.map((s) => s.toMap()).toList(),
        'script': lesson.script,
      }, SetOptions(merge: true));
      aiChapterLog('firestore_save', {'success': true, 'id': id});
    } catch (e) {
      aiChapterLog('firestore_save', {'success': false, 'error': '$e'});
    }
  }
}

final AiLearningEngine aiLearningEngine = AiLearningEngine();

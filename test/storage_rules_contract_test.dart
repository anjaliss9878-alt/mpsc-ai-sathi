import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/services/ai_teacher_system/video_storage_cache_service.dart';
import 'package:mpsc_combine_ai/services/storage_service.dart';

class _DeniedStorageService extends StorageService {
  @override
  Reference refFromStored(String stored) => throw StateError('denied');
}

class _FakeStorage extends Fake implements FirebaseStorage {
  _FakeStorage(this.reference);
  final _FakeReference reference;

  @override
  Reference ref([String? path]) => reference;
}

class _FakeReference extends Fake implements Reference {
  _FakeReference(this.download);
  final Future<Uint8List?> Function() download;
  String? path;

  @override
  Reference child(String path) {
    this.path = path;
    return this;
  }

  @override
  Future<Uint8List?> getData([int maxSize = 10485760]) => download();
}

void main() {
  test('denied Storage URLs never fall back to a stored token URL', () async {
    final service = _DeniedStorageService();
    await expectLater(
      service.resolveDownloadUrl('gs://example.invalid/paid.pdf'),
      throwsStateError,
    );
    expect(
      await service.resolveDownloadUrl('https://example.invalid/video'),
      'https://example.invalid/video',
    );
  });

  test('Storage rules keep notes/RAG admin-write and require sign-in', () {
    final rules = File('storage.rules').readAsStringSync();
    expect(rules, contains("match /{allPaths=**}"));
    expect(rules, contains('allow read, write: if false'));
    expect(rules, contains('match /notes/{fileName}'));
    expect(rules, contains('match /ragSources/{allPaths=**}'));
    expect(rules.contains('allow write: if isAdmin()'), isTrue);
    expect(rules, contains('match /ai_lessons/{lessonId}/{fileName}'));
    expect(rules, contains('match /videos/ai_lessons/{fileName}'));
    expect(rules, isNot(contains('allow read, write: if true')));
    expect(rules, contains('request.auth != null'));
  });

  test('video cache is owner-scoped and premium reads fail closed', () {
    final rules = File('storage.rules').readAsStringSync();
    expect(rules, contains('match /ai_videos/{uid}/{fileName}'));
    expect(rules, isNot(contains('match /ai_videos/{fileName}')));
    final cache = rules
        .split('match /ai_videos/{uid}/{fileName}')[1]
        .split('match /teachingSlides/')[0];
    expect(
      cache,
      contains('allow read: if isSignedIn() && request.auth.uid == uid;'),
    );
    expect(
      cache,
      contains('allow write: if isSignedIn() && request.auth.uid == uid'),
    );
    final premium = rules
        .split('function isPremiumStudent()')[1]
        .split('function isAdmin()')[0];
    expect(
      premium,
      contains("let entitlementId = request.auth.uid + '_mission-24-jan-99';"),
    );
    expect(premium, contains(r'documents/entitlements/$(entitlementId)'));
    expect(
      premium,
      contains(
        "documents/students/\$(request.auth.uid)/revisionCourses/mpsc_group_c_revision_40_day",
      ),
    );
    expect(premium, contains("data.get('uid', '') == request.auth.uid"));
    expect(premium, contains("data.get('batchId', '') == 'mission-24-jan-99'"));
    expect(premium, contains("data.get('unlocked', false) == true"));
    expect(premium, contains("data.get('startedAt', null) is string"));
    expect(
      RegExp(
        r"data\.get\('status', 'PAID'\) == 'PAID'",
      ).allMatches(premium).length,
      2,
    );
    expect(premium, isNot(contains('isPremium')));
    final videos = rules
        .split('match /videos/ai_lessons/{fileName}')[1]
        .split('match /thumbnails/')[0];
    expect(
      videos,
      contains(
        'allow read: if isSignedIn() && (isPremiumStudent() || isAdmin());',
      ),
    );
    expect(videos, contains('allow write: if isAdmin() ||'));
  });

  test('note objects require trusted free classification or entitlement', () {
    final rules = File('storage.rules').readAsStringSync();
    final notes = rules
        .split('match /notes/{fileName}')[1]
        .split('match /group_c_notes/')[0];
    expect(
      notes,
      contains(
        "resource.metadata.get('contentGroup', '') in ['group_b', 'other']",
      ),
    );
    expect(
      notes,
      contains("resource.metadata.get('contentGroup', '') == 'group_c'"),
    );
    expect(notes, contains("resource.metadata.get('access', '') == 'free'"));
    expect(notes, contains('|| isPremiumStudent()'));
    expect(notes, contains('allow write: if isAdmin();'));
    final groupC = rules
        .split('match /group_c_notes/')[1]
        .split('match /audio/')[0];
    expect(groupC, contains("resource.metadata.get('access', '') == 'free'"));
    expect(groupC, contains('|| isPremiumStudent()'));
    expect(groupC, contains('allow write: if isAdmin();'));
    expect(groupC, isNot(contains('allow read: if isSignedIn();')));
  });

  test('local video cache is isolated by account and ignores legacy keys', () {
    final cache = VideoStorageCacheService();
    final a = cache.localKeyForTopic('account-a', ' Topic ');
    expect(a, cache.localKeyForTopic('account-a', 'topic'));
    expect(a, isNot(cache.localKeyForTopic('account-b', 'topic')));
    expect(a, isNot('aivideo_${cache.keyForTopic('topic')}'));
  });

  test('remote cache requires a user and uses their own path', () async {
    String? uid;
    final ref = _FakeReference(() async => Uint8List(10001));
    final cache = VideoStorageCacheService(
      firebaseStorage: _FakeStorage(ref),
      currentUid: () => uid,
    );
    expect(await cache.read('topic'), isNull);
    expect(ref.path, isNull);
    uid = 'account-a';
    await cache.read('topic');
    expect(ref.path, 'ai_videos/account-a/${cache.keyForTopic('topic')}.mp4');
  });

  test('account switches discard an in-flight remote cache result', () async {
    var uid = 'account-a';
    final response = Completer<Uint8List?>();
    final ref = _FakeReference(() => response.future);
    final cache = VideoStorageCacheService(
      firebaseStorage: _FakeStorage(ref),
      currentUid: () => uid,
    );
    final result = cache.read('topic');
    uid = 'account-b';
    response.complete(Uint8List(10001));
    expect(await result, isNull);
  });

  test('cache errors do not log download URLs', () async {
    final messages = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    try {
      final ref = _FakeReference(
        () async => throw Exception('https://example.test/?token=secret'),
      );
      final cache = VideoStorageCacheService(
        firebaseStorage: _FakeStorage(ref),
        currentUid: () => 'account-a',
      );
      expect(await cache.read('topic'), isNull);
      expect(messages.join(), isNot(contains('token=secret')));
    } finally {
      debugPrint = original;
    }
  });
}

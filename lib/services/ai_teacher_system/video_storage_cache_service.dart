import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import '../tts_io_stub.dart' if (dart.library.io) '../tts_io_impl.dart' as tts_io;

/// Remote Firebase Storage cache entry for a rendered topic video.
class StoredVideoCacheEntry {
  const StoredVideoCacheEntry({
    required this.topic,
    this.downloadUrl,
    this.localPath,
    this.mimeType = 'video/mp4',
  });

  final String topic;
  final String? downloadUrl;
  final String? localPath;
  final String mimeType;
}

/// Module 5 — Cache rendered MP4s in Firebase Storage keyed by topic hash.
///
/// Best-effort: failures never break local playback. Works for ANY topic.
class VideoStorageCacheService {
  VideoStorageCacheService({
    FirebaseStorage? firebaseStorage,
    @visibleForTesting String? Function()? currentUid,
  })  : _firebaseStorageOverride = firebaseStorage,
        _currentUidOverride = currentUid;

  final FirebaseStorage? _firebaseStorageOverride;
  final String? Function()? _currentUidOverride;

  static const String folder = 'ai_videos';

  String keyForTopic(String topic) {
    final material = 'dynvideo|${topic.trim().toLowerCase()}';
    return sha256.convert(utf8.encode(material)).toString().substring(0, 32);
  }

  String _objectPath(String uid, String topic) =>
      '$folder/$uid/${keyForTopic(topic)}.mp4';

  @visibleForTesting
  String localKeyForTopic(String uid, String topic) =>
      'aivideo_${sha256.convert(utf8.encode(jsonEncode([uid, keyForTopic(topic)])))}';

  String? get _currentUid {
    try {
      return _currentUidOverride != null
          ? _currentUidOverride()
          : FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  FirebaseStorage? get _firebase {
    if (_firebaseStorageOverride != null) return _firebaseStorageOverride;
    try {
      final app = Firebase.app();
      final bucket = app.options.storageBucket;
      if (bucket == null || bucket.isEmpty) return null;
      final gs = bucket.startsWith('gs://') ? bucket : 'gs://$bucket';
      return FirebaseStorage.instanceFor(app: app, bucket: gs);
    } catch (_) {
      return null;
    }
  }

  /// Upload a local MP4 and return its Storage URI, not a bearer URL.
  Future<String?> uploadFile({
    required String topic,
    required String localPath,
    String mimeType = 'video/mp4',
  }) async {
    if (kIsWeb) return null;
    final trimmed = topic.trim();
    final uid = _currentUid;
    if (trimmed.isEmpty || localPath.trim().isEmpty || uid == null || uid.isEmpty) {
      return null;
    }
    final storage = _firebase;
    if (storage == null) return null;

    try {
      final bytes = await tts_io.readFileBytes(localPath);
      if (bytes == null || bytes.length < 10000 || _currentUid != uid) {
        return null;
      }

      final ref = storage.ref().child(_objectPath(uid, trimmed));
      await ref
          .putData(Uint8List.fromList(bytes), SettableMetadata(contentType: mimeType))
          .timeout(const Duration(seconds: 90));
      return _currentUid == uid ? 'gs://${storage.bucket}/${ref.fullPath}' : null;
    } catch (_) {
      debugPrint('[VideoStorageCache] upload skipped');
      return null;
    }
  }

  /// Read through the authenticated Storage SDK into a per-user local cache.
  Future<StoredVideoCacheEntry?> read(String topic) async {
    if (kIsWeb) return null;
    final trimmed = topic.trim();
    final uid = _currentUid;
    if (trimmed.isEmpty || uid == null || uid.isEmpty) return null;

    final storage = _firebase;
    if (storage == null) return null;

    try {
      final ref = storage.ref().child(_objectPath(uid, trimmed));
      final bytes = await ref.getData(120 * 1024 * 1024).timeout(
            const Duration(seconds: 90),
          );
      if (_currentUid != uid) return null;
      if (bytes == null || bytes.length < 10000) return null;
      final localPath = await _saveToLocalCache(
        topic: trimmed,
        bytes: bytes,
        uid: uid,
      );

      if (_currentUid != uid || localPath == null) return null;
      return StoredVideoCacheEntry(
        topic: trimmed,
        localPath: localPath,
        mimeType: 'video/mp4',
      );
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return null;
      debugPrint('[VideoStorageCache] read skipped: ${e.code}');
      return null;
    } catch (_) {
      debugPrint('[VideoStorageCache] read skipped');
      return null;
    }
  }

  Future<String?> _saveToLocalCache({
    required String topic,
    required Uint8List bytes,
    required String uid,
  }) async {
    try {
      final key = localKeyForTopic(uid, topic);
      final cached = await tts_io.readTtsCacheFile(key, ext: 'mp4');
      if (_currentUid != uid) return null;
      if (cached != null && cached.bytes.length > 10000) {
        return cached.path;
      }

      return await tts_io.writeTtsCacheFile(
        key,
        bytes,
        ext: 'mp4',
      );
    } catch (_) {
      debugPrint('[VideoStorageCache] download skipped');
      return null;
    }
  }
}

final VideoStorageCacheService videoStorageCacheService =
    VideoStorageCacheService();

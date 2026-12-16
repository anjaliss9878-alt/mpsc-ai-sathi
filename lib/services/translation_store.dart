import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';

/// Shared, permanent English translations for course content.
///
/// One document per content item (`translations/{sha256(itemId)}`) holding
/// `fields.{field} = {h: sha256(sourceText), en: englishText}`. A stored value
/// is only reused while the Marathi source hash still matches, so edited
/// content is translated again automatically.
abstract class TranslationStore {
  /// `{field: english}` for every [original] field with a matching stored hash.
  Future<Map<String, String>> load(String id, Map<String, String> original);

  /// Persists clean English [english] values for the matching [original] fields.
  Future<void> save(
    String id,
    Map<String, String> original,
    Map<String, String> english,
  );
}

String translationSourceHash(String text) =>
    sha256.convert(utf8.encode(text)).toString();

class FirestoreTranslationStore implements TranslationStore {
  FirestoreTranslationStore({this.firestore});

  static const collection = 'translations';
  static const _timeout = Duration(seconds: 6);

  final FirebaseFirestore? firestore;

  // Null when Firebase is not initialised (tests, tools): remote cache is then
  // simply skipped instead of failing the translation.
  DocumentReference<Map<String, dynamic>>? _doc(String id) {
    try {
      final db = firestore ?? (Firebase.apps.isEmpty ? null : FirebaseFirestore.instance);
      return db
          ?.collection(collection)
          .doc(sha256.convert(utf8.encode(id)).toString());
    } catch (error) {
      developer.log('Translation store unavailable', error: error);
      return null;
    }
  }

  @override
  Future<Map<String, String>> load(
    String id,
    Map<String, String> original,
  ) async {
    final doc = _doc(id);
    if (doc == null) return const {};
    try {
      final snapshot = await doc.get().timeout(_timeout);
      final stored = snapshot.data()?['fields'];
      if (stored is! Map) return const {};
      final result = <String, String>{};
      for (final entry in original.entries) {
        final item = stored[entry.key];
        if (item is Map &&
            item['h'] == translationSourceHash(entry.value) &&
            item['en'] is String &&
            (item['en'] as String).trim().isNotEmpty) {
          result[entry.key] = item['en'] as String;
        }
      }
      return result;
    } catch (error) {
      developer.log('Could not read stored translation', error: error);
      return const {};
    }
  }

  @override
  Future<void> save(
    String id,
    Map<String, String> original,
    Map<String, String> english,
  ) async {
    final doc = _doc(id);
    if (doc == null || english.isEmpty) return;
    try {
      await doc
          .set({
            'id': id,
            'fields': {
              for (final entry in english.entries)
                if (original.containsKey(entry.key))
                  entry.key: {
                    'h': translationSourceHash(original[entry.key]!),
                    'en': entry.value,
                  },
            },
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true))
          .timeout(_timeout);
    } catch (error) {
      developer.log('Could not store translation', error: error);
    }
  }
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reading_progress.dart';

class ProgressRepository {
  ProgressRepository(this._prefs);

  final SharedPreferences _prefs;

  static String _key(int bookId) => 'reading_progress_v2_$bookId';
  static String _legacyKey(int bookId) => 'reading_progress_v1_$bookId';

  ReadingProgress? get(int bookId) =>
      _read(_key(bookId)) ?? _read(_legacyKey(bookId));

  ReadingProgress? _read(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return ReadingProgress.tryFromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> save(int bookId, ReadingProgress progress) async {
    final saved = await _prefs.setString(
      _key(bookId),
      jsonEncode(progress.toJson()),
    );
    if (saved) await _prefs.remove(_legacyKey(bookId));
  }

  Future<void> clear(int bookId) async {
    await _prefs.remove(_key(bookId));
    await _prefs.remove(_legacyKey(bookId));
  }
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reading_progress.dart';

class ProgressRepository {
  ProgressRepository(this._prefs);

  final SharedPreferences _prefs;

  static String _key(int bookId) => 'reading_progress_v1_$bookId';

  ReadingProgress? get(int bookId) {
    final raw = _prefs.getString(_key(bookId));
    if (raw == null) return null;
    try {
      return ReadingProgress.tryFromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  Future<void> save(int bookId, ReadingProgress progress) {
    return _prefs.setString(_key(bookId), jsonEncode(progress.toJson()));
  }

  Future<void> clear(int bookId) => _prefs.remove(_key(bookId));
}

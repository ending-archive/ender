import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reading_progress.dart';

class ProgressRepository {
  ProgressRepository(this._prefs);

  final SharedPreferences _prefs;

  static String _key(int bookId) => 'reading_progress_$bookId';

  ReadingProgress? get(int bookId) => _read(_key(bookId));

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
    if (!saved) throw StateError('Could not save reading progress.');
  }
}

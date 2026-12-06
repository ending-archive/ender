import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/reader_settings.dart';

class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _key = 'reader_settings_v1';

  ReaderSettings load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return ReaderSettings.defaults;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ReaderSettings.fromJson(decoded);
      }
    } on FormatException {
      // Fall through to defaults.
    }
    return ReaderSettings.defaults;
  }

  Future<void> save(ReaderSettings settings) async {
    final saved = await _prefs.setString(_key, jsonEncode(settings.toJson()));
    if (!saved) throw StateError('Could not save reader settings.');
  }
}

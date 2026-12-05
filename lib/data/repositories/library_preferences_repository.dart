import 'package:shared_preferences/shared_preferences.dart';

class LibraryPreferencesRepository {
  LibraryPreferencesRepository(this._prefs);

  final SharedPreferences _prefs;

  static const String _sortOrderKey = 'library_sort_order_v1';

  String? loadSortOrder() => _prefs.getString(_sortOrderKey);

  Future<void> saveSortOrder(String sortOrder) async {
    final saved = await _prefs.setString(_sortOrderKey, sortOrder);
    if (!saved) throw StateError('Could not save library sort preference.');
  }
}

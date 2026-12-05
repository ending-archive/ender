import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/repositories/book_file_service.dart';
import '../data/repositories/book_repository.dart';
import '../data/repositories/library_preferences_repository.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../presentation/reader/settings_controller.dart';

/// Simple, explicit composition root. Created once in `main()` and passed down
/// through constructors, which keeps every class easy to test and replace.
class AppDependencies {
  AppDependencies._({
    required this.books,
    required this.files,
    required this.libraryPreferences,
    required this.progress,
    required this.settings,
  });

  final BookRepository books;
  final BookFileService files;
  final LibraryPreferencesRepository libraryPreferences;
  final ProgressRepository progress;
  final SettingsController settings;

  static Future<AppDependencies> create() async {
    final prefs = await SharedPreferences.getInstance();
    final client = http.Client();

    return AppDependencies._(
      books: BookRepository(client: client, prefs: prefs),
      files: BookFileService(client: client),
      libraryPreferences: LibraryPreferencesRepository(prefs),
      progress: ProgressRepository(prefs),
      settings: SettingsController(SettingsRepository(prefs)),
    );
  }
}

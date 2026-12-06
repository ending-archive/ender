import 'dart:io';

import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../data/repositories/book_file_service.dart';
import '../data/repositories/book_repository.dart';
import '../data/repositories/library_preferences_repository.dart';
import '../data/repositories/parsed_book_cache.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../presentation/reader/settings_controller.dart';

class AppDependencies {
  AppDependencies._({
    required this.books,
    required this.files,
    required this.libraryPreferences,
    required this.parsedCache,
    required this.progress,
    required this.settings,
  });

  final BookRepository books;
  final BookFileService files;
  final LibraryPreferencesRepository libraryPreferences;
  final ParsedBookCache parsedCache;
  final ProgressRepository progress;
  final SettingsController settings;

  static Future<AppDependencies> create() async {
    final prefs = await SharedPreferences.getInstance();
    // The socket-level connect timeout actually aborts a stuck connection,
    // unlike Future.timeout, which only stops waiting for it.
    final client = IOClient(
      HttpClient()..connectionTimeout = AppConstants.connectTimeout,
    );
    final parsedCache = ParsedBookCache();

    return AppDependencies._(
      books: BookRepository(client: client, prefs: prefs),
      files: BookFileService(client: client, parsedCache: parsedCache),
      libraryPreferences: LibraryPreferencesRepository(prefs),
      parsedCache: parsedCache,
      progress: ProgressRepository(prefs),
      settings: SettingsController(SettingsRepository(prefs)),
    );
  }
}

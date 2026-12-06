import 'dart:convert';

import 'package:ender/data/models/reading_progress.dart';
import 'package:ender/data/repositories/book_repository.dart';
import 'package:ender/data/repositories/library_preferences_repository.dart';
import 'package:ender/data/repositories/progress_repository.dart';
import 'package:ender/presentation/library/library_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late LibraryController controller;
  late ProgressRepository progress;
  late LibraryPreferencesRepository preferences;
  late SharedPreferences sharedPreferences;
  late MockClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    preferences = LibraryPreferencesRepository(sharedPreferences);
    progress = ProgressRepository(sharedPreferences);
    await progress.save(
      1,
      ReadingProgress(
        blockIndex: 0,
        innerFraction: 0,
        percent: 0.4,
        updatedAt: DateTime.utc(2025, 1, 3),
      ),
    );
    await progress.save(
      3,
      ReadingProgress(
        blockIndex: 0,
        innerFraction: 0,
        percent: 0.2,
        updatedAt: DateTime.utc(2025, 1, 2),
      ),
    );
    client = MockClient((_) async {
      return http.Response(
        jsonEncode([
          {
            'id': 3,
            'title': 'The Apple',
            'author': 'Alpha',
            'added': '2024-12-01',
            'file': 'three.epub',
          },
          {
            'id': 1,
            'title': 'The Zebra',
            'author': 'Zed',
            'added': '2024-01-01',
            'file': 'one.epub',
          },
          {
            'id': 2,
            'title': 'A Star',
            'author': 'Alpha',
            'added': '2024-06-01',
            'file': 'two.epub',
          },
        ]),
        200,
      );
    });
    controller = LibraryController(
      books: BookRepository(
        client: client,
        prefs: sharedPreferences,
        catalogUrl: Uri.parse('https://example.com/books.json'),
      ),
      progress: progress,
      preferences: preferences,
    );
    await controller.load();
  });

  tearDown(() {
    controller.dispose();
    client.close();
  });

  test('sorts newest first by default and supports oldest first', () async {
    expect(_ids(controller), [3, 2, 1]);
    expect(controller.books.first.formattedAdded, 'December 1, 2024');

    await controller.setSortOrder(LibrarySortOrder.oldestFirst);

    expect(_ids(controller), [1, 2, 3]);
  });

  test('sorts alphabetically by author and title', () async {
    await controller.setSortOrder(LibrarySortOrder.author);
    expect(_ids(controller), [2, 3, 1]);

    await controller.setSortOrder(LibrarySortOrder.title);
    expect(_ids(controller), [2, 3, 1]);
  });

  test(
    'sorts most recently read first and searches title and author',
    () async {
      await controller.setSortOrder(LibrarySortOrder.lastRead);
      expect(_ids(controller), [1, 3, 2]);

      controller.setSearchQuery('alpha');
      expect(_ids(controller), [3, 2]);

      controller.setSearchQuery('zEbRa');
      expect(_ids(controller), [1]);
    },
  );

  test('restores the saved sort order', () async {
    await controller.setSortOrder(LibrarySortOrder.author);
    final restored = LibraryController(
      books: BookRepository(
        client: client,
        prefs: sharedPreferences,
        catalogUrl: Uri.parse('https://example.com/books.json'),
      ),
      progress: progress,
      preferences: preferences,
    );

    expect(restored.sortOrder, LibrarySortOrder.author);
    restored.dispose();
  });
}

List<int> _ids(LibraryController controller) =>
    controller.books.map((book) => book.id).toList();

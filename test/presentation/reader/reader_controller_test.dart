import 'dart:typed_data';

import 'package:ender/data/models/book.dart';
import 'package:ender/data/models/parsed_book.dart';
import 'package:ender/data/models/reading_progress.dart';
import 'package:ender/data/parser/book_parser.dart';
import 'package:ender/data/repositories/book_file_service.dart';
import 'package:ender/data/repositories/progress_repository.dart';
import 'package:ender/presentation/reader/reader_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences preferences;
  late ProgressRepository progress;
  late Book book;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    progress = ProgressRepository(preferences);
    book = Book(
      id: 1,
      title: 'A Book',
      author: 'An Author',
      added: '',
      fileUrl: Uri.parse('https://example.com/book.txt'),
      version: 'v2',
    );
  });

  test(
    'uses the cached parse without loading or parsing the download',
    () async {
      final files = _FakeBookFileService(parsed: _parsedBook);
      final controller = ReaderController(
        book: book,
        files: files,
        progress: progress,
      );

      await controller.load();

      expect(controller.status, ReaderStatus.ready);
      expect(controller.parsed?.totalChars, 100);
      expect(files.loadCount, 0);
      expect(files.cacheLoadVersion, BookParser.parserVersion);
      controller.dispose();
    },
  );

  test('restores by percentage when parser version has changed', () async {
    await progress.save(
      book.id,
      ReadingProgress(
        blockIndex: 0,
        innerFraction: 0.1,
        percent: 0.5,
        updatedAt: DateTime.utc(2025),
        charOffset: 10,
        parserVersion: BookParser.parserVersion - 1,
        bookVersion: book.version,
      ),
    );
    final controller = ReaderController(
      book: book,
      files: _FakeBookFileService(parsed: _parsedBook),
      progress: progress,
    );

    await controller.load();

    expect(controller.initialAnchor?.blockIndex, 1);
    expect(controller.initialAnchor?.innerFraction, 0);
    controller.dispose();
  });

  test('restores by character offset when versions still match', () async {
    await progress.save(
      book.id,
      ReadingProgress(
        blockIndex: 0,
        innerFraction: 0.1,
        percent: 0.5,
        updatedAt: DateTime.utc(2025),
        charOffset: 10,
        parserVersion: BookParser.parserVersion,
        bookVersion: book.version,
      ),
    );
    final controller = ReaderController(
      book: book,
      files: _FakeBookFileService(parsed: _parsedBook),
      progress: progress,
    );

    await controller.load();

    expect(controller.initialAnchor?.blockIndex, 0);
    expect(controller.initialAnchor?.innerFraction, 0.2);
    controller.dispose();
  });

  test('restores by percentage when the book version has changed', () async {
    await progress.save(
      book.id,
      ReadingProgress(
        blockIndex: 0,
        innerFraction: 0.1,
        percent: 0.5,
        updatedAt: DateTime.utc(2025),
        charOffset: 10,
        parserVersion: BookParser.parserVersion,
        bookVersion: 'v1',
      ),
    );
    final controller = ReaderController(
      book: book,
      files: _FakeBookFileService(parsed: _parsedBook),
      progress: progress,
    );

    await controller.load();

    expect(controller.initialAnchor?.blockIndex, 1);
    expect(controller.initialAnchor?.innerFraction, 0);
    controller.dispose();
  });
}

final ParsedBook _parsedBook = ParsedBook(
  blocks: [
    Block(
      type: BlockType.paragraph,
      runs: [TextRun(List.filled(50, 'a').join())],
      startChar: 0,
      length: 50,
    ),
    Block(
      type: BlockType.paragraph,
      runs: [TextRun(List.filled(50, 'b').join())],
      startChar: 50,
      length: 50,
    ),
  ],
  toc: [],
  totalChars: 100,
);

class _FakeBookFileService extends BookFileService {
  _FakeBookFileService({required this.parsed})
    : super(client: MockClient((_) async => http.Response('', 500)));

  final ParsedBook parsed;
  int loadCount = 0;
  int? cacheLoadVersion;

  @override
  Future<ParsedBook?> loadParsedBook(
    Book book, {
    required int parserVersion,
  }) async {
    cacheLoadVersion = parserVersion;
    return parsed;
  }

  @override
  Future<Uint8List> load(Book book) async {
    loadCount++;
    return Uint8List(0);
  }
}

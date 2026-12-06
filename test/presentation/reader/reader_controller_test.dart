import 'dart:convert';
import 'dart:io';

import 'package:ender/data/models/book.dart';
import 'package:ender/data/models/reading_progress.dart';
import 'package:ender/data/parser/book_parser.dart';
import 'package:ender/data/repositories/book_file_service.dart';
import 'package:ender/data/repositories/parsed_book_cache.dart';
import 'package:ender/data/repositories/progress_repository.dart';
import 'package:ender/presentation/reader/reader_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Three 10-character paragraphs: blocks start at 0, 10 and 20; total is 30.
const String _text = 'aaaaaaaaaa\n\nbbbbbbbbbb\n\ncccccccccc';

Book _book({String? version}) => Book(
  id: 1,
  title: 'Title',
  author: 'Author',
  added: '2024-01-01',
  fileUrl: Uri.parse('https://example.com/one.txt'),
  version: version,
);

void main() {
  late Directory root;
  late ProgressRepository progress;
  late BookFileService files;
  ReaderController? controller;

  setUp(() async {
    root = Directory.systemTemp.createTempSync('reader_controller_test');
    SharedPreferences.setMockInitialValues({});
    progress = ProgressRepository(await SharedPreferences.getInstance());
    files = BookFileService(
      client: MockClient((_) async => http.Response.bytes(utf8.encode(_text), 200)),
      supportDirectory: () async => root,
    );
  });

  tearDown(() {
    controller?.dispose();
    controller = null;
    root.deleteSync(recursive: true);
  });

  Future<ReadingAnchor?> openWith(
    ReadingProgress saved, {
    String? bookVersion,
  }) async {
    final book = _book(version: bookVersion);
    await progress.save(book.id, saved);
    controller = ReaderController(book: book, files: files, progress: progress);
    await controller!.load();
    expect(controller!.status, ReaderStatus.ready);
    return controller!.initialAnchor;
  }

  ReadingProgress saved({int? parser, String? bookVersion}) => ReadingProgress(
    blockIndex: 2,
    innerFraction: 0.5,
    percent: 0.5,
    updatedAt: DateTime.utc(2025, 1, 1),
    charOffset: 25,
    parserVersion: parser,
    bookVersion: bookVersion,
  );

  test('restores the exact offset when versions match', () async {
    final anchor = await openWith(saved(parser: BookParser.version));

    expect(anchor!.blockIndex, 2);
    expect(anchor.innerFraction, closeTo(0.5, 1e-9));
  });

  test('progress saved before versions existed is still trusted', () async {
    final anchor = await openWith(saved());

    expect(anchor!.blockIndex, 2);
  });

  test('falls back to the percentage after a parser change', () async {
    final anchor = await openWith(saved(parser: BookParser.version + 1));

    // 50% of 30 characters is offset 15, which is inside block 1.
    expect(anchor!.blockIndex, 1);
    expect(anchor.innerFraction, closeTo(0.5, 1e-9));
  });

  test('falls back to the percentage after the book was republished', () async {
    final anchor = await openWith(
      saved(parser: BookParser.version, bookVersion: '1'),
      bookVersion: '2',
    );

    expect(anchor!.blockIndex, 1);
  });

  test('saved progress records the parser and book versions', () async {
    final book = _book(version: '4');
    controller = ReaderController(book: book, files: files, progress: progress);
    await controller!.load();

    controller!.onPositionChanged(const ReadingAnchor(1, 0.5), atEnd: false);
    controller!.flush();
    // Saving is not awaited by flush(); give it a moment to land.
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final stored = progress.get(book.id)!;
    expect(stored.parserVersion, BookParser.version);
    expect(stored.bookVersion, '4');
    expect(stored.charOffset, 15);
  });

  test('caches the parsed book after the first open', () async {
    final cache = ParsedBookCache(supportDirectory: () async => root);
    final book = _book();
    controller = ReaderController(
      book: book,
      files: files,
      progress: progress,
      parsedCache: cache,
    );
    await controller!.load();

    // The cache write is deliberately not awaited by load().
    var cached = await cache.read(book);
    for (var i = 0; i < 50 && cached == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      cached = await cache.read(book);
    }

    expect(cached, isNotNull);
    expect(cached!.totalChars, 30);
    expect(cached.blocks, hasLength(3));
  });
}

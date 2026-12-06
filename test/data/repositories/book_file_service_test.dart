import 'dart:convert';
import 'dart:io';

import 'package:ender/data/models/book.dart';
import 'package:ender/data/models/parsed_book.dart';
import 'package:ender/data/repositories/book_file_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory supportDirectory;
  late http.Client client;
  late BookFileService files;
  final book = Book(
    id: 1,
    title: 'A Book',
    author: 'An Author',
    added: '',
    fileUrl: Uri.parse('https://example.com/book.epub'),
  );
  const blockText = 'Repeated book text in each block.';
  final parsed = ParsedBook(
    title: 'A Book',
    blocks: List.generate(
      12,
      (index) => Block(
        type: BlockType.paragraph,
        runs: [TextRun(blockText)],
        startChar: index * blockText.length,
        length: blockText.length,
      ),
    ),
    toc: const [],
    totalChars: 12 * blockText.length,
  );

  setUp(() async {
    supportDirectory = await Directory.systemTemp.createTemp(
      'ender-book-files-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          expect(call.method, 'getApplicationSupportDirectory');
          return supportDirectory.path;
        });
    client = http.Client();
    files = BookFileService(client: client);
  });

  tearDown(() async {
    client.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    await supportDirectory.delete(recursive: true);
  });

  test(
    'stores parsed-book caches compressed and counts their actual size',
    () async {
      await files.saveParsedBook(book, parsed, parserVersion: 1);

      final cache = File(
        '${supportDirectory.path}/books/1_unversioned.parsed-v1.json.gz',
      );
      final uncompressedSize = utf8.encode(jsonEncode(parsed.toJson())).length;

      expect(await cache.length(), lessThan(uncompressedSize));
      expect(await files.getStorageUsage(), await cache.length());

      final restored = await files.loadParsedBook(book, parserVersion: 1);
      expect(restored?.totalChars, parsed.totalChars);
    },
  );

  test('migrates existing uncompressed parsed-book caches', () async {
    final legacyCache = File(
      '${supportDirectory.path}/books/1_unversioned.parsed-v1.json',
    )..createSync(recursive: true);
    await legacyCache.writeAsString(jsonEncode(parsed.toJson()));

    final restored = await files.loadParsedBook(book, parserVersion: 1);

    expect(restored?.totalChars, parsed.totalChars);
    expect(await legacyCache.exists(), isFalse);
    expect(
      await File(
        '${supportDirectory.path}/books/1_unversioned.parsed-v1.json.gz',
      ).exists(),
      isTrue,
    );
  });
}

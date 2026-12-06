import 'package:ender/data/models/parsed_book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parsed = ParsedBook(
    title: 'A Book',
    blocks: [
      Block(
        type: BlockType.heading,
        level: 1,
        runs: [TextRun('Chapter one', bold: true)],
        startChar: 0,
        length: 11,
      ),
      Block(
        type: BlockType.paragraph,
        runs: [
          TextRun('Some '),
          TextRun('text', italic: true),
        ],
        startChar: 11,
        length: 9,
      ),
    ],
    toc: [TocEntry(title: 'Chapter one', blockIndex: 0)],
    totalChars: 20,
  );

  test('round-trips parsed books through JSON', () {
    final restored = ParsedBook.tryFromJson(parsed.toJson());

    expect(restored?.title, parsed.title);
    expect(restored?.blocks.map((block) => block.plainText), [
      'Chapter one',
      'Some text',
    ]);
    expect(restored?.blocks.first.type, BlockType.heading);
    expect(restored?.blocks.first.runs.first.bold, isTrue);
    expect(restored?.blocks.last.runs.last.italic, isTrue);
    expect(restored?.toc.single.title, 'Chapter one');
    expect(restored?.totalChars, parsed.totalChars);
  });

  test('rejects malformed or internally inconsistent cache data', () {
    final json = parsed.toJson();
    final malformed = {
      ...json,
      'totalChars': 21,
    };

    expect(ParsedBook.tryFromJson(malformed), isNull);
    expect(ParsedBook.tryFromJson({'blocks': []}), isNull);
  });
}

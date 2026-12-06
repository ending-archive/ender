import 'package:ender/data/models/parsed_book.dart';
import 'package:flutter_test/flutter_test.dart';

const ParsedBook sampleParsedBook = ParsedBook(
  title: 'Sample',
  totalChars: 11,
  blocks: [
    Block(
      type: BlockType.heading,
      level: 1,
      runs: [TextRun('Hello', bold: true)],
      startChar: 0,
      length: 5,
    ),
    Block(
      type: BlockType.paragraph,
      runs: [TextRun('Wor'), TextRun('ld!', italic: true)],
      startChar: 5,
      length: 6,
    ),
    Block(type: BlockType.divider, runs: [], startChar: 11, length: 0),
  ],
  toc: [TocEntry(title: 'Hello', blockIndex: 0, depth: 1)],
);

void main() {
  test('round-trips through JSON', () {
    final restored = ParsedBook.fromJson(sampleParsedBook.toJson());

    expect(restored.toJson(), sampleParsedBook.toJson());
    expect(restored.blocks[1].runs[1].italic, isTrue);
    expect(restored.blocks[1].runs[1].bold, isFalse);
    expect(restored.blocks[0].runs.single.bold, isTrue);
    expect(restored.toc.single.depth, 1);
  });

  test('rejects malformed data with a FormatException', () {
    expect(() => ParsedBook.fromJson('nope'), throwsFormatException);
    expect(
      () => ParsedBook.fromJson({'totalChars': 1, 'blocks': [1], 'toc': []}),
      throwsFormatException,
    );
    expect(
      () => Block.fromJson({
        'type': 'unknown',
        'level': 0,
        'start': 0,
        'length': 0,
        'runs': [],
      }),
      throwsFormatException,
    );
  });
}

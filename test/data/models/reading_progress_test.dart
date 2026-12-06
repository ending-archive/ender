import 'package:ender/data/models/reading_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final updatedAt = DateTime.utc(2025, 1, 1);

  test('round-trips parser and book versions through JSON', () {
    final progress = ReadingProgress(
      blockIndex: 3,
      innerFraction: 0.25,
      percent: 0.5,
      updatedAt: updatedAt,
      charOffset: 120,
      parserVersion: 2,
      bookVersion: '7',
    );

    final restored = ReadingProgress.tryFromJson(progress.toJson())!;

    expect(restored.parserVersion, 2);
    expect(restored.bookVersion, '7');
    expect(restored.charOffset, 120);
  });

  test('progress saved before versions were recorded still loads', () {
    final restored = ReadingProgress.tryFromJson({
      'blockIndex': 1,
      'inner': 0.5,
      'percent': 0.3,
      'updatedAt': 1000,
      'char': 42,
    })!;

    expect(restored.parserVersion, isNull);
    expect(restored.bookVersion, isNull);
    expect(restored.charOffset, 42);
  });

  group('offsetsMatch', () {
    ReadingProgress progress({int? parser, String? book}) => ReadingProgress(
      blockIndex: 0,
      innerFraction: 0,
      percent: 0,
      updatedAt: updatedAt,
      parserVersion: parser,
      bookVersion: book,
    );

    test('matches when parser and book versions are the same', () {
      expect(
        progress(parser: 2, book: '1').offsetsMatch(
          parserVersion: 2,
          bookVersion: '1',
        ),
        isTrue,
      );
    });

    test('does not match after a parser change', () {
      expect(
        progress(parser: 1).offsetsMatch(parserVersion: 2, bookVersion: null),
        isFalse,
      );
    });

    test('does not match after the book was republished', () {
      expect(
        progress(parser: 1, book: '1').offsetsMatch(
          parserVersion: 1,
          bookVersion: '2',
        ),
        isFalse,
      );
    });

    test('unversioned progress counts as the first parser version', () {
      expect(
        progress().offsetsMatch(parserVersion: 1, bookVersion: null),
        isTrue,
      );
      expect(
        progress().offsetsMatch(parserVersion: 2, bookVersion: null),
        isFalse,
      );
    });
  });
}

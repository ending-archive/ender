import 'package:flutter/foundation.dart';

enum BlockType { paragraph, heading, quote, listItem, preformatted, divider }

/// A run of text sharing the same inline formatting.
@immutable
class TextRun {
  const TextRun(this.text, {this.bold = false, this.italic = false});

  final String text;
  final bool bold;
  final bool italic;

  TextRun withText(String value) => TextRun(value, bold: bold, italic: italic);
}

/// One renderable unit (paragraph, heading, ...). Books are flattened into a
/// list of blocks so the reader can use a lazy list and store exact positions.
@immutable
class Block {
  const Block({
    required this.type,
    required this.runs,
    required this.startChar,
    required this.length,
    this.level = 0,
  });

  final BlockType type;
  final int level;
  final List<TextRun> runs;

  /// Number of characters in all previous blocks (for weighted progress).
  final int startChar;
  final int length;

  String get plainText => runs.map((run) => run.text).join();
}

@immutable
class TocEntry {
  const TocEntry({
    required this.title,
    required this.blockIndex,
    this.depth = 0,
  });

  final String title;
  final int blockIndex;
  final int depth;
}

@immutable
class ParsedBook {
  const ParsedBook({
    required this.blocks,
    required this.toc,
    required this.totalChars,
    this.title,
  });

  final String? title;
  final List<Block> blocks;
  final List<TocEntry> toc;
  final int totalChars;
}

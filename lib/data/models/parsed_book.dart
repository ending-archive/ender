import 'package:flutter/foundation.dart';

enum BlockType { paragraph, heading, quote, listItem, preformatted, divider }

@immutable
class TextRun {
  const TextRun(this.text, {this.bold = false, this.italic = false});

  final String text;
  final bool bold;
  final bool italic;

  TextRun withText(String value) => TextRun(value, bold: bold, italic: italic);

  /// Compact form: `[text, flags]` where flags is bold (1) | italic (2).
  List<Object> toJson() => [text, (bold ? 1 : 0) | (italic ? 2 : 0)];

  factory TextRun.fromJson(Object? json) {
    if (json is! List || json.length != 2) {
      throw const FormatException('Malformed text run');
    }
    final text = json[0];
    final flags = json[1];
    if (text is! String || flags is! int) {
      throw const FormatException('Malformed text run');
    }
    return TextRun(text, bold: flags & 1 != 0, italic: flags & 2 != 0);
  }
}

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

  final int startChar;
  final int length;

  String get plainText => runs.map((run) => run.text).join();

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'level': level,
    'start': startChar,
    'length': length,
    'runs': [for (final run in runs) run.toJson()],
  };

  factory Block.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Malformed block');
    final type = BlockType.values.asNameMap()[json['type']];
    final level = json['level'];
    final start = json['start'];
    final length = json['length'];
    final runs = json['runs'];
    if (type == null ||
        level is! int ||
        start is! int ||
        length is! int ||
        runs is! List) {
      throw const FormatException('Malformed block');
    }
    return Block(
      type: type,
      level: level,
      startChar: start,
      length: length,
      runs: List.unmodifiable([for (final run in runs) TextRun.fromJson(run)]),
    );
  }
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

  Map<String, dynamic> toJson() => {
    'title': title,
    'block': blockIndex,
    'depth': depth,
  };

  factory TocEntry.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Malformed TOC entry');
    final title = json['title'];
    final block = json['block'];
    final depth = json['depth'];
    if (title is! String || block is! int || depth is! int) {
      throw const FormatException('Malformed TOC entry');
    }
    return TocEntry(title: title, blockIndex: block, depth: depth);
  }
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

  Map<String, dynamic> toJson() => {
    'title': title,
    'totalChars': totalChars,
    'blocks': [for (final block in blocks) block.toJson()],
    'toc': [for (final entry in toc) entry.toJson()],
  };

  factory ParsedBook.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Malformed parsed book');
    final title = json['title'];
    final totalChars = json['totalChars'];
    final blocks = json['blocks'];
    final toc = json['toc'];
    if (totalChars is! int || blocks is! List || toc is! List) {
      throw const FormatException('Malformed parsed book');
    }
    return ParsedBook(
      title: title is String ? title : null,
      totalChars: totalChars,
      blocks: List.unmodifiable([
        for (final block in blocks) Block.fromJson(block),
      ]),
      toc: List.unmodifiable([
        for (final entry in toc) TocEntry.fromJson(entry),
      ]),
    );
  }
}

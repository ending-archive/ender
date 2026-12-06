import 'package:flutter/foundation.dart';

enum BlockType { paragraph, heading, quote, listItem, preformatted, divider }

@immutable
class TextRun {
  const TextRun(this.text, {this.bold = false, this.italic = false});

  final String text;
  final bool bold;
  final bool italic;

  TextRun withText(String value) => TextRun(value, bold: bold, italic: italic);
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

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    'blocks': [
      for (final block in blocks)
        {
          'type': block.type.name,
          'level': block.level,
          'startChar': block.startChar,
          'length': block.length,
          'runs': [
            for (final run in block.runs)
              {'text': run.text, 'bold': run.bold, 'italic': run.italic},
          ],
        },
    ],
    'toc': [
      for (final entry in toc)
        {
          'title': entry.title,
          'blockIndex': entry.blockIndex,
          'depth': entry.depth,
        },
    ],
    'totalChars': totalChars,
  };

  static ParsedBook? tryFromJson(Object? json) {
    if (json is! Map ||
        (json['title'] != null && json['title'] is! String) ||
        json['blocks'] is! List ||
        json['toc'] is! List ||
        json['totalChars'] is! int ||
        (json['totalChars'] as int) < 0) {
      return null;
    }

    final blocks = <Block>[];
    var nextChar = 0;
    for (final value in json['blocks'] as List) {
      if (value is! Map ||
          value['type'] is! String ||
          value['level'] is! int ||
          value['startChar'] is! int ||
          value['length'] is! int ||
          value['runs'] is! List) {
        return null;
      }

      final typeName = value['type'] as String;
      BlockType? type;
      for (final candidate in BlockType.values) {
        if (candidate.name == typeName) {
          type = candidate;
          break;
        }
      }
      final level = value['level'] as int;
      final startChar = value['startChar'] as int;
      final length = value['length'] as int;
      if (type == null ||
          level < 0 ||
          startChar != nextChar ||
          length < 0) {
        return null;
      }

      final runs = <TextRun>[];
      for (final run in value['runs'] as List) {
        if (run is! Map ||
            run['text'] is! String ||
            (run['bold'] != null && run['bold'] is! bool) ||
            (run['italic'] != null && run['italic'] is! bool)) {
          return null;
        }
        runs.add(
          TextRun(
            run['text'] as String,
            bold: run['bold'] as bool? ?? false,
            italic: run['italic'] as bool? ?? false,
          ),
        );
      }
      final runLength = runs.fold<int>(
        0,
        (total, run) => total + run.text.length,
      );
      if (runLength != length) return null;

      blocks.add(
        Block(
          type: type,
          level: level,
          runs: List.unmodifiable(runs),
          startChar: startChar,
          length: length,
        ),
      );
      nextChar += length;
    }

    if (blocks.isEmpty || nextChar != json['totalChars']) return null;

    final toc = <TocEntry>[];
    for (final value in json['toc'] as List) {
      if (value is! Map ||
          value['title'] is! String ||
          value['blockIndex'] is! int ||
          value['depth'] is! int) {
        return null;
      }
      final blockIndex = value['blockIndex'] as int;
      final depth = value['depth'] as int;
      if (blockIndex < 0 || blockIndex >= blocks.length || depth < 0) {
        return null;
      }
      toc.add(
        TocEntry(
          title: value['title'] as String,
          blockIndex: blockIndex,
          depth: depth,
        ),
      );
    }

    return ParsedBook(
      title: json['title'] as String?,
      blocks: List.unmodifiable(blocks),
      toc: List.unmodifiable(toc),
      totalChars: nextChar,
    );
  }
}

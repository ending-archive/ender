import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:epubx/epubx.dart' as epub;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../core/app_exception.dart';
import '../models/book.dart';
import '../models/parsed_book.dart';

/// Converts raw book files into a flat list of [Block]s.
///
/// Parsing runs in a background isolate so large books never block the UI.
abstract final class BookParser {
  static Future<ParsedBook> parse(Uint8List bytes, BookFormat format) async {
    try {
      return await Isolate.run(() => _parseBook(bytes, format));
    } on AppException {
      rethrow;
    } on Object catch (error) {
      throw AppException(
        'This book could not be opened. The file may be damaged.',
        cause: error,
      );
    }
  }
}

Future<ParsedBook> _parseBook(Uint8List bytes, BookFormat format) async {
  switch (format) {
    case BookFormat.epub:
      return _parseEpub(bytes);
    case BookFormat.txt:
      return _parseText(bytes);
    case BookFormat.unsupported:
      throw const AppException('This file format is not supported yet.');
  }
}

// ---------------------------------------------------------------------------
// EPUB
// ---------------------------------------------------------------------------

Future<ParsedBook> _parseEpub(Uint8List bytes) async {
  final book = await epub.EpubReader.readBook(bytes);

  final htmlFiles =
      book.Content?.Html ?? const <String, epub.EpubTextContentFile>{};
  final documents = <String, epub.EpubTextContentFile>{
    for (final entry in htmlFiles.entries) normalizePath(entry.key): entry.value,
  };

  // Reading order comes from the spine, not from manifest order.
  final manifest =
      book.Schema?.Package?.Manifest?.Items ?? const <epub.EpubManifestItem>[];
  final hrefById = <String, String>{
    for (final item in manifest)
      if (item.Id != null && item.Href != null)
        item.Id!: normalizePath(item.Href!),
  };
  final spine =
      book.Schema?.Package?.Spine?.Items ?? const <epub.EpubSpineItemRef>[];
  final order = <String>{};
  for (final ref in spine) {
    final href = hrefById[ref.IdRef];
    if (href != null && documents.containsKey(href)) order.add(href);
  }
  if (order.isEmpty) order.addAll(documents.keys);

  final builder = _BlockBuilder();
  for (final key in order) {
    builder.startDocument(key);
    builder.addHtml(documents[key]?.Content ?? '');
  }
  builder.finish();

  if (builder.blocks.isEmpty) {
    throw const AppException('This book has no readable text.');
  }

  var toc = _buildToc(book.Chapters, builder);
  if (toc.isEmpty) toc = _headingToc(builder.blocks);

  return ParsedBook(
    title: book.Title,
    blocks: List.unmodifiable(builder.blocks),
    toc: List.unmodifiable(toc),
    totalChars: builder.totalChars,
  );
}

List<TocEntry> _buildToc(
  List<epub.EpubChapter>? chapters,
  _BlockBuilder builder,
) {
  final entries = <TocEntry>[];

  void visit(List<epub.EpubChapter>? nodes, int depth) {
    for (final chapter in nodes ?? const <epub.EpubChapter>[]) {
      final title = chapter.Title?.trim();
      final file = chapter.ContentFileName;
      if (title != null && title.isNotEmpty && file != null) {
        final index = builder.resolve(file, chapter.Anchor);
        if (index != null && index < builder.blocks.length) {
          entries.add(TocEntry(title: title, blockIndex: index, depth: depth));
        }
      }
      visit(chapter.SubChapters, depth + 1);
    }
  }

  visit(chapters, 0);
  return entries;
}

/// Fallback when the book ships no usable table of contents.
List<TocEntry> _headingToc(List<Block> blocks) {
  final entries = <TocEntry>[];
  for (var i = 0; i < blocks.length; i++) {
    final block = blocks[i];
    if (block.type != BlockType.heading || block.level > 2) continue;
    final title = block.plainText.trim();
    if (title.isEmpty) continue;
    entries.add(TocEntry(
      title: title.length > 120 ? '${title.substring(0, 117)}...' : title,
      blockIndex: i,
      depth: block.level - 1,
    ));
  }
  return entries;
}

// ---------------------------------------------------------------------------
// Plain text
// ---------------------------------------------------------------------------

ParsedBook _parseText(Uint8List bytes) {
  final text = utf8.decode(bytes, allowMalformed: true).replaceAll('\uFEFF', '');
  final blankLine = RegExp(r'\r?\n[ \t]*\r?\n');
  // Some files separate paragraphs with a single newline only.
  final separator = blankLine.hasMatch(text) ? blankLine : RegExp(r'\r?\n');

  final builder = _BlockBuilder();
  for (final chunk in text.split(separator)) {
    builder.addPlainParagraph(chunk);
  }

  if (builder.blocks.isEmpty) {
    throw const AppException('This book has no readable text.');
  }

  return ParsedBook(
    blocks: List.unmodifiable(builder.blocks),
    toc: const [],
    totalChars: builder.totalChars,
  );
}

// ---------------------------------------------------------------------------
// HTML -> blocks
// ---------------------------------------------------------------------------

String normalizePath(String path) {
  var value = path.split('#').first;
  try {
    value = Uri.decodeFull(value);
  } on ArgumentError {
    // Keep the raw value when it is not valid percent-encoding.
  }
  while (value.startsWith('./') || value.startsWith('/')) {
    value = value.startsWith('./') ? value.substring(2) : value.substring(1);
  }
  return value;
}

String _baseName(String path) => path.split('/').last;

const Set<String> _skippedTags = {
  'head', 'script', 'style', 'title', 'svg', 'img', 'image', 'audio',
  'video', 'canvas', 'object', 'iframe', 'math', 'button', 'input', //
};

const Set<String> _inlineTags = {
  'a', 'abbr', 'b', 'bdi', 'bdo', 'big', 'cite', 'code', 'data', 'del',
  'dfn', 'em', 'font', 'i', 'ins', 'kbd', 'mark', 'q', 's', 'samp', 'small',
  'span', 'strike', 'strong', 'sub', 'sup', 'time', 'tt', 'u', 'var', 'wbr',
};

final RegExp _htmlWhitespace = RegExp(r'[ \t\r\n\f]+');

class _Style {
  const _Style({
    this.bold = false,
    this.italic = false,
    this.quote = false,
    this.listItem = false,
    this.pre = false,
    this.heading = 0,
  });

  final bool bold;
  final bool italic;
  final bool quote;
  final bool listItem;
  final bool pre;
  final int heading;

  BlockType get blockType {
    if (pre) return BlockType.preformatted;
    if (heading > 0) return BlockType.heading;
    if (listItem) return BlockType.listItem;
    if (quote) return BlockType.quote;
    return BlockType.paragraph;
  }

  _Style copyWith({
    bool? bold,
    bool? italic,
    bool? quote,
    bool? listItem,
    bool? pre,
    int? heading,
  }) {
    return _Style(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      quote: quote ?? this.quote,
      listItem: listItem ?? this.listItem,
      pre: pre ?? this.pre,
      heading: heading ?? this.heading,
    );
  }
}

class _BlockBuilder {
  final List<Block> blocks = [];
  final Map<String, int> docStarts = {};
  final Map<String, int> anchors = {};
  final List<TextRun> _runs = [];

  int totalChars = 0;
  String _document = '';

  void startDocument(String key) {
    _flush(const _Style());
    _document = key;
    docStarts.putIfAbsent(key, () => blocks.length);
  }

  void addHtml(String html) {
    if (html.trim().isEmpty) return;
    final body = html_parser.parse(html).body;
    if (body == null) return;
    _walk(body, const _Style());
    _flush(const _Style());
  }

  void addPlainParagraph(String raw) {
    final text = raw.replaceAll(RegExp(r'\s*\r?\n\s*'), ' ').trim();
    if (text.isEmpty) return;
    _add(BlockType.paragraph, 0, [TextRun(text)]);
  }

  void finish() => _flush(const _Style());

  /// Maps an EPUB content reference to the index of its first block.
  int? resolve(String file, String? anchor) {
    final hash = file.indexOf('#');
    final path = hash >= 0 ? file.substring(0, hash) : file;
    final fragment = anchor ?? (hash >= 0 ? file.substring(hash + 1) : null);

    final key = _findDocument(normalizePath(path));
    if (key == null) return null;
    if (fragment != null && fragment.isNotEmpty) {
      final index = anchors['$key#$fragment'];
      if (index != null) return index;
    }
    return docStarts[key];
  }

  String? _findDocument(String normalized) {
    if (docStarts.containsKey(normalized)) return normalized;
    final name = _baseName(normalized);
    for (final key in docStarts.keys) {
      if (_baseName(key) == name) return key;
    }
    return null;
  }

  void _walk(dom.Node node, _Style style) {
    if (node is dom.Text) {
      style.pre ? _appendRaw(node.data, style) : _appendText(node.data, style);
      return;
    }
    if (node is! dom.Element) return;

    final tag = node.localName ?? '';
    if (_skippedTags.contains(tag)) return;
    if (tag == 'br') {
      _appendRaw('\n', style);
      return;
    }

    final inline = _inlineTags.contains(tag);
    if (!inline) _flush(style);

    final id = node.id;
    if (id.isNotEmpty) anchors.putIfAbsent('$_document#$id', () => blocks.length);

    if (tag == 'hr') {
      _add(BlockType.divider, 0, const []);
      return;
    }

    final childStyle = _childStyle(tag, style);
    for (final child in node.nodes) {
      _walk(child, childStyle);
    }
    if (!inline) _flush(childStyle);
  }

  _Style _childStyle(String tag, _Style style) {
    switch (tag) {
      case 'b':
      case 'strong':
        return style.copyWith(bold: true);
      case 'i':
      case 'em':
      case 'cite':
      case 'dfn':
      case 'var':
        return style.copyWith(italic: true);
      case 'blockquote':
        return style.copyWith(quote: true);
      case 'li':
        return style.copyWith(listItem: true);
      case 'pre':
        return style.copyWith(pre: true);
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        return style.copyWith(bold: true, heading: int.parse(tag.substring(1)));
      default:
        return style;
    }
  }

  void _appendText(String raw, _Style style) {
    var text = raw.replaceAll(_htmlWhitespace, ' ');
    if (text.isEmpty) return;

    final atLineStart = _runs.isEmpty ||
        _runs.last.text.endsWith(' ') ||
        _runs.last.text.endsWith('\n');
    if (atLineStart) text = text.trimLeft();
    if (text.isEmpty) return;

    _appendRaw(text, style);
  }

  void _appendRaw(String text, _Style style) {
    if (text.isEmpty) return;
    if (_runs.isNotEmpty) {
      final last = _runs.last;
      if (last.bold == style.bold && last.italic == style.italic) {
        _runs[_runs.length - 1] = last.withText(last.text + text);
        return;
      }
    }
    _runs.add(TextRun(text, bold: style.bold, italic: style.italic));
  }

  void _flush(_Style style) {
    if (_runs.isEmpty) return;
    final runs = List<TextRun>.of(_runs);
    _runs.clear();

    if (!style.pre) _trim(runs);
    if (runs.isEmpty) return;

    _add(style.blockType, style.heading, runs);
  }

  void _trim(List<TextRun> runs) {
    while (runs.isNotEmpty) {
      final trimmed = runs.first.text.trimLeft();
      if (trimmed.isEmpty) {
        runs.removeAt(0);
      } else {
        runs[0] = runs.first.withText(trimmed);
        break;
      }
    }
    while (runs.isNotEmpty) {
      final trimmed = runs.last.text.trimRight();
      if (trimmed.isEmpty) {
        runs.removeLast();
      } else {
        runs[runs.length - 1] = runs.last.withText(trimmed);
        break;
      }
    }
  }

  void _add(BlockType type, int level, List<TextRun> runs) {
    final length = runs.fold<int>(0, (sum, run) => sum + run.text.length);
    blocks.add(Block(
      type: type,
      level: level,
      runs: runs,
      startChar: totalChars,
      length: length,
    ));
    totalChars += length;
  }
}

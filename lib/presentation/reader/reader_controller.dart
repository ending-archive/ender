import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/app_exception.dart';
import '../../core/safe_change_notifier.dart';
import '../../data/models/book.dart';
import '../../data/models/parsed_book.dart';
import '../../data/models/reading_progress.dart';
import '../../data/parser/book_parser.dart';
import '../../data/repositories/book_file_service.dart';
import '../../data/repositories/parsed_book_cache.dart';
import '../../data/repositories/progress_repository.dart';

enum ReaderStatus { loading, ready, error }

@immutable
class ReadingAnchor {
  const ReadingAnchor(this.blockIndex, [this.innerFraction = 0]);

  final int blockIndex;
  final double innerFraction;
}

@immutable
class ReaderStatusInfo {
  const ReaderStatusInfo({required this.percent, required this.chapterTitle});

  final double percent;
  final String chapterTitle;

  @override
  bool operator ==(Object other) =>
      other is ReaderStatusInfo &&
      other.percent == percent &&
      other.chapterTitle == chapterTitle;

  @override
  int get hashCode => Object.hash(percent, chapterTitle);
}

@visibleForTesting
int blockIndexAtChar(List<Block> blocks, int char) {
  if (blocks.isEmpty) return 0;
  var lo = 0;
  var hi = blocks.length - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (blocks[mid].startChar <= char) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  return lo;
}

class ReaderController extends SafeChangeNotifier {
  ReaderController({
    required this.book,
    required this._files,
    required this._progress,
    ParsedBookCache? parsedCache,
  }) : _parsedCache = parsedCache;

  static const Duration _saveDebounce = Duration(milliseconds: 600);

  final Book book;
  final BookFileService _files;
  final ProgressRepository _progress;
  final ParsedBookCache? _parsedCache;

  final ValueNotifier<ReaderStatusInfo> statusInfo = ValueNotifier(
    const ReaderStatusInfo(percent: 0, chapterTitle: ''),
  );

  ReaderStatus _status = ReaderStatus.loading;
  ParsedBook? _parsed;
  String? _errorMessage;
  ReadingAnchor? _initialAnchor;
  ReadingAnchor? _currentAnchor;
  ReadingProgress? _pendingSave;
  Timer? _saveTimer;

  ReaderStatus get status => _status;
  ParsedBook? get parsed => _parsed;
  String? get errorMessage => _errorMessage;

  ReadingAnchor? get initialAnchor => _initialAnchor;
  ReadingAnchor? get currentAnchor => _currentAnchor;

  Future<void> load() async {
    _status = ReaderStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final parsed = await _openParsed();
      if (isDisposed) return;

      _parsed = parsed;
      _restoreSavedProgress(parsed);
      _status = ReaderStatus.ready;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _status = ReaderStatus.error;
    } on Object catch (error) {
      debugPrint('Could not open book ${book.id}: $error');
      _errorMessage = 'This book could not be opened. Please try again.';
      _status = ReaderStatus.error;
    }
    notifyListeners();
  }

  /// Returns the parsed book, from the on-disk cache when possible.
  Future<ParsedBook> _openParsed() async {
    // Make sure the book is on this device before trusting a cached parse.
    await _files.download(book);

    final cached = await _parsedCache?.read(book);
    if (cached != null) return cached;

    final bytes = await _files.load(book);
    final ParsedBook parsed;
    try {
      parsed = await BookParser.parse(bytes, book.format);
    } on AppException {
      // A cached file that cannot be parsed is likely corrupt; drop it so
      // the next attempt downloads a fresh copy.
      try {
        await _files.evict(book);
      } on Object {
        // Best effort; keep reporting the original parse error.
      }
      rethrow;
    }

    // Not awaited: opening the book should not wait for the disk write.
    final cache = _parsedCache;
    if (cache != null) unawaited(cache.write(book, parsed));
    return parsed;
  }

  void _restoreSavedProgress(ParsedBook parsed) {
    final saved = _progress.get(book.id);
    if (saved == null || parsed.blocks.isEmpty) return;

    final anchor = _anchorFor(parsed, saved);
    _initialAnchor = anchor;
    _currentAnchor = anchor;
    statusInfo.value = ReaderStatusInfo(
      percent: saved.percent,
      chapterTitle: _chapterTitleAt(parsed, anchor.blockIndex),
    );
  }

  ReadingAnchor _anchorFor(ParsedBook parsed, ReadingProgress saved) {
    final blocks = parsed.blocks;
    final total = parsed.totalChars;
    final fromPercent = total > 0 ? (saved.percent * total).round() : null;

    // Character offsets and block indexes only mean something for the exact
    // parse they were saved from. After a parser change or a republished book
    // the reading percentage is the one value that still points at roughly
    // the right place.
    final offsetsTrusted = saved.offsetsMatch(
      parserVersion: BookParser.version,
      bookVersion: book.version,
    );
    final offset = offsetsTrusted
        ? (saved.charOffset ?? fromPercent)
        : fromPercent;

    if (offset == null) {
      final index = saved.blockIndex.clamp(0, blocks.length - 1).toInt();
      return ReadingAnchor(index, saved.innerFraction);
    }

    final index = blockIndexAtChar(blocks, offset);
    final block = blocks[index];
    final inner = block.length > 0
        ? ((offset - block.startChar) / block.length).clamp(0.0, 1.0).toDouble()
        : 0.0;
    return ReadingAnchor(index, inner);
  }

  void onPositionChanged(
    ReadingAnchor anchor, {
    required bool atEnd,
    bool persist = true,
  }) {
    if (isDisposed) return;
    final parsed = _parsed;
    if (parsed == null || anchor.blockIndex >= parsed.blocks.length) return;

    _currentAnchor = anchor;

    final total = parsed.totalChars;
    final chars = atEnd ? total : _charOffsetFor(parsed, anchor);
    final percent = total == 0
        ? 0.0
        : (chars / total).clamp(0.0, 1.0).toDouble();

    statusInfo.value = ReaderStatusInfo(
      percent: percent,
      chapterTitle: _chapterTitleAt(parsed, anchor.blockIndex),
    );

    if (!persist) return;

    _pendingSave = ReadingProgress(
      blockIndex: anchor.blockIndex,
      innerFraction: anchor.innerFraction,
      percent: percent,
      updatedAt: DateTime.now(),
      charOffset: chars,
      parserVersion: BookParser.version,
      bookVersion: book.version,
    );
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, flush);
  }

  void flush() {
    _saveTimer?.cancel();
    final pending = _pendingSave;
    if (pending == null) return;
    _pendingSave = null;
    unawaited(_progress.save(book.id, pending));
  }

  int get currentTocIndex {
    final parsed = _parsed;
    final anchor = _currentAnchor;
    if (parsed == null || anchor == null) return -1;
    return _tocIndexAt(parsed, anchor.blockIndex);
  }

  int _charOffsetFor(ParsedBook parsed, ReadingAnchor anchor) {
    final block = parsed.blocks[anchor.blockIndex];
    return (block.startChar + anchor.innerFraction * block.length).round();
  }

  int _tocIndexAt(ParsedBook parsed, int blockIndex) {
    var best = -1;
    var bestBlock = -1;
    for (var i = 0; i < parsed.toc.length; i++) {
      final entryBlock = parsed.toc[i].blockIndex;
      if (entryBlock <= blockIndex && entryBlock >= bestBlock) {
        best = i;
        bestBlock = entryBlock;
      }
    }
    return best;
  }

  String _chapterTitleAt(ParsedBook parsed, int blockIndex) {
    final index = _tocIndexAt(parsed, blockIndex);
    return index < 0 ? '' : parsed.toc[index].title;
  }

  @override
  void dispose() {
    flush();
    statusInfo.dispose();
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/app_exception.dart';
import '../../core/safe_change_notifier.dart';
import '../../data/models/book.dart';
import '../../data/models/parsed_book.dart';
import '../../data/models/reading_progress.dart';
import '../../data/parser/book_parser.dart';
import '../../data/repositories/book_file_service.dart';
import '../../data/repositories/progress_repository.dart';

enum ReaderStatus { loading, ready, error }

/// A position in the book that is independent of layout.
@immutable
class ReadingAnchor {
  const ReadingAnchor(this.blockIndex, [this.innerFraction = 0]);

  final int blockIndex;
  final double innerFraction;
}

/// Values shown in the reader footer.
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

class ReaderController extends SafeChangeNotifier {
  ReaderController({
    required this.book,
    required this._files,
    required this._progress,
  });

  static const Duration _saveDebounce = Duration(milliseconds: 600);

  final Book book;
  final BookFileService _files;
  final ProgressRepository _progress;

  /// Updated on every scroll; kept out of [notifyListeners] so the whole page
  /// does not rebuild while scrolling.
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

  /// Where the book was left last time, if anywhere.
  ReadingAnchor? get initialAnchor => _initialAnchor;

  /// Latest known position of the viewport.
  ReadingAnchor? get currentAnchor => _currentAnchor;

  Future<void> load() async {
    _status = ReaderStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final bytes = await _files.load(book);

      final ParsedBook parsed;
      try {
        parsed = await BookParser.parse(bytes, book.format);
      } on AppException {
        // A cached file that cannot be parsed is likely corrupt; drop it so
        // the next attempt downloads a fresh copy.
        await _files.evict(book);
        rethrow;
      }

      _parsed = parsed;
      _restoreSavedProgress(parsed);
      _status = ReaderStatus.ready;
    } on AppException catch (error) {
      _errorMessage = error.message;
      _status = ReaderStatus.error;
    }
    notifyListeners();
  }

  void _restoreSavedProgress(ParsedBook parsed) {
    final saved = _progress.get(book.id);
    if (saved == null) return;

    final index = saved.blockIndex.clamp(0, parsed.blocks.length - 1).toInt();
    _initialAnchor = ReadingAnchor(index, saved.innerFraction);
    _currentAnchor = _initialAnchor;
    statusInfo.value = ReaderStatusInfo(
      percent: saved.percent,
      chapterTitle: _chapterTitleAt(parsed, index),
    );
  }

  /// Called by the page whenever the visible position changes.
  void onPositionChanged(ReadingAnchor anchor, {required bool atEnd}) {
    final parsed = _parsed;
    if (parsed == null || anchor.blockIndex >= parsed.blocks.length) return;

    _currentAnchor = anchor;
    final percent = atEnd ? 1.0 : _percentFor(parsed, anchor);
    statusInfo.value = ReaderStatusInfo(
      percent: percent,
      chapterTitle: _chapterTitleAt(parsed, anchor.blockIndex),
    );

    _pendingSave = ReadingProgress(
      blockIndex: anchor.blockIndex,
      innerFraction: anchor.innerFraction,
      percent: percent,
      updatedAt: DateTime.now(),
    );
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, flush);
  }

  /// Persists any unsaved position immediately.
  void flush() {
    _saveTimer?.cancel();
    final pending = _pendingSave;
    if (pending == null) return;
    _pendingSave = null;
    unawaited(_progress.save(book.id, pending));
  }

  /// Index of the table-of-contents entry containing the current position.
  int get currentTocIndex {
    final parsed = _parsed;
    final anchor = _currentAnchor;
    if (parsed == null || anchor == null) return -1;
    return _tocIndexAt(parsed, anchor.blockIndex);
  }

  double _percentFor(ParsedBook parsed, ReadingAnchor anchor) {
    if (parsed.totalChars == 0) return 0;
    final block = parsed.blocks[anchor.blockIndex];
    final chars = block.startChar + anchor.innerFraction * block.length;
    return (chars / parsed.totalChars).clamp(0.0, 1.0).toDouble();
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

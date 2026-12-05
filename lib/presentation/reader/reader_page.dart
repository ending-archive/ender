import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../app/app_dependencies.dart';
import '../../data/models/book.dart';
import '../../data/models/parsed_book.dart';
import '../../data/models/reader_settings.dart';
import 'reader_controller.dart';
import 'reader_style.dart';
import 'settings_controller.dart';
import 'widgets/block_view.dart';
import 'widgets/reader_settings_sheet.dart';
import 'widgets/toc_sheet.dart';

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.book, required this.dependencies});

  final Book book;
  final AppDependencies dependencies;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  static const double _epsilon = 0.0001;
  static const double _maxContentWidth = 720;

  late final ReaderController _controller;
  late final SettingsController _settings;

  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();

  /// While true, position updates are ignored so a half-restored viewport can
  /// never overwrite the saved position.
  bool _isRestoring = false;
  bool _initialRestoreScheduled = false;
  late (ReaderFont, double, double, ReaderAlignment) _layoutKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _settings = widget.dependencies.settings;
    _layoutKey = _currentLayoutKey();
    _controller = ReaderController(
      book: widget.book,
      files: widget.dependencies.files,
      progress: widget.dependencies.progress,
    );
    unawaited(_controller.load());

    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    _settings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettingsChanged);
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _controller.dispose(); // Flushes unsaved progress.
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _controller.flush();
  }

  (ReaderFont, double, double, ReaderAlignment) _currentLayoutKey() {
    final s = _settings.settings;
    return (s.font, s.fontSize, s.lineHeight, s.alignment);
  }

  // -- Position tracking ----------------------------------------------------

  void _onPositionsChanged() {
    if (_isRestoring) return;
    final parsed = _controller.parsed;
    final positions = _positionsListener.itemPositions.value;
    if (parsed == null || positions.isEmpty) return;

    ItemPosition? first;
    var last = positions.first;
    for (final position in positions) {
      if (position.index > last.index) last = position;
      final isVisible = position.itemTrailingEdge > _epsilon;
      if (isVisible && (first == null || position.index < first.index)) {
        first = position;
      }
    }
    if (first == null) return;

    // How far the top of the viewport is inside the first visible block.
    final extent = first.itemTrailingEdge - first.itemLeadingEdge;
    final inner = first.itemLeadingEdge < 0 && extent > 0
        ? (-first.itemLeadingEdge / extent).clamp(0.0, 1.0).toDouble()
        : 0.0;

    final atEnd =
        last.index == parsed.blocks.length - 1 &&
        last.itemTrailingEdge <= 1.0 + _epsilon;

    _controller.onPositionChanged(
      ReadingAnchor(first.index, inner),
      atEnd: atEnd,
    );
  }

  // -- Position restoring ---------------------------------------------------

  /// Re-aligns the list so [anchor] is exactly at the top of the viewport.
  ///
  /// The list is first jumped to the block, then (once its real height is
  /// known) shifted by the saved fraction. This keeps the position accurate
  /// even after font size, line height or font family changes.
  void _restoreAnchor(ReadingAnchor anchor) {
    _isRestoring = true;
    var attempts = 0;

    void attempt() {
      ItemPosition? item;
      for (final position in _positionsListener.itemPositions.value) {
        if (position.index == anchor.blockIndex) {
          item = position;
          break;
        }
      }

      if (item == null && attempts++ < 10) {
        _afterFrames(1, attempt);
        return;
      }

      if (item != null &&
          anchor.innerFraction > 0 &&
          _scrollController.isAttached) {
        final extent = item.itemTrailingEdge - item.itemLeadingEdge;
        _scrollController.jumpTo(
          index: anchor.blockIndex,
          alignment: -anchor.innerFraction * extent,
        );
      }
      _isRestoring = false;
    }

    // Item positions are published one frame after layout.
    _afterFrames(2, attempt);
  }

  void _afterFrames(int frames, VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (frames <= 1) {
        callback();
      } else {
        _afterFrames(frames - 1, callback);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onSettingsChanged() {
    final key = _currentLayoutKey();
    if (key == _layoutKey) return; // Only colors changed; nothing reflows.
    _layoutKey = key;

    final anchor = _controller.currentAnchor ?? _controller.initialAnchor;
    if (anchor == null || _controller.status != ReaderStatus.ready) return;
    _restoreAnchor(anchor);
  }

  // -- Actions --------------------------------------------------------------

  void _openToc() {
    final parsed = _controller.parsed;
    if (parsed == null || parsed.toc.isEmpty) return;

    showTocSheet(
      context,
      entries: parsed.toc,
      currentIndex: _controller.currentTocIndex,
      onSelected: (entry) => _scrollController.jumpTo(index: entry.blockIndex),
    );
  }

  void _openSettings() => showReaderSettingsSheet(context, _settings);

  // -- UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _settings]),
      builder: (context, _) {
        final settings = _settings.settings;
        final palette = ReaderPalette.of(settings.theme);

        return Scaffold(
          backgroundColor: palette.background,
          appBar: _buildAppBar(palette),
          body: _buildBody(palette, settings),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(ReaderPalette palette) {
    final hasToc =
        _controller.status == ReaderStatus.ready &&
        (_controller.parsed?.toc.isNotEmpty ?? false);

    return AppBar(
      backgroundColor: palette.background,
      foregroundColor: palette.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: palette.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      title: Text(
        widget.book.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      actions: [
        IconButton(
          tooltip: 'Table of contents',
          icon: const Icon(Icons.format_list_bulleted_rounded),
          onPressed: hasToc ? _openToc : null,
        ),
        IconButton(
          tooltip: 'Reading settings',
          icon: const Icon(Icons.text_fields_rounded),
          onPressed: _openSettings,
        ),
      ],
    );
  }

  Widget _buildBody(ReaderPalette palette, ReaderSettings settings) {
    switch (_controller.status) {
      case ReaderStatus.loading:
        return Center(child: CircularProgressIndicator(color: palette.accent));

      case ReaderStatus.error:
        return _ErrorView(
          message: _controller.errorMessage ?? 'Something went wrong.',
          palette: palette,
          onRetry: () => unawaited(_controller.load()),
        );

      case ReaderStatus.ready:
        final parsed = _controller.parsed!;
        _scheduleInitialRestore();

        return Column(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                  child: ScrollablePositionedList.builder(
                    itemCount: parsed.blocks.length,
                    itemScrollController: _scrollController,
                    itemPositionsListener: _positionsListener,
                    initialScrollIndex:
                        _controller.initialAnchor?.blockIndex ?? 0,
                    itemBuilder: (context, index) =>
                        _buildItem(parsed, index, settings, palette),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<ReaderStatusInfo>(
              valueListenable: _controller.statusInfo,
              builder: (context, info, _) =>
                  _ReaderFooter(info: info, palette: palette),
            ),
          ],
        );
    }
  }

  void _scheduleInitialRestore() {
    if (_initialRestoreScheduled) return;
    _initialRestoreScheduled = true;

    final anchor = _controller.initialAnchor;
    if (anchor != null && anchor.innerFraction > 0) _restoreAnchor(anchor);
  }

  Widget _buildItem(
    ParsedBook parsed,
    int index,
    ReaderSettings settings,
    ReaderPalette palette,
  ) {
    final isFirst = index == 0;
    final isLast = index == parsed.blocks.length - 1;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, isFirst ? 16 : 0, 20, isLast ? 64 : 0),
      child: BlockView(
        block: parsed.blocks[index],
        settings: settings,
        palette: palette,
      ),
    );
  }
}

class _ReaderFooter extends StatelessWidget {
  const _ReaderFooter({required this.info, required this.palette});

  final ReaderStatusInfo info;
  final ReaderPalette palette;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: palette.secondaryText, fontSize: 12);

    return Container(
      color: palette.background,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: info.percent,
              minHeight: 2,
              color: palette.accent,
              backgroundColor: palette.divider,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      info.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${(info.percent * 100).floor()}%', style: style),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.palette,
    required this.onRetry,
  });

  final String message;
  final ReaderPalette palette;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: palette.secondaryText,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.text),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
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
  static const Duration _appBarAnimationDuration = Duration(milliseconds: 220);

  late final ReaderController _controller;
  late final SettingsController _settings;

  final ItemScrollController _scrollController = ItemScrollController();
  final ItemPositionsListener _positionsListener =
      ItemPositionsListener.create();

  bool _isAppBarVisible = true;
  int? _activeTapPointer;
  Offset? _tapStartPosition;
  Duration? _tapStartTime;
  bool _tapMoved = false;

  bool _isRestoring = false;
  bool _initialRestoreScheduled = false;
  bool _initialPositionRestored = false;

  int _restoreToken = 0;

  bool _hasInteracted = false;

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
    _controller.addListener(_onControllerChanged);
    unawaited(_controller.load());

    _positionsListener.itemPositions.addListener(_onPositionsChanged);
    _settings.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_onSettingsChanged);
    _positionsListener.itemPositions.removeListener(_onPositionsChanged);
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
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

  // -- Controller events ----------------------------------------------------

  void _onControllerChanged() {
    if (_controller.status == ReaderStatus.ready) _scheduleInitialRestore();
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
      persist: _hasInteracted,
    );
  }

  // -- Position restoring ---------------------------------------------------

  void _restoreAnchor(ReadingAnchor anchor, {VoidCallback? onComplete}) {
    final token = ++_restoreToken;
    _isRestoring = true;
    var attempts = 0;

    void attempt() {
      if (token != _restoreToken) return;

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
      onComplete?.call();
    }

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

  void _scheduleInitialRestore() {
    if (_initialRestoreScheduled) return;
    _initialRestoreScheduled = true;

    final anchor = _controller.initialAnchor;
    if (anchor != null && anchor.innerFraction > 0) {
      _restoreAnchor(anchor, onComplete: _markInitialPositionRestored);
    }
  }

  void _markInitialPositionRestored() {
    if (!mounted || _initialPositionRestored) return;
    setState(() => _initialPositionRestored = true);
  }

  void _onSettingsChanged() {
    final key = _currentLayoutKey();
    if (key == _layoutKey) return;
    _layoutKey = key;

    final anchor = _controller.currentAnchor ?? _controller.initialAnchor;
    if (anchor == null || _controller.status != ReaderStatus.ready) return;
    final initialAnchor = _controller.initialAnchor;
    final isInitialPositionPending =
        initialAnchor != null &&
        initialAnchor.innerFraction > 0 &&
        !_initialPositionRestored;
    _restoreAnchor(
      anchor,
      onComplete: isInitialPositionPending
          ? _markInitialPositionRestored
          : null,
    );
  }

  // -- Actions --------------------------------------------------------------

  void _openToc() {
    final parsed = _controller.parsed;
    if (parsed == null || parsed.toc.isEmpty) return;

    showTocSheet(
      context,
      entries: parsed.toc,
      currentIndex: _controller.currentTocIndex,
      onSelected: (entry) {
        _hasInteracted = true;
        _scrollController.jumpTo(index: entry.blockIndex);
      },
    );
  }

  void _openSettings() => showReaderSettingsSheet(context, _settings);

  bool _onUserScroll(UserScrollNotification notification) {
    if (notification.direction != ScrollDirection.idle) _hasInteracted = true;
    return false;
  }

  void _onReaderPointerDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    if (_activeTapPointer != null) {
      _tapMoved = true;
      return;
    }

    _activeTapPointer = event.pointer;
    _tapStartPosition = event.position;
    _tapStartTime = event.timeStamp;
    _tapMoved = false;
  }

  void _onReaderPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activeTapPointer) return;
    if ((event.position - _tapStartPosition!).distance > kTouchSlop) {
      _tapMoved = true;
    }
  }

  void _onReaderPointerUp(PointerUpEvent event) {
    if (event.pointer != _activeTapPointer) return;

    final isTap =
        !_tapMoved && event.timeStamp - _tapStartTime! < kLongPressTimeout;
    _resetReaderPointer();
    if (isTap && mounted) {
      setState(() => _isAppBarVisible = !_isAppBarVisible);
    }
  }

  void _onReaderPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _activeTapPointer) _resetReaderPointer();
  }

  void _resetReaderPointer() {
    _activeTapPointer = null;
    _tapStartPosition = null;
    _tapStartTime = null;
    _tapMoved = false;
  }

  // -- UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _settings]),
      builder: (context, _) {
        final settings = _settings.settings;
        final palette = ReaderPalette.of(settings.theme);

        final overlayStyle = palette.isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark;

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: Scaffold(
            backgroundColor: palette.background,
            body: Stack(
              children: [
                Positioned.fill(child: _buildBody(palette, settings)),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    ignoring: !_isAppBarVisible,
                    child: AnimatedSlide(
                      offset: _isAppBarVisible
                          ? Offset.zero
                          : const Offset(0, -1),
                      duration: _appBarAnimationDuration,
                      curve: Curves.easeInOut,
                      child: ColoredBox(
                        color: palette.background,
                        child: SafeArea(
                          bottom: false,
                          child: SizedBox(
                            height: kToolbarHeight,
                            child: _buildAppBar(palette),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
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
        final initialAnchor = _controller.initialAnchor;
        final isRestoringInitialPosition =
            initialAnchor != null &&
            initialAnchor.innerFraction > 0 &&
            !_initialPositionRestored;

        return Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _maxContentWidth,
                    ),
                    child: Opacity(
                      opacity: isRestoringInitialPosition ? 0 : 1,
                      child: IgnorePointer(
                        ignoring: isRestoringInitialPosition,
                        child: ExcludeSemantics(
                          excluding: isRestoringInitialPosition,
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: _onReaderPointerDown,
                            onPointerMove: _onReaderPointerMove,
                            onPointerUp: _onReaderPointerUp,
                            onPointerCancel: _onReaderPointerCancel,
                            child: NotificationListener<UserScrollNotification>(
                              onNotification: _onUserScroll,
                              child: SelectionArea(
                                child: ScrollablePositionedList.builder(
                                  itemCount: parsed.blocks.length,
                                  itemScrollController: _scrollController,
                                  itemPositionsListener: _positionsListener,
                                  initialScrollIndex:
                                      initialAnchor?.blockIndex ?? 0,
                                  itemBuilder: (context, index) => _buildItem(
                                    parsed,
                                    index,
                                    settings,
                                    palette,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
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
          ),
        );
    }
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
      padding: EdgeInsets.fromLTRB(
        20,
        isFirst ? kToolbarHeight + 16 : 0,
        20,
        isLast ? 64 : 0,
      ),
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

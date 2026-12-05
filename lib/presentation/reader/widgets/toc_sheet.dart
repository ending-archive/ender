import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/models/parsed_book.dart';

Future<void> showTocSheet(
  BuildContext context, {
  required List<TocEntry> entries,
  required int currentIndex,
  required ValueChanged<TocEntry> onSelected,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => _TocSheet(
      entries: entries,
      currentIndex: currentIndex,
      onSelected: (entry) {
        Navigator.of(sheetContext).pop();
        onSelected(entry);
      },
    ),
  );
}

class _TocSheet extends StatefulWidget {
  const _TocSheet({
    required this.entries,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<TocEntry> entries;
  final int currentIndex;
  final ValueChanged<TocEntry> onSelected;

  @override
  State<_TocSheet> createState() => _TocSheetState();
}

class _TocSheetState extends State<_TocSheet> {
  static const double _itemExtent = 52;

  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: math
        .max(0, (widget.currentIndex - 2) * _itemExtent)
        .toDouble(),
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Contents', style: theme.textTheme.titleLarge),
          ),
          Flexible(
            child: ListView.builder(
              controller: _scrollController,
              itemExtent: _itemExtent,
              itemCount: widget.entries.length,
              itemBuilder: (context, index) {
                final entry = widget.entries[index];
                return ListTile(
                  selected: index == widget.currentIndex,
                  contentPadding: EdgeInsets.only(
                    left: 24.0 + entry.depth.clamp(0, 4) * 16.0,
                    right: 24,
                  ),
                  title: Text(
                    entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => widget.onSelected(entry),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

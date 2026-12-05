import 'package:material_ui/material_ui.dart';

import '../../../data/models/parsed_book.dart';
import '../../../data/models/reader_settings.dart';
import '../reader_style.dart';

/// Renders a single [Block] using the current reader settings.
class BlockView extends StatelessWidget {
  const BlockView({
    super.key,
    required this.block,
    required this.settings,
    required this.palette,
  });

  final Block block;
  final ReaderSettings settings;
  final ReaderPalette palette;

  static const Map<int, double> _headingScale = {
    1: 1.6,
    2: 1.4,
    3: 1.25,
    4: 1.15,
    5: 1.05,
    6: 1.0,
  };

  @override
  Widget build(BuildContext context) {
    final fontSize = settings.fontSize;
    final spacing = fontSize * 0.7;
    final base = TextStyle(
      fontFamily: settings.font.family,
      fontSize: fontSize,
      height: settings.lineHeight,
      color: palette.text,
    );

    switch (block.type) {
      case BlockType.divider:
        return Padding(
          padding: EdgeInsets.symmetric(vertical: spacing),
          child: Divider(color: palette.divider, height: 1),
        );

      case BlockType.heading:
        final scale = _headingScale[block.level] ?? 1.0;
        return Padding(
          padding: EdgeInsets.only(top: spacing * 1.2, bottom: spacing * 0.6),
          child: Text.rich(
            _span(
              base.copyWith(
                fontSize: fontSize * scale,
                fontWeight: FontWeight.w700,
                height: (settings.lineHeight - 0.2).clamp(1.15, 2.4).toDouble(),
              ),
            ),
            textAlign: TextAlign.left,
          ),
        );

      case BlockType.quote:
        return Container(
          margin: EdgeInsets.only(bottom: spacing),
          padding: const EdgeInsets.only(left: 14),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: palette.accent, width: 3)),
          ),
          child: Text.rich(
            _span(
              base.copyWith(
                fontStyle: FontStyle.italic,
                color: palette.secondaryText,
              ),
            ),
            textAlign: settings.alignment.textAlign,
          ),
        );

      case BlockType.listItem:
        return Padding(
          padding: EdgeInsets.only(bottom: spacing * 0.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: fontSize * 1.2,
                child: Text('\u2022', style: base),
              ),
              Expanded(
                child: Text.rich(
                  _span(base),
                  textAlign: settings.alignment.textAlign,
                ),
              ),
            ],
          ),
        );

      case BlockType.preformatted:
        return Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: spacing),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.codeBackground,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text.rich(
            _span(
              base.copyWith(
                fontFamily: ReaderFont.mono.family,
                fontSize: fontSize * 0.88,
              ),
            ),
          ),
        );

      case BlockType.paragraph:
        return Padding(
          padding: EdgeInsets.only(bottom: spacing),
          child: Text.rich(
            _span(base),
            textAlign: settings.alignment.textAlign,
          ),
        );
    }
  }

  TextSpan _span(TextStyle style) {
    return TextSpan(
      style: style,
      children: [
        for (final run in block.runs)
          TextSpan(
            text: run.text,
            style: TextStyle(
              fontWeight: run.bold ? FontWeight.w700 : null,
              fontStyle: run.italic ? FontStyle.italic : null,
            ),
          ),
      ],
    );
  }
}

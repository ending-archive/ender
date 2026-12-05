import 'package:material_ui/material_ui.dart';

import '../../data/models/reader_settings.dart';

/// Colors for one reading theme.
@immutable
class ReaderPalette {
  const ReaderPalette({
    required this.background,
    required this.text,
    required this.secondaryText,
    required this.accent,
    required this.divider,
    required this.codeBackground,
    required this.isDark,
  });

  final Color background;
  final Color text;
  final Color secondaryText;
  final Color accent;
  final Color divider;
  final Color codeBackground;
  final bool isDark;

  static const ReaderPalette paper = ReaderPalette(
    background: Color(0xFFFAF8F3),
    text: Color(0xFF222222),
    secondaryText: Color(0xFF6B6B6B),
    accent: Color(0xFF6B4F3A),
    divider: Color(0xFFDAD5C9),
    codeBackground: Color(0xFFEFEBE0),
    isDark: false,
  );

  static const ReaderPalette sepia = ReaderPalette(
    background: Color(0xFFF4ECD8),
    text: Color(0xFF5B4636),
    secondaryText: Color(0xFF8A7360),
    accent: Color(0xFF8B5E34),
    divider: Color(0xFFD9CCAE),
    codeBackground: Color(0xFFE9DEC2),
    isDark: false,
  );

  static const ReaderPalette dark = ReaderPalette(
    background: Color(0xFF121212),
    text: Color(0xFFD6D6D6),
    secondaryText: Color(0xFF8E8E8E),
    accent: Color(0xFFD0A77C),
    divider: Color(0xFF2C2C2C),
    codeBackground: Color(0xFF1E1E1E),
    isDark: true,
  );

  static ReaderPalette of(ReaderThemeMode mode) {
    switch (mode) {
      case ReaderThemeMode.paper:
        return paper;
      case ReaderThemeMode.sepia:
        return sepia;
      case ReaderThemeMode.dark:
        return dark;
    }
  }
}

extension ReaderThemeModeX on ReaderThemeMode {
  String get label => switch (this) {
    ReaderThemeMode.paper => 'Paper',
    ReaderThemeMode.sepia => 'Sepia',
    ReaderThemeMode.dark => 'Dark',
  };
}

extension ReaderFontX on ReaderFont {
  String get label => switch (this) {
    ReaderFont.sans => 'Sans',
    ReaderFont.serif => 'Serif',
    ReaderFont.mono => 'Mono',
  };

  /// Android system font families, so no font assets are required.
  String get family => switch (this) {
    ReaderFont.sans => 'sans-serif',
    ReaderFont.serif => 'serif',
    ReaderFont.mono => 'monospace',
  };
}

extension ReaderAlignmentX on ReaderAlignment {
  String get label => switch (this) {
    ReaderAlignment.left => 'Left',
    ReaderAlignment.justify => 'Justify',
  };

  IconData get icon => switch (this) {
    ReaderAlignment.left => Icons.format_align_left_rounded,
    ReaderAlignment.justify => Icons.format_align_justify_rounded,
  };

  TextAlign get textAlign => switch (this) {
    ReaderAlignment.left => TextAlign.left,
    ReaderAlignment.justify => TextAlign.justify,
  };
}

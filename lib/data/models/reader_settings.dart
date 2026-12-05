import 'dart:math' as math;

import 'package:flutter/foundation.dart';

enum ReaderThemeMode { paper, sepia, dark }

enum ReaderFont { sans, serif, mono }

enum ReaderAlignment { left, justify }

@immutable
class ReaderSettings {
  const ReaderSettings({
    this.theme = ReaderThemeMode.paper,
    this.font = ReaderFont.serif,
    this.alignment = ReaderAlignment.left,
    this.fontSize = defaultFontSize,
    this.lineHeight = defaultLineHeight,
  });

  static const double minFontSize = 12;
  static const double maxFontSize = 32;
  static const double fontSizeStep = 1;
  static const double defaultFontSize = 18;

  static const double minLineHeight = 1.2;
  static const double maxLineHeight = 2.4;
  static const double lineHeightStep = 0.1;
  static const double defaultLineHeight = 1.6;

  static const ReaderSettings defaults = ReaderSettings();

  final ReaderThemeMode theme;
  final ReaderFont font;
  final ReaderAlignment alignment;
  final double fontSize;
  final double lineHeight;

  bool get isDefault => this == defaults;

  ReaderSettings copyWith({
    ReaderThemeMode? theme,
    ReaderFont? font,
    ReaderAlignment? alignment,
    double? fontSize,
    double? lineHeight,
  }) {
    return ReaderSettings(
      theme: theme ?? this.theme,
      font: font ?? this.font,
      alignment: alignment ?? this.alignment,
      fontSize: _clampStep(
        fontSize ?? this.fontSize,
        minFontSize,
        maxFontSize,
        10,
      ),
      lineHeight: _clampStep(
        lineHeight ?? this.lineHeight,
        minLineHeight,
        maxLineHeight,
        10,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'font': font.name,
        'alignment': alignment.name,
        'fontSize': fontSize,
        'lineHeight': lineHeight,
      };

  /// Tolerant parsing: unknown or invalid values fall back to defaults.
  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    return defaults.copyWith(
      theme: ReaderThemeMode.values.asNameMap()[json['theme']],
      font: ReaderFont.values.asNameMap()[json['font']],
      alignment: ReaderAlignment.values.asNameMap()[json['alignment']],
      fontSize: json['fontSize'] is num
          ? (json['fontSize'] as num).toDouble()
          : null,
      lineHeight: json['lineHeight'] is num
          ? (json['lineHeight'] as num).toDouble()
          : null,
    );
  }

  /// Clamps to [min]..[max] and rounds to avoid floating point drift when
  /// stepping (e.g. 1.6 + 0.1 + 0.1 ...).
  static double _clampStep(double v, double min, double max, int precision) {
    final clamped = math.min(max, math.max(min, v));
    final factor = precision.toDouble();
    return (clamped * factor).round() / factor;
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderSettings &&
      other.theme == theme &&
      other.font == font &&
      other.alignment == alignment &&
      other.fontSize == fontSize &&
      other.lineHeight == lineHeight;

  @override
  int get hashCode =>
      Object.hash(theme, font, alignment, fontSize, lineHeight);
}

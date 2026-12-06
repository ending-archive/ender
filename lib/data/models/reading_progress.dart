import 'dart:math' as math;

import 'package:flutter/foundation.dart';

@immutable
class ReadingProgress {
  const ReadingProgress({
    required this.blockIndex,
    required this.innerFraction,
    required this.percent,
    required this.updatedAt,
    this.charOffset,
    this.parserVersion,
    this.bookVersion,
  });

  /// Parser version assumed for progress saved before versions were recorded.
  static const int legacyParserVersion = 1;

  final int blockIndex;
  final double innerFraction;
  final double percent;
  final DateTime updatedAt;

  final int? charOffset;

  /// `BookParser.version` in effect when this position was saved. Null for
  /// progress saved before this was recorded.
  final int? parserVersion;

  /// The catalog `version` of the book when this position was saved.
  final String? bookVersion;

  bool get isFinished => percent >= 0.995;

  /// Whether [blockIndex] and [charOffset] still describe the same place in
  /// the book that is being opened now.
  ///
  /// They stop doing so when the parser output changes or when the book file
  /// was republished; [percent] is the only value that stays meaningful then.
  bool offsetsMatch({
    required int parserVersion,
    required String? bookVersion,
  }) {
    return (this.parserVersion ?? legacyParserVersion) == parserVersion &&
        this.bookVersion == bookVersion;
  }

  Map<String, dynamic> toJson() => {
    'blockIndex': blockIndex,
    'inner': innerFraction,
    'percent': percent,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    if (charOffset != null) 'char': charOffset,
    if (parserVersion != null) 'parser': parserVersion,
    if (bookVersion != null) 'bookVersion': bookVersion,
  };

  static ReadingProgress? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final index = json['blockIndex'];
    if (index is! int || index < 0) return null;
    final timestamp = json['updatedAt'];
    final char = json['char'];
    final parser = json['parser'];
    final bookVersion = json['bookVersion'];

    return ReadingProgress(
      blockIndex: index,
      innerFraction: _unit(json['inner']),
      percent: _unit(json['percent']),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        timestamp is int ? timestamp : 0,
      ),
      charOffset: char is num && char.isFinite && char >= 0
          ? char.toInt()
          : null,
      parserVersion: parser is int ? parser : null,
      bookVersion: bookVersion is String ? bookVersion : null,
    );
  }

  static double _unit(Object? value) {
    final number = value is num ? value.toDouble() : 0.0;
    if (number.isNaN) return 0.0;
    return math.min(1.0, math.max(0.0, number));
  }
}

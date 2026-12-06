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

  final int blockIndex;
  final double innerFraction;
  final double percent;
  final DateTime updatedAt;

  final int? charOffset;
  final int? parserVersion;
  final String? bookVersion;

  bool get isFinished => percent >= 0.995;

  Map<String, dynamic> toJson() => {
    'blockIndex': blockIndex,
    'inner': innerFraction,
    'percent': percent,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    if (charOffset != null) 'char': charOffset,
    if (parserVersion != null) 'parserVersion': parserVersion,
    'bookVersion': bookVersion,
  };

  static ReadingProgress? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final index = json['blockIndex'];
    if (index is! int || index < 0) return null;
    final timestamp = json['updatedAt'];
    final char = json['char'];
    final parserVersion = json['parserVersion'];
    final bookVersion = json['bookVersion'];
    final hasValidBookVersion =
        json.containsKey('bookVersion') &&
        (bookVersion == null || bookVersion is String);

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
      parserVersion: hasValidBookVersion && parserVersion is int
          ? parserVersion
          : null,
      bookVersion: bookVersion is String ? bookVersion : null,
    );
  }

  static double _unit(Object? value) {
    final number = value is num ? value.toDouble() : 0.0;
    if (number.isNaN) return 0.0;
    return math.min(1.0, math.max(0.0, number));
  }
}

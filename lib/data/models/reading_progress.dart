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
  });

  final int blockIndex;
  final double innerFraction;
  final double percent;
  final DateTime updatedAt;

  final int? charOffset;

  bool get isFinished => percent >= 0.995;

  Map<String, dynamic> toJson() => {
    'blockIndex': blockIndex,
    'inner': innerFraction,
    'percent': percent,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    if (charOffset != null) 'char': charOffset,
  };

  static ReadingProgress? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final index = json['blockIndex'];
    if (index is! int || index < 0) return null;
    final timestamp = json['updatedAt'];
    final char = json['char'];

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
    );
  }

  static double _unit(Object? value) {
    final number = value is num ? value.toDouble() : 0.0;
    if (number.isNaN) return 0.0;
    return math.min(1.0, math.max(0.0, number));
  }
}

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Where the reader stopped.
///
/// The position is stored as a *block index* plus a *fraction inside that
/// block*. Both are independent of font size, line height and screen size, so
/// the position survives any layout change with sub-paragraph accuracy.
@immutable
class ReadingProgress {
  const ReadingProgress({
    required this.blockIndex,
    required this.innerFraction,
    required this.percent,
    required this.updatedAt,
  });

  final int blockIndex;

  /// 0..1, how far the viewport top is inside the block at [blockIndex].
  final double innerFraction;

  /// 0..1, overall progress weighted by text length.
  final double percent;
  final DateTime updatedAt;

  bool get isFinished => percent >= 0.995;

  Map<String, dynamic> toJson() => {
        'blockIndex': blockIndex,
        'inner': innerFraction,
        'percent': percent,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  static ReadingProgress? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final index = json['blockIndex'];
    if (index is! int || index < 0) return null;
    final timestamp = json['updatedAt'];

    return ReadingProgress(
      blockIndex: index,
      innerFraction: _unit(json['inner']),
      percent: _unit(json['percent']),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        timestamp is int ? timestamp : 0,
      ),
    );
  }

  static double _unit(Object? value) {
    final number = value is num ? value.toDouble() : 0.0;
    if (number.isNaN) return 0.0;
    return math.min(1.0, math.max(0.0, number));
  }
}

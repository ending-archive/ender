import 'dart:convert';

import 'package:ender/data/repositories/progress_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('does not read progress from the legacy preference key', () async {
    SharedPreferences.setMockInitialValues({
      'reading_progress_v1_7': jsonEncode({
        'blockIndex': 0,
        'inner': 0.5,
        'percent': 0.5,
        'updatedAt': 0,
      }),
    });
    final preferences = await SharedPreferences.getInstance();
    final repository = ProgressRepository(preferences);

    expect(repository.get(7), isNull);
  });
}

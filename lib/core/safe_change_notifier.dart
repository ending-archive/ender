import 'package:flutter/foundation.dart';

/// A [ChangeNotifier] that ignores notifications after disposal, so async
/// callbacks that complete late can never throw.
class SafeChangeNotifier extends ChangeNotifier {
  bool _disposed = false;

  bool get isDisposed => _disposed;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

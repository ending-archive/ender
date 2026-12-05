abstract final class AppConstants {
  /// Base URL every relative path in `books.json` is resolved against.
  static const String baseUrl = 'https://ending-archive.github.io/';
  static const String catalogPath = 'books.json';

  static const Duration catalogTimeout = Duration(seconds: 20);
  static const Duration downloadTimeout = Duration(seconds: 90);
}

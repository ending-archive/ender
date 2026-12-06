abstract final class AppConstants {
  static const String baseUrl = 'https://ending-archive.github.io/';
  static const String catalogPath = 'books.json';

  static const Duration httpConnectTimeout = Duration(seconds: 15);
  static const Duration catalogIdleTimeout = Duration(seconds: 30);
  static const Duration downloadIdleTimeout = Duration(seconds: 30);
}

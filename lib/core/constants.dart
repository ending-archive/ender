abstract final class AppConstants {
  static const String baseUrl = 'https://ending-archive.github.io/';
  static const String catalogPath = 'books.json';

  /// Total time allowed for the (small) catalog request.
  static const Duration catalogTimeout = Duration(seconds: 20);

  /// Time allowed to open a connection and receive response headers.
  static const Duration connectTimeout = Duration(seconds: 15);

  /// Longest pause allowed between two chunks of a download. A slow but
  /// steady download never hits this; a stalled one fails quickly.
  static const Duration idleTimeout = Duration(seconds: 30);
}

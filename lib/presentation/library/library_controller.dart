import '../../core/app_exception.dart';
import '../../core/safe_change_notifier.dart';
import '../../data/models/book.dart';
import '../../data/models/reading_progress.dart';
import '../../data/repositories/book_repository.dart';
import '../../data/repositories/progress_repository.dart';

enum LibraryStatus { loading, ready, error }

enum LibrarySortOrder {
  newestFirst('Newest first'),
  oldestFirst('Oldest first'),
  author('Author'),
  title('Title'),
  lastRead('Last read');

  const LibrarySortOrder(this.label);

  final String label;
}

class LibraryController extends SafeChangeNotifier {
  LibraryController({required this._books, required this._progress});

  final BookRepository _books;
  final ProgressRepository _progress;

  LibraryStatus _status = LibraryStatus.loading;
  List<Book> _items = const [];
  Map<int, ReadingProgress> _progressById = const {};
  String? _errorMessage;
  bool _isOffline = false;
  bool _isLoading = false;
  String _searchQuery = '';
  LibrarySortOrder _sortOrder = LibrarySortOrder.newestFirst;

  LibraryStatus get status => _status;
  List<Book> get books {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _items.where((book) {
      return query.isEmpty ||
          book.title.toLowerCase().contains(query) ||
          book.author.toLowerCase().contains(query);
    }).toList();
    final originalOrder = {
      for (var index = 0; index < _items.length; index++)
        _items[index].id: index,
    };
    filtered.sort((a, b) {
      final comparison = switch (_sortOrder) {
        LibrarySortOrder.newestFirst => _compareDates(
          _addedDate(a),
          _addedDate(b),
          descending: true,
        ),
        LibrarySortOrder.oldestFirst => _compareDates(
          _addedDate(a),
          _addedDate(b),
        ),
        LibrarySortOrder.author => _compareText(a.author, b.author),
        LibrarySortOrder.title => _compareText(a.title, b.title),
        LibrarySortOrder.lastRead => _compareDates(
          _progressById[a.id]?.updatedAt,
          _progressById[b.id]?.updatedAt,
          descending: true,
        ),
      };
      return comparison != 0
          ? comparison
          : originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
    });
    return filtered;
  }

  bool get hasCatalogBooks => _items.isNotEmpty;
  LibrarySortOrder get sortOrder => _sortOrder;
  String? get errorMessage => _errorMessage;

  /// True when the list comes from the saved copy instead of the network.
  bool get isOffline => _isOffline;

  ReadingProgress? progressFor(int bookId) => _progressById[bookId];

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void setSortOrder(LibrarySortOrder order) {
    if (_sortOrder == order) return;
    _sortOrder = order;
    notifyListeners();
  }

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;

    // Only show the full-screen spinner when there is nothing to display yet.
    if (_items.isEmpty) {
      _status = LibraryStatus.loading;
      notifyListeners();
    }

    try {
      final result = await _books.fetchBooks();
      _items = result.books;
      _isOffline = result.fromCache;
      _errorMessage = null;
      _status = LibraryStatus.ready;
    } on AppException catch (error) {
      if (_items.isEmpty) {
        _status = LibraryStatus.error;
        _errorMessage = error.message;
      } else {
        _isOffline = true;
      }
    } finally {
      _isLoading = false;
    }

    _readProgress();
    notifyListeners();
  }

  /// Re-reads saved progress, e.g. after returning from the reader.
  void refreshProgress() {
    _readProgress();
    notifyListeners();
  }

  void _readProgress() {
    final map = <int, ReadingProgress>{};
    for (final book in _items) {
      final progress = _progress.get(book.id);
      if (progress != null) map[book.id] = progress;
    }
    _progressById = map;
  }

  DateTime? _addedDate(Book book) {
    final value = book.added.trim();
    final isoDate = DateTime.tryParse(value);
    if (isoDate != null) return isoDate;

    final match = RegExp(r'^([A-Za-z]+)\s+(\d{1,2}),\s*(\d{4})$')
        .firstMatch(value);
    if (match == null) return null;

    const months = {
      'january': 1,
      'february': 2,
      'march': 3,
      'april': 4,
      'may': 5,
      'june': 6,
      'july': 7,
      'august': 8,
      'september': 9,
      'october': 10,
      'november': 11,
      'december': 12,
    };
    final month = months[match.group(1)!.toLowerCase()];
    if (month == null) return null;
    return DateTime(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(2)!),
    );
  }

  int _compareDates(DateTime? a, DateTime? b, {bool descending = false}) {
    if (a == null || b == null) {
      if (a == null && b == null) return 0;
      return a == null ? 1 : -1;
    }
    final comparison = a.compareTo(b);
    return descending ? -comparison : comparison;
  }

  int _compareText(String a, String b) =>
      a.toLowerCase().compareTo(b.toLowerCase());
}

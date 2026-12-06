import '../../core/app_exception.dart';
import '../../core/safe_change_notifier.dart';
import '../../data/models/book.dart';
import '../../data/models/reading_progress.dart';
import '../../data/repositories/book_repository.dart';
import '../../data/repositories/library_preferences_repository.dart';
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
  LibraryController({
    required this._books,
    required this._progress,
    required LibraryPreferencesRepository preferences,
  }) : _preferences = preferences {
    final savedOrder = preferences.loadSortOrder();
    _sortOrder = LibrarySortOrder.values.firstWhere(
      (order) => order.name == savedOrder,
      orElse: () => LibrarySortOrder.newestFirst,
    );
  }

  final BookRepository _books;
  final ProgressRepository _progress;
  final LibraryPreferencesRepository _preferences;

  LibraryStatus _status = LibraryStatus.loading;
  List<Book> _items = const [];
  Map<int, ReadingProgress> _progressById = const {};
  String? _errorMessage;
  bool _isOffline = false;
  bool _isLoading = false;
  String _searchQuery = '';
  LibrarySortOrder _sortOrder = LibrarySortOrder.newestFirst;
  List<Book>? _cachedBooks;

  LibraryStatus get status => _status;
  List<Book> get books {
    final cachedBooks = _cachedBooks;
    if (cachedBooks != null) return cachedBooks;

    final query = _searchQuery.trim().toLowerCase();
    final filtered = _items.where((book) {
      return query.isEmpty ||
          book.title.toLowerCase().contains(query) ||
          book.author.toLowerCase().contains(query);
    }).toList();
    final addedDates = {
      for (final book in _items)
        if (_sortOrder == LibrarySortOrder.newestFirst ||
            _sortOrder == LibrarySortOrder.oldestFirst)
          book.id: book.addedDate,
    };
    final originalOrder = {
      for (var index = 0; index < _items.length; index++)
        _items[index].id: index,
    };
    filtered.sort((a, b) {
      final comparison = switch (_sortOrder) {
        LibrarySortOrder.newestFirst => _compareDates(
          addedDates[a.id],
          addedDates[b.id],
          descending: true,
        ),
        LibrarySortOrder.oldestFirst => _compareDates(
          addedDates[a.id],
          addedDates[b.id],
        ),
        LibrarySortOrder.author => _compareText(a.author, b.author),
        LibrarySortOrder.title => _compareText(a.title, b.title),
        LibrarySortOrder.lastRead => _compareDates(
          _progressById[a.id]?.updatedAt,
          _progressById[b.id]?.updatedAt,
          descending: true,
        ),
      };
      if (comparison != 0) return comparison;
      if (_sortOrder == LibrarySortOrder.author) {
        final titleComparison = _compareText(a.title, b.title);
        if (titleComparison != 0) return titleComparison;
      }
      return originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
    });
    _cachedBooks = filtered;
    return filtered;
  }

  bool get hasCatalogBooks => _items.isNotEmpty;
  List<Book> get catalogBooks => _items;
  LibrarySortOrder get sortOrder => _sortOrder;
  String? get errorMessage => _errorMessage;

  bool get isOffline => _isOffline;

  ReadingProgress? progressFor(int bookId) => _progressById[bookId];

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _invalidateBooksCache();
    notifyListeners();
  }

  Future<void> setSortOrder(LibrarySortOrder order) async {
    if (_sortOrder == order) return;
    final previousOrder = _sortOrder;
    _sortOrder = order;
    _invalidateBooksCache();
    notifyListeners();
    try {
      await _preferences.saveSortOrder(order.name);
    } on Object {
      _sortOrder = previousOrder;
      _invalidateBooksCache();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;

    if (_items.isEmpty) {
      _status = LibraryStatus.loading;
      notifyListeners();
    }

    try {
      final result = await _books.fetchBooks();
      _items = result.books;
      _invalidateBooksCache();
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
    _invalidateBooksCache();
  }

  void _invalidateBooksCache() => _cachedBooks = null;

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

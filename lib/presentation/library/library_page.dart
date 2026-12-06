import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_dependencies.dart';
import '../../data/models/book.dart';
import '../reader/reader_page.dart';
import 'library_controller.dart';
import 'widgets/book_card.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final LibraryController _controller;
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  Future<int>? _storageUsage;
  final Map<int, bool?> _downloadedById = {};
  final Set<int> _downloadingBooks = {};
  final Map<int, double?> _downloadProgressById = {};

  int _statusGeneration = 0;

  @override
  void initState() {
    super.initState();
    _controller = LibraryController(
      books: widget.dependencies.books,
      progress: widget.dependencies.progress,
      preferences: widget.dependencies.libraryPreferences,
    );
    unawaited(_loadLibrary());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _controller.setSearchQuery('');
      }
    });
  }

  void _showUnsupported(Book book) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${book.title} is in a format that is not supported yet.',
        ),
      ),
    );
  }

  Future<void> _openBook(Book book) async {
    if (!book.isSupported) {
      _showUnsupported(book);
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderPage(book: book, dependencies: widget.dependencies),
      ),
    );
    if (mounted) {
      _controller.refreshProgress();
      await _refreshDownloadStatuses();
    }
  }

  Future<void> _loadLibrary() async {
    await _controller.load();
    await _refreshDownloadStatuses();
  }

  Future<void> _refreshDownloadStatuses() async {
    final books = _controller.catalogBooks
        .where((book) => book.isSupported)
        .toList();
    if (books.isEmpty || !mounted) return;
    final generation = ++_statusGeneration;

    setState(() {
      for (final book in books) {
        _downloadedById.putIfAbsent(book.id, () => null);
      }
    });

    Object? firstError;
    final statuses = <int, bool>{};
    await Future.wait(
      books.map((book) async {
        try {
          statuses[book.id] = await widget.dependencies.files.isDownloaded(
            book,
          );
        } on Object catch (error) {
          firstError ??= error;
          statuses[book.id] = false;
        }
      }),
    );
    if (!mounted) return;

    final isStale = generation != _statusGeneration;
    setState(() {
      for (final entry in statuses.entries) {
        if (_downloadingBooks.contains(entry.key)) continue;
        if (isStale && _downloadedById[entry.key] != null) continue;
        _downloadedById[entry.key] = entry.value;
      }
    });
    if (firstError != null && !isStale) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not check downloaded books: $firstError'),
        ),
      );
    }
  }

  Future<void> _downloadBook(Book book) async {
    if (!book.isSupported) {
      _showUnsupported(book);
      return;
    }
    if (_downloadingBooks.contains(book.id) ||
        _downloadedById[book.id] == true) {
      return;
    }

    _statusGeneration++;
    setState(() {
      _downloadingBooks.add(book.id);
      _downloadProgressById[book.id] = null;
    });
    try {
      await widget.dependencies.files.download(
        book,
        onProgress: (receivedBytes, totalBytes) {
          if (!mounted) return;
          final progress = totalBytes == null || totalBytes <= 0
              ? null
              : (receivedBytes / totalBytes).clamp(0.0, 1.0).toDouble();
          if (_downloadProgressById[book.id] == progress) return;
          setState(() => _downloadProgressById[book.id] = progress);
        },
      );
      if (!mounted) return;
      _statusGeneration++;
      setState(() => _downloadedById[book.id] = true);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Downloaded ${book.title}.')));
      if (_storageUsage != null) _refreshStorageUsage();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not download ${book.title}: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloadingBooks.remove(book.id);
          _downloadProgressById.remove(book.id);
        });
      }
    }
  }

  Future<void> _setSortOrder(LibrarySortOrder order) async {
    try {
      await _controller.setSortOrder(order);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save sort preference: $error')),
      );
    }
  }

  void _refreshStorageUsage() {
    setState(() {
      _storageUsage = widget.dependencies.files.getStorageUsage();
    });
  }

  Future<void> _confirmRemoveDownloads() async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Remove downloads?'),
        content: const Text(
          'Downloaded books will be removed from this device. You can '
          'download them again from their book cards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove downloads'),
          ),
        ],
      ),
    );
    if (shouldRemove != true || !mounted) return;

    _statusGeneration++;
    try {
      final removedFiles = await widget.dependencies.files.removeDownloads();
      if (!mounted) return;
      _statusGeneration++;
      _refreshStorageUsage();
      setState(() {
        for (final book in _controller.catalogBooks) {
          if (book.isSupported) _downloadedById[book.id] = false;
        }
      });
      _scaffoldKey.currentState?.closeDrawer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removedFiles == 0
                ? 'There were no downloads to remove.'
                : 'Downloaded books removed.',
          ),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      _refreshStorageUsage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove downloads: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
        key: _scaffoldKey,
        appBar: AppBar(
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search books',
                    border: InputBorder.none,
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: _controller.setSearchQuery,
                )
              : Row(
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    const SizedBox(width: 8),
                    const Text('Ender'),
                  ],
                ),
          actions: [
            PopupMenuButton<LibrarySortOrder>(
              tooltip: 'Sort library',
              initialValue: _controller.sortOrder,
              onSelected: _setSortOrder,
              itemBuilder: (context) => [
                for (final order in LibrarySortOrder.values)
                  PopupMenuItem(
                    value: order,
                    child: Row(
                      children: [
                        Expanded(child: Text(order.label)),
                        if (order == _controller.sortOrder)
                          const Icon(Icons.check_rounded, size: 18),
                      ],
                    ),
                  ),
              ],
              icon: const Icon(Icons.sort_rounded),
            ),
            IconButton(
              tooltip: _isSearching ? 'Close search' : 'Search library',
              onPressed: _toggleSearch,
              icon: Icon(_isSearching ? Icons.close_rounded : Icons.search),
            ),
          ],
        ),
        drawer: _buildDrawer(),
        onDrawerChanged: (isOpened) {
          if (isOpened) _refreshStorageUsage();
        },
        body: RefreshIndicator(
          onRefresh: _loadLibrary,
          child: _buildContent(context),
        ),
      ),
    );
  }

  Widget _buildDrawer() {
    final scheme = Theme.of(context).colorScheme;
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 16, 20),
              child: Row(
                children: [
                  Icon(Icons.auto_stories_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Text(
                    'Library options',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: ListTile(
                  leading: Icon(Icons.storage_rounded, color: scheme.primary),
                  title: const Text('Storage used'),
                  subtitle: _buildStorageUsage(),
                  trailing: IconButton(
                    tooltip: 'Refresh storage usage',
                    onPressed: _refreshStorageUsage,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
              ),
            ),
            const Divider(height: 24),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: const Text('Remove downloads'),
              subtitle: const Text('Free up space on this device'),
              onTap: _confirmRemoveDownloads,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageUsage() {
    final future = _storageUsage;
    if (future == null) return const Text('Open to check storage');

    return FutureBuilder<int>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Could not read storage usage');
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator();
        }
        return Text('${_formatStorage(snapshot.data!)} is used');
      },
    );
  }

  String _formatStorage(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var size = bytes.toDouble();
    var unitIndex = -1;
    do {
      size /= 1024;
      unitIndex++;
    } while (size >= 1024 && unitIndex < units.length - 1);
    return '${size.toStringAsFixed(1)} ${units[unitIndex]}';
  }

  Widget _buildContent(BuildContext context) {
    final controller = _controller;
    final books = controller.books;
    final hasBooks = controller.hasCatalogBooks;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (controller.isOffline && hasBooks)
          const SliverToBoxAdapter(child: _OfflineBanner()),
        if (controller.status == LibraryStatus.loading && !hasBooks)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (controller.status == LibraryStatus.error && !hasBooks)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _ErrorView(
              message: controller.errorMessage ?? 'Something went wrong.',
              onRetry: controller.load,
            ),
          )
        else if (!hasBooks)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('There are no books yet.')),
          )
        else if (books.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('No books match your search.')),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 200,
                childAspectRatio: 0.56,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
              ),
              itemCount: books.length,
              itemBuilder: (context, index) {
                final book = books[index];
                return BookCard(
                  book: book,
                  progress: controller.progressFor(book.id),
                  onTap: () => _openBook(book),
                  isDownloaded: _downloadedById[book.id],
                  isDownloading: _downloadingBooks.contains(book.id),
                  downloadProgress: _downloadProgressById[book.id],
                  onDownload: () => _downloadBook(book),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Offline. Showing your saved library.',
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

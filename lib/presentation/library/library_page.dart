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

  @override
  void initState() {
    super.initState();
    _controller = LibraryController(
      books: widget.dependencies.books,
      progress: widget.dependencies.progress,
    )..load();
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

  Future<void> _openBook(Book book) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ReaderPage(book: book, dependencies: widget.dependencies),
      ),
    );
    if (mounted) _controller.refreshProgress();
  }

  void _refreshStorageUsage() {
    setState(() => _storageUsage = widget.dependencies.files.getStorageUsage());
  }

  Future<void> _confirmRemoveDownloads() async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Remove downloads?'),
        content: const Text(
          'Downloaded books will be removed from this device. You can '
          'download them again by opening a book.',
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

    try {
      final removedFiles = await widget.dependencies.files.removeDownloads();
      if (!mounted) return;
      _refreshStorageUsage();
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
              : const Text('Ending Archive'),
          actions: [
            PopupMenuButton<LibrarySortOrder>(
              tooltip: 'Sort library',
              initialValue: _controller.sortOrder,
              onSelected: _controller.setSortOrder,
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
          onRefresh: _controller.load,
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

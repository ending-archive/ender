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
  late final LibraryController _controller;
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => Scaffold(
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
        body: RefreshIndicator(
          onRefresh: _controller.load,
          child: _buildContent(context),
        ),
      ),
    );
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
            padding: const EdgeInsets.all(16),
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

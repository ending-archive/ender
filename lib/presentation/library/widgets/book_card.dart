import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/book.dart';
import '../../../data/models/reading_progress.dart';

class BookCard extends StatelessWidget {
  const BookCard({
    super.key,
    required this.book,
    required this.progress,
    required this.onTap,
    required this.isDownloaded,
    required this.isDownloading,
    required this.downloadProgress,
    required this.onDownload,
  });

  final Book book;
  final ReadingProgress? progress;
  final VoidCallback onTap;
  final bool? isDownloaded;
  final bool isDownloading;
  final double? downloadProgress;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = progress?.percent ?? 0;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Cover(url: book.coverUrl),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                    stops: [0.35, 1],
                  ),
                ),
              ),
            ),
            if (progress?.isFinished ?? false)
              Positioned(
                top: 10,
                left: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Finished',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (book.isSupported)
              Positioned(
                top: 6,
                right: 6,
                child: _DownloadControl(
                  isDownloaded: isDownloaded,
                  isDownloading: isDownloading,
                  progress: downloadProgress,
                  onDownload: onDownload,
                ),
              )
            else
              const Positioned(top: 10, right: 10, child: _UnsupportedBadge()),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                  if (book.added.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      book.formattedAdded,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (percent > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(value: percent, minHeight: 3),
              ),
          ],
        ),
      ),
    );
  }
}

class _UnsupportedBadge extends StatelessWidget {
  const _UnsupportedBadge();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Unsupported format',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block_rounded, size: 14, color: Colors.white),
              const SizedBox(width: 4),
              Text(
                'Unsupported',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DownloadControl extends StatelessWidget {
  const _DownloadControl({
    required this.isDownloaded,
    required this.isDownloading,
    required this.progress,
    required this.onDownload,
  });

  final bool? isDownloaded;
  final bool isDownloading;
  final double? progress;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final currentProgress = progress;
    if (isDownloading || isDownloaded == null) {
      return Semantics(
        label: isDownloading
            ? currentProgress == null
                  ? 'Downloading book'
                  : 'Downloading book: ${(currentProgress * 100).round()}%'
            : 'Checking download status',
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: CircularProgressIndicator(
              value: isDownloading ? progress : null,
              strokeWidth: 2,
              constraints: BoxConstraints.tightFor(width: 20, height: 20),
            ),
          ),
        ),
      );
    }

    if (isDownloaded!) {
      return Tooltip(
        message: 'Downloaded',
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.black54,
            shape: BoxShape.circle,
          ),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.download_done_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: 'Download book',
      onPressed: onDownload,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
      ),
      icon: const Icon(Icons.download_rounded),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url});

  final Uri? url;

  @override
  Widget build(BuildContext context) {
    final uri = url;
    if (uri == null) return const _CoverPlaceholder();

    return CachedNetworkImage(
      imageUrl: uri.toString(),
      fit: BoxFit.cover,
      width: double.infinity,
      memCacheWidth: 400,
      placeholder: (context, url) => const _CoverPlaceholder(),
      errorWidget: (context, url, error) => const _CoverPlaceholder(),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.menu_book_rounded, size: 40, color: scheme.outline),
      ),
    );
  }
}

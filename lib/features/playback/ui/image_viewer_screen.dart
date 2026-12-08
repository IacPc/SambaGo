/// Section 4.4.3's built-in image viewer.
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/core/result.dart';
import 'package:samba_go/features/playback/application/image_gallery.dart';
import 'package:samba_go/features/shared/failure_messages.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Swipes through the images in a folder.
///
/// Section 4.4.3's SHOULD: "swipe through the images in the current folder,
/// pinch-zoom, prefetch neighbours, honour EXIF orientation, decode HEIC
/// where the platform supports it."
///
/// Three of those four need no code here. Swiping is a [PageView];
/// pinch-zoom is an [InteractiveViewer]; EXIF orientation is applied by
/// Flutter's own decoder, which `exif_orientation_test.dart` pins because the
/// viewer silently depends on it. Prefetching is [ImageGallery]'s.
///
/// Pushed with [Navigator.push] rather than registered as a route, because a
/// gallery is a live object with an open connection and a cache behind it. A
/// go_router path would have to encode the folder, the selection and the
/// session, and a cold launch of that URL could not rebuild any of them.
class ImageViewerScreen extends StatefulWidget {
  /// Creates the viewer over [gallery].
  const new({required this.gallery, super.key});

  /// The images to swipe through.
  final ImageGallery gallery;

  /// Opens the viewer.
  static Future<void> push(BuildContext context, ImageGallery gallery) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => ImageViewerScreen(gallery: gallery),
        ),
      );

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final PageController _controller = PageController(
    initialPage: widget.gallery.initialIndex,
  );
  late int _index = widget.gallery.initialIndex;
  var _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    widget.gallery.prefetchAround(_index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPage(int index) {
    setState(() => _index = index);
    widget.gallery.prefetchAround(index);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final gallery = widget.gallery;
    final current = gallery.images[_index];

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _chromeVisible
          ? AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text(
                current.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              // Not "3 of 41" in the title: a long filename and a counter in
              // one line truncate the name, which is the more useful of the
              // two.
              bottom: gallery.length > 1
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(20),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          l10n.viewerOf(_index + 1, gallery.length),
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  : null,
            )
          : null,
      body: PageView.builder(
        controller: _controller,
        onPageChanged: _onPage,
        itemCount: gallery.length,
        itemBuilder: (context, index) => _Page(
          key: ValueKey(gallery.images[index].name),
          gallery: gallery,
          index: index,
          onTap: () => setState(() => _chromeVisible = !_chromeVisible),
        ),
      ),
    );
  }
}

/// One image, fetched on demand and zoomable.
class _Page extends StatefulWidget {
  const new({
    required this.gallery,
    required this.index,
    required this.onTap,
    super.key,
  });

  final ImageGallery gallery;
  final int index;
  final VoidCallback onTap;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late Future<Result<String>> _file;

  @override
  void initState() {
    super.initState();
    _file = widget.gallery.fileFor(widget.index);
  }

  void _retry() {
    // A block body, not an arrow: `=> _file = future` *returns* the future,
    // and setState asserts when its callback returns one. With the arrow the
    // assignment still happened but the frame was never rebuilt, so the
    // button looked inert -- which is how the widget test found it.
    final next = widget.gallery.fileFor(widget.index);
    setState(() {
      _file = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final image = widget.gallery.images[widget.index];

    return FutureBuilder<Result<String>>(
      future: _file,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  Formatters.fileSize(image.entry.size),
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          );
        }
        return switch (snapshot.data!) {
          // Section 8's semantic labels. Found by the accessibility audit:
          // the photo is tappable -- that is how the toolbar is hidden -- and
          // had no label at all, so a screen reader announced "image" and
          // left the user with no idea which photo or what a tap would do.
          //
          // `MergeSemantics` is load-bearing. A `Semantics` label wrapping a
          // `GestureDetector` produces *two* nodes -- the label on the outer
          // and the tap action on the inner -- and a screen reader activates
          // the one with the action, which is still the unlabelled one. The
          // audit caught that too, on the second attempt at this fix.
          Ok(:final value) => MergeSemantics(
            child: Semantics(
              label: l10n.viewerImageLabel(
                widget.gallery.images[widget.index].name,
              ),
              hint: l10n.viewerToggleChrome,
              image: true,
              child: GestureDetector(
                onTap: widget.onTap,
                child: InteractiveViewer(
                  // 1 to 5x. Below 1 the image would shrink inside a
                  // black page, which reads as a rendering bug rather
                  // than a zoom.
                  maxScale: 5,
                  child: Center(
                    child: Image.file(
                      File(value),
                      fit: BoxFit.contain,
                      // Flutter's decoder applies the EXIF orientation
                      // tag, so a portrait photo from a phone arrives
                      // upright with no work here. Pinned by
                      // exif_orientation_test.dart.
                      errorBuilder: (context, error, stack) =>
                          _Failed(message: l10n.viewerFailed, onRetry: _retry),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Err(:final failure) => _Failed(
            message: FailureMessages.of(l10n, failure).title,
            onRetry: _retry,
          ),
        };
      },
    );
  }
}

class _Failed extends StatelessWidget {
  const new({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.broken_image_outlined,
              size: 48,
              color: Colors.white54,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            TextButton(onPressed: onRetry, child: Text(l10n.viewerRetry)),
          ],
        ),
      ),
    );
  }
}

/// A thumbnail that loads when it appears and cancels when it leaves.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/thumbnails/application/thumbnail_providers.dart';
import 'package:samba_go/features/thumbnails/domain/thumbnail_request.dart';
import 'package:samba_go/smb/cancel_token.dart';
import 'package:samba_go/smb/smb_repository.dart';

/// Shows a file's thumbnail, falling back to [placeholder].
///
/// Stateful, and that is the requirement rather than an implementation
/// detail: section 4.2 asks to "cancel when the tile scrolls off-screen", and
/// a widget's `dispose` is the only place that event is observable. A
/// `FutureProvider` keyed on the request would keep fetching for tiles the
/// user has already flung past, and the tiles now on screen would wait behind
/// them.
class ThumbnailImage extends ConsumerStatefulWidget {
  /// Creates a thumbnail.
  const new({
    required this.request,
    required this.session,
    required this.placeholder,
    required this.size,
    super.key,
  });

  /// Which file.
  final ThumbnailRequest request;

  /// A session already bound to the file's share.
  final SmbRepository session;

  /// What to show while loading, and when there is no thumbnail to be had.
  ///
  /// Not a spinner: a grid of sixty spinners is noise, and most tiles resolve
  /// to "no thumbnail" anyway. The type icon is the honest resting state.
  final Widget placeholder;

  /// The side of the square to fill.
  final double size;

  @override
  ConsumerState<ThumbnailImage> createState() => _ThumbnailImageState();
}

class _ThumbnailImageState extends ConsumerState<ThumbnailImage> {
  CancelToken? _cancel;
  Thumbnail? _thumbnail;
  var _done = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(ThumbnailImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A recycled tile: the element stayed and the file changed. Without this
    // the grid would show the previous file's picture under the new name,
    // which is the classic recycled-view bug.
    if (oldWidget.request != widget.request) {
      _cancel?.cancel();
      _thumbnail = null;
      _done = false;
      _start();
    }
  }

  void _start() {
    final cancel = CancelToken(debugLabel: 'thumbnail');
    _cancel = cancel;
    final loader = ref.read(thumbnailLoaderProvider);
    unawaited(
      loader.load(widget.request, session: widget.session, cancel: cancel).then(
        (found) {
          if (!mounted || cancel.isCancelled) return;
          setState(() {
            _thumbnail = found;
            _done = true;
          });
        },
      ),
    );
  }

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thumbnail = _thumbnail;
    if (thumbnail == null) {
      // The same widget whether loading or finished without one, so a tile
      // does not flicker from icon to icon as a fetch resolves to nothing.
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Center(child: widget.placeholder),
      );
    }

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: RotatedBox(
          // The EXIF thumbnail is a standalone JPEG with no orientation tag,
          // so the rotation has to be applied here. Without it every portrait
          // photo in the grid sits on its side.
          quarterTurns: thumbnail.quarterTurns,
          child: Image.memory(
            thumbnail.bytes,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            // The grid is already the user's own photos; a fade on each tile
            // as it resolves makes scrolling feel slower than it is.
            gaplessPlayback: true,
            errorBuilder: (context, error, stack) =>
                Center(child: widget.placeholder),
          ),
        ),
      ),
    );
  }

  /// Whether a load has finished, for tests.
  @visibleForTesting
  bool get isDone => _done;
}

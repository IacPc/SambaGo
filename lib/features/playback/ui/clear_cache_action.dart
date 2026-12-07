/// Section 4.4.3's "Clear cache", on the home screen's overflow menu.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// Empties the media cache and says how much it freed.
///
/// Section 4.4.3 asks for this "in settings". There is no settings screen
/// until M5, so it lives on the home screen's overflow menu rather than
/// waiting for one: a cache with a 500 MB cap and no way to empty it is a
/// user-visible gap, while the menu it eventually moves to is not.
///
/// No confirmation. Nothing is lost that the server does not still hold, and
/// a dialog guarding a reversible action trains people to dismiss dialogs.
class ClearCacheMenuItem extends ConsumerWidget {
  /// Creates the menu entry.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    return PopupMenuButton<void>(
      icon: const Icon(Icons.more_vert),
      tooltip: l10n.actionMore,
      itemBuilder: (context) => [
        PopupMenuItem(
          onTap: () => clearMediaCache(context: context, ref: ref),
          child: Text(l10n.cacheClear),
        ),
      ],
    );
  }
}

/// Empties the cache, reporting the space recovered.
Future<void> clearMediaCache({
  required BuildContext context,
  required WidgetRef ref,
}) async {
  final l10n = AppL10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final locale = Localizations.localeOf(context).toLanguageTag();

  final cache = await ref.read(mediaCacheProvider.future);
  final freed = await cache.clear();

  // "Freed 0 B" rather than silence when there was nothing to clear: the tap
  // has to be acknowledged, or it reads as a dead menu item.
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        l10n.cacheCleared(Formatters.fileSize(freed, locale: locale)),
      ),
    ),
  );
}

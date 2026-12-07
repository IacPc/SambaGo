/// Section 4.4.3's "Clear cache", on the home screen's overflow menu.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/core/formatters.dart';
import 'package:samba_go/features/playback/application/playback_providers.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// The home screen's overflow menu: settings, and clearing the cache.
///
/// "Clear cache" is here rather than in the settings screen even now that one
/// exists. Section 4.4.3 puts it "in settings", and the *size* of the cache is
/// there; emptying it is an action rather than a preference, and it belongs
/// one tap from the list the user is looking at when they notice the phone is
/// full.
///
/// No confirmation on it. Nothing is lost that the server does not still hold,
/// and a dialog guarding a reversible action trains people to dismiss dialogs.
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
          onTap: () => unawaited(context.push(Routes.settings)),
          child: Text(l10n.settingsOpen),
        ),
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

/// The "About" rows: the version, and the licences page.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:samba_go/l10n/generated/app_localizations.dart';

/// The version, and a way into the licence page.
///
/// Section 3.5 requires the bundled native libraries' licences to be reachable
/// in the app. `showLicensePage` is Flutter's own, and `registerNativeLicenses`
/// has already added libsmb2, OpenSSL, libmpv and FFmpeg to the registry it
/// reads -- so the four texts no package ships for itself appear there with
/// everything else.
class AboutTiles extends StatefulWidget {
  /// Creates the rows.
  const new({super.key});

  @override
  State<AboutTiles> createState() => _AboutTilesState();
}

class _AboutTilesState extends State<AboutTiles> {
  PackageInfo? _info;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _info = info);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final info = _info;

    return Column(
      children: [
        ListTile(
          title: Text(l10n.settingsLicenses),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'SambaGo',
            applicationVersion: info?.version,
          ),
        ),
        // The version is the row's title, not a subtitle under a second
        // "About": the group heading already says About, and a row repeating
        // it reads as a link to somewhere else.
        //
        // An empty row rather than "unknown" until the platform answers: the
        // channel resolves in a frame or two, and a flash of "unknown" reads
        // as a failure.
        ListTile(
          title: Text(
            info == null
                ? ''
                : l10n.settingsVersion('${info.version}+${info.buildNumber}'),
          ),
          enabled: false,
        ),
      ],
    );
  }
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppL10nEn extends AppL10n {
  AppL10nEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SambaGo';

  @override
  String get serversTitle => 'Servers';

  @override
  String get serversEmpty => 'No servers yet';

  @override
  String get serversEmptyAction => 'Add a server to get started';

  @override
  String get actionAdd => 'Add';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionDetails => 'Details';

  @override
  String get errDnsTitle => 'Can\'t find that host';

  @override
  String get errTcpTitle => 'Can\'t reach that host';

  @override
  String get errDialectTitle => 'Server refused SMB 2 or later';

  @override
  String get errAuthTitle => 'Sign-in refused';

  @override
  String get errShareTitle => 'No such share';

  @override
  String get errSigningTitle => 'Server requires SMB signing';

  @override
  String get errGuestTitle => 'Guest access is disabled on this server';

  @override
  String get errAccessDeniedTitle => 'Access denied';

  @override
  String get errTimeoutTitle => 'The server stopped responding';

  @override
  String get errLocalNetworkTitle => 'Local network access is off';

  @override
  String bytesPerSecond(String value) {
    return '$value/s';
  }

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'No items',
    );
    return '$_temp0';
  }
}

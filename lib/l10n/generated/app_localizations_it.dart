// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppL10nIt extends AppL10n {
  AppL10nIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'SambaGo';

  @override
  String get serversTitle => 'Server';

  @override
  String get serversEmpty => 'Nessun server';

  @override
  String get serversEmptyAction => 'Aggiungi un server per iniziare';

  @override
  String get actionAdd => 'Aggiungi';

  @override
  String get actionRetry => 'Riprova';

  @override
  String get actionCancel => 'Annulla';

  @override
  String get actionDetails => 'Dettagli';

  @override
  String get errDnsTitle => 'Host non trovato';

  @override
  String get errTcpTitle => 'Host non raggiungibile';

  @override
  String get errDialectTitle => 'Il server rifiuta SMB 2 o successivi';

  @override
  String get errAuthTitle => 'Accesso rifiutato';

  @override
  String get errShareTitle => 'Condivisione inesistente';

  @override
  String get errSigningTitle => 'Il server richiede la firma SMB';

  @override
  String get errGuestTitle => 'L\'accesso guest e\' disattivato sul server';

  @override
  String get errAccessDeniedTitle => 'Accesso negato';

  @override
  String get errTimeoutTitle => 'Il server non risponde piu\'';

  @override
  String get errLocalNetworkTitle => 'Accesso alla rete locale disattivato';

  @override
  String bytesPerSecond(String value) {
    return '$value/s';
  }

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementi',
      one: '1 elemento',
      zero: 'Nessun elemento',
    );
    return '$_temp0';
  }
}

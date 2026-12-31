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
  String get actionAdd => 'Aggiungi';

  @override
  String get actionCancel => 'Annulla';

  @override
  String get actionClose => 'Chiudi';

  @override
  String get actionDelete => 'Elimina';

  @override
  String get actionDetails => 'Dettagli';

  @override
  String get actionEdit => 'Modifica';

  @override
  String get actionRetry => 'Riprova';

  @override
  String get actionSave => 'Salva';

  @override
  String get stateLoading => 'Caricamento…';

  @override
  String get errorDetailsTitle => 'Dettagli tecnici';

  @override
  String get serversTitle => 'Server';

  @override
  String get serversEmpty => 'Nessun server';

  @override
  String get serversEmptyAction => 'Aggiungi un server per iniziare';

  @override
  String get serversAdd => 'Aggiungi server';

  @override
  String get serversEdit => 'Modifica server';

  @override
  String get serversLoadFailed =>
      'Non è stato possibile leggere i server salvati';

  @override
  String get serverGuestBadge => 'Ospite';

  @override
  String serverDeleteTitle(String name) {
    return 'Eliminare $name?';
  }

  @override
  String get serverDeleteBody =>
      'Rimuove il server salvato e la sua password da questo dispositivo. Sul server non viene modificato nulla.';

  @override
  String serverDeleted(String name) {
    return '$name eliminato';
  }

  @override
  String get formNewServer => 'Nuovo server';

  @override
  String get formDisplayName => 'Nome visualizzato';

  @override
  String get formDisplayNameHelp =>
      'Facoltativo. Se vuoto viene usato l\'indirizzo.';

  @override
  String get formHost => 'Indirizzo';

  @override
  String get formHostHelp => 'Un nome, un nome .local o un indirizzo IP';

  @override
  String get formPort => 'Porta';

  @override
  String get formPortHelp =>
      '445, a meno che il server non sia configurato diversamente';

  @override
  String get formDomain => 'Dominio o gruppo di lavoro';

  @override
  String get formDomainHelp => 'Facoltativo. Lo richiedono solo alcuni server.';

  @override
  String get formUsername => 'Nome utente';

  @override
  String get formPassword => 'Password';

  @override
  String get formPasswordKept => 'Salvata. Lascia vuoto per non cambiarla.';

  @override
  String get formPasswordNotSaved =>
      'Nessun portachiavi in esecuzione: questa password non può essere salvata. SambaGo te la chiederà a ogni connessione. Installa o attiva un portachiavi (GNOME Keyring, oppure KWallet con la compatibilità Secret Service) per farla ricordare.';

  @override
  String get passwordPromptAction => 'Inserisci la password';

  @override
  String passwordPromptTitle(String server) {
    return 'Password per $server';
  }

  @override
  String get passwordPromptHelp =>
      'Usata finché non chiudi SambaGo. Non viene salvata.';

  @override
  String get passwordPromptConnect => 'Connetti';

  @override
  String get formUseGuest => 'Connetti come ospite';

  @override
  String get formUseGuestHelp => 'Senza nome utente né password';

  @override
  String get formDefaultShare => 'Condivisione predefinita';

  @override
  String get formDefaultShareHelp =>
      'Facoltativo. Apre subito questa condivisione.';

  @override
  String get formSectionConnection => 'Connessione';

  @override
  String get formSectionCredentials => 'Accesso';

  @override
  String get formSectionSecurity => 'Sicurezza';

  @override
  String get formMinimumDialect => 'Versione SMB minima';

  @override
  String get formDialectSmb2 => 'SMB 2.0.2 e successivi';

  @override
  String get formDialectSmb3 => 'Solo SMB 3';

  @override
  String get formSigning => 'Richiedi la firma';

  @override
  String get formSigningHelp => 'Consigliato. Windows 11 Pro la richiede.';

  @override
  String get formSigningGuestHelp =>
      'Una sessione ospite non ha una chiave per firmare, quindi questa opzione non si applica.';

  @override
  String get formEncryption => 'Richiedi la cifratura SMB 3';

  @override
  String get formEncryptionHelp =>
      'Più lenta, ma nasconde il contenuto dei file sulla rete.';

  @override
  String get formShowAdminShares => 'Mostra le condivisioni amministrative';

  @override
  String get formShowAdminSharesHelp =>
      'Le condivisioni che finiscono con \$, come C\$.';

  @override
  String get formDiscardTitle => 'Annullare le modifiche?';

  @override
  String get formDiscardBody => 'Questo server ha modifiche non salvate.';

  @override
  String get formDiscardConfirm => 'Annulla le modifiche';

  @override
  String get formKeepEditing => 'Continua a modificare';

  @override
  String get valHostEmpty => 'Inserisci un nome o un indirizzo';

  @override
  String get valHostScheme => 'Togli il prefisso smb://';

  @override
  String get valHostPath =>
      'Inserisci solo l\'indirizzo. La condivisione ha un campo a parte.';

  @override
  String get valHostSpace => 'L\'indirizzo non può contenere spazi';

  @override
  String get valHostPort => 'Inserisci la porta nel campo Porta';

  @override
  String get valPortNotANumber => 'La porta è un numero';

  @override
  String get valPortRange => 'La porta è compresa tra 1 e 65535';

  @override
  String get valShareSeparator =>
      'Inserisci solo il nome della condivisione, senza barre';

  @override
  String get valShareIllegal =>
      'Quel nome contiene un carattere che SMB non può usare';

  @override
  String get valUsernameRequired =>
      'Inserisci un nome utente, oppure attiva l\'accesso come ospite';

  @override
  String get testConnection => 'Prova la connessione';

  @override
  String get testRunning => 'Connessione…';

  @override
  String get testSucceeded => 'Connesso';

  @override
  String testSucceededDetail(String dialect, int milliseconds) {
    return 'SMB $dialect in $milliseconds ms';
  }

  @override
  String get testSigned => 'firmata';

  @override
  String get testEncrypted => 'cifrata';

  @override
  String get testUnsigned => 'non firmata';

  @override
  String testFailedAt(String step) {
    return 'Interrotta durante $step';
  }

  @override
  String get stepDns => 'la ricerca del server';

  @override
  String get stepTcp => 'l\'apertura della connessione';

  @override
  String get stepDialect => 'l\'accordo sulla versione di SMB';

  @override
  String get stepAuthentication => 'l\'accesso';

  @override
  String get stepTreeConnect => 'l\'apertura della condivisione';

  @override
  String get guestWarningTitle => 'Connettersi come ospite?';

  @override
  String get guestWarningBody =>
      'Una sessione ospite non accede con nessun account, quindi non può essere firmata né cifrata. Chi è sulla stessa rete può vedere cosa sfogli e potrebbe alterare quello che ricevi.\n\nMolti server rifiutano gli ospiti. Windows 11 Pro lo fa per impostazione predefinita.';

  @override
  String get guestWarningConfirm => 'Connetti come ospite';

  @override
  String get guestWarningRemember => 'Non avvisarmi più';

  @override
  String get sharesTitle => 'Condivisioni';

  @override
  String get sharesEmpty => 'Nessuna condivisione da mostrare';

  @override
  String get sharesEmptyHelp =>
      'Questo server non ha condivisioni che l\'app possa sfogliare.';

  @override
  String get sharesOpenNamed => 'Apri una condivisione per nome';

  @override
  String get sharesNameLabel => 'Nome della condivisione';

  @override
  String get sharesOpen => 'Apri';

  @override
  String get sharesEnumerationDeniedHelp =>
      'Questo server non elenca le proprie condivisioni. Se conosci il nome di una, puoi aprirla direttamente.';

  @override
  String get browserEmpty => 'Questa cartella è vuota';

  @override
  String get browserFilterHint => 'Filtra per nome';

  @override
  String browserFilterNoMatch(String query) {
    return 'Nessun elemento corrisponde a “$query”';
  }

  @override
  String get browserClearFilter => 'Cancella il filtro';

  @override
  String get browserRefresh => 'Aggiorna';

  @override
  String get browserSortBy => 'Ordina per';

  @override
  String get browserSortName => 'Nome';

  @override
  String get browserSortModified => 'Data di modifica';

  @override
  String get browserSortSize => 'Dimensione';

  @override
  String get browserSortType => 'Tipo';

  @override
  String get browserSortAscending => 'Crescente';

  @override
  String get browserSortDescending => 'Decrescente';

  @override
  String get browserFoldersFirst => 'Prima le cartelle';

  @override
  String get browserShowHidden => 'Mostra i file nascosti';

  @override
  String get browserViewList => 'Vista a elenco';

  @override
  String get browserViewGrid => 'Vista a griglia';

  @override
  String get browserNameNotOpenable => 'Quel nome non può essere aperto';

  @override
  String get browserFolderLabel => 'Cartella';

  @override
  String get browserParent => 'Su di un livello';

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

  @override
  String foldersAndFiles(int folders, int files, String separator) {
    String _temp0 = intl.Intl.pluralLogic(
      folders,
      locale: localeName,
      other: '$folders cartelle',
      one: '1 cartella',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files file',
      one: '1 file',
      zero: '',
    );
    return '$_temp0$separator$_temp1';
  }

  @override
  String bytesPerSecond(String value) {
    return '$value/s';
  }

  @override
  String get transfersTitle => 'Trasferimenti';

  @override
  String get transfersEmpty => 'Ancora nessun trasferimento';

  @override
  String get transfersEmptyDetail =>
      'I file che scarichi da una condivisione compaiono qui.';

  @override
  String get transfersLoadFailed =>
      'Non è stato possibile leggere la coda dei trasferimenti';

  @override
  String transfersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trasferimenti',
      one: '1 trasferimento',
    );
    return '$_temp0';
  }

  @override
  String get transfersSectionActive => 'In corso';

  @override
  String get transfersSectionFinished => 'Conclusi';

  @override
  String get transferStateQueued => 'In coda';

  @override
  String get transferStateRunning => 'Download in corso';

  @override
  String get transferStatePaused => 'In pausa';

  @override
  String get transferStateWaitingForNetwork => 'In attesa di una rete';

  @override
  String get transferStateFailed => 'Non riuscito';

  @override
  String get transferStateCompleted => 'Salvato';

  @override
  String get transferStateCancelled => 'Annullato';

  @override
  String get transferPause => 'Metti in pausa';

  @override
  String get transferResume => 'Riprendi';

  @override
  String get transferCancel => 'Annulla trasferimento';

  @override
  String get transferRetry => 'Riprova';

  @override
  String get transferPauseAll => 'Metti tutto in pausa';

  @override
  String get transferResumeAll => 'Riprendi tutto';

  @override
  String get transferCancelAll => 'Annulla tutto';

  @override
  String get transferClearFinished => 'Cancella i conclusi';

  @override
  String transferClearedFinished(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count trasferimenti conclusi cancellati',
      one: '1 trasferimento concluso cancellato',
      zero: 'Niente da cancellare',
    );
    return '$_temp0';
  }

  @override
  String transferProgressOf(String done, String total) {
    return '$done di $total';
  }

  @override
  String transferEta(String duration) {
    return '$duration rimanenti';
  }

  @override
  String get transferCancelAllTitle =>
      'Annullare tutti i trasferimenti non conclusi?';

  @override
  String get transferCancelAllBody =>
      'I file scaricati solo in parte vengono eliminati. Quelli conclusi restano.';

  @override
  String get transferQueued => 'Aggiunto ai trasferimenti';

  @override
  String get transferQueueFailed =>
      'Non è stato possibile aggiungerlo ai trasferimenti';

  @override
  String get transfersNotificationsHidden =>
      'I trasferimenti proseguono, ma la notifica di avanzamento resta nascosta finché non consenti le notifiche.';

  @override
  String transferRestartedSizeChanged(String name) {
    return '$name è cambiato sul server, quindi è ripartito da capo';
  }

  @override
  String get browserDownload => 'Scarica';

  @override
  String get browserDownloadFolderUnsupported =>
      'Non è ancora possibile scaricare le cartelle';

  @override
  String get browserSelect => 'Seleziona';

  @override
  String browserSelectionTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selezionati',
      one: '1 selezionato',
    );
    return '$_temp0';
  }

  @override
  String get browserSelectAll => 'Seleziona tutto';

  @override
  String get browserSelectNone => 'Annulla selezione';

  @override
  String get browserCancelSelection => 'Fine';

  @override
  String get browserNewFolder => 'Nuova cartella';

  @override
  String get browserNewFolderName => 'Nome della cartella';

  @override
  String get browserNewFolderCreate => 'Crea';

  @override
  String browserNewFolderCreated(String name) {
    return 'Creata «$name»';
  }

  @override
  String get browserRename => 'Rinomina';

  @override
  String get browserRenameTo => 'Nuovo nome';

  @override
  String get browserRenameSave => 'Rinomina';

  @override
  String browserRenamed(String name) {
    return 'Rinominato in «$name»';
  }

  @override
  String get browserDelete => 'Elimina';

  @override
  String browserDeleteConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Eliminare $count elementi?',
      one: 'Eliminare questo elemento?',
    );
    return '$_temp0';
  }

  @override
  String get browserDeleteConfirmBody =>
      'L\'operazione non può essere annullata.';

  @override
  String get browserDeleteConfirmFolderBody =>
      'Una cartella viene eliminata con tutto il suo contenuto. L\'operazione non può essere annullata.';

  @override
  String get browserDeleteConfirm => 'Elimina';

  @override
  String browserDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementi eliminati',
      one: '1 elemento eliminato',
    );
    return '$_temp0';
  }

  @override
  String browserDeletedPartly(int done, int total) {
    return 'Eliminati $done di $total';
  }

  @override
  String get browserDeleteNothing => 'Non è stato eliminato nulla';

  @override
  String get browserNameEmpty => 'Inserisci un nome';

  @override
  String get browserNameIllegal =>
      'Il nome contiene un carattere non ammesso da SMB';

  @override
  String get browserNameTaken => 'Esiste già un elemento con questo nome';

  @override
  String get browserProperties => 'Informazioni';

  @override
  String get browserPropertyName => 'Nome';

  @override
  String get browserPropertyKind => 'Tipo';

  @override
  String get browserPropertySize => 'Dimensione';

  @override
  String get browserPropertyModified => 'Modificato';

  @override
  String get browserPropertyCreated => 'Creato';

  @override
  String get browserPropertyPath => 'Percorso';

  @override
  String get browserPropertyServer => 'Server';

  @override
  String get browserPropertyAttributes => 'Attributi';

  @override
  String get browserAttributeHidden => 'Nascosto';

  @override
  String get browserAttributeReadOnly => 'Solo lettura';

  @override
  String get browserAttributeNone => 'Nessuno';

  @override
  String get browserCopyPath => 'Copia percorso';

  @override
  String get browserPathCopied => 'Percorso copiato';

  @override
  String get uploadHere => 'Carica file qui';

  @override
  String get uploadPick => 'Scegli i file';

  @override
  String get uploadNothingPicked => 'Nessun file scelto';

  @override
  String uploadQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file in coda per il caricamento',
      one: '1 file in coda per il caricamento',
    );
    return '$_temp0';
  }

  @override
  String get uploadUnreadable => 'Non è stato possibile leggere il file';

  @override
  String uploadSharedQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file condivisi in coda',
      one: '1 file condiviso in coda',
    );
    return '$_temp0';
  }

  @override
  String get uploadSharedNoDestination =>
      'Apri prima una cartella, poi condividi di nuovo il file';

  @override
  String conflictTitle(String name) {
    return '«$name» esiste già';
  }

  @override
  String get conflictBody => 'Scegli cosa fare.';

  @override
  String get conflictOverwrite => 'Sostituisci';

  @override
  String get conflictOverwriteDetail => 'Il file sul server viene sostituito.';

  @override
  String get conflictKeepBoth => 'Mantieni entrambi';

  @override
  String conflictKeepBothDetail(String name) {
    return 'Caricato a fianco, come «$name».';
  }

  @override
  String get conflictSkip => 'Ignora';

  @override
  String get conflictSkipDetail =>
      'Non viene caricato nulla e il file resta com\'è.';

  @override
  String get conflictApplyToAll => 'Fai lo stesso anche per gli altri';

  @override
  String get conflictResolveAction => 'Scegli';

  @override
  String conflictPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count caricamenti in attesa di risposta',
      one: '1 caricamento in attesa di risposta',
    );
    return '$_temp0';
  }

  @override
  String conflictAppliedToAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Applicato a $count caricamenti',
      one: 'Applicato a 1 caricamento',
    );
    return '$_temp0';
  }

  @override
  String get transferDirectionUpload => 'Caricamento';

  @override
  String get transferDirectionDownload => 'Scaricamento';

  @override
  String get transferUploadSkipped => 'Ignorato; il file era già presente';

  @override
  String transferUploadKeptBoth(String name) {
    return 'Caricato come «$name»';
  }

  @override
  String get transferChannelName => 'Trasferimenti di file';

  @override
  String get transferChannelDescription =>
      'Mostra l\'avanzamento dei download in corso. Chiuderla non li interrompe.';

  @override
  String get transferNotifyIdle => 'Nessun trasferimento in corso';

  @override
  String transferNotifyDownloading(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Download di $count file',
      one: 'Download di 1 file',
    );
    return '$_temp0';
  }

  @override
  String transferNotifyDownloadingPercent(String body, int percent) {
    return '$body · $percent%';
  }

  @override
  String get transferNotifyWaiting => 'In attesa di una rete';

  @override
  String get transferNotifyPaused => 'In pausa — apri SambaGo per continuare';

  @override
  String get downloadLocationTitle => 'Posizione dei download';

  @override
  String get downloadLocationDownloads => 'Download';

  @override
  String get downloadLocationDownloadsDetail =>
      'La cartella Download del telefono';

  @override
  String get downloadLocationChoose => 'Scegli una cartella…';

  @override
  String downloadLocationChosen(String name) {
    return 'Salvataggio in $name';
  }

  @override
  String get downloadLocationUnreachable =>
      'Quella cartella non è più raggiungibile, quindi viene usata Download';

  @override
  String get downloadLocationIosDetail => 'La cartella SambaGo in File';

  @override
  String get errHostNotFoundTitle => 'Indirizzo non trovato';

  @override
  String get errHostNotFoundFix =>
      'Controlla come l\'hai scritto. Se è un nome .local, assicurati di essere sulla stessa rete del server.';

  @override
  String get errHostUnreachableTitle => 'Indirizzo non raggiungibile';

  @override
  String get errHostUnreachableFix =>
      'L\'indirizzo risponde, ma non su questa porta. Controlla la porta e che la condivisione file sia attiva.';

  @override
  String get errDialectUnsupportedTitle =>
      'Il server rifiuta SMB 2 o successivi';

  @override
  String get errDialectUnsupportedFix =>
      'Probabilmente parla solo SMB 1, che non è sicuro e non è supportato. Attiva SMB 2 o successivi sul server.';

  @override
  String get errSigningRequiredTitle => 'Il server richiede la firma SMB';

  @override
  String get errSigningRequiredFix =>
      'Attiva “Richiedi la firma” per questo server. Una sessione ospite non può essere firmata, quindi serviranno nome utente e password.';

  @override
  String get errGuestDisabledTitle =>
      'L\'accesso come ospite è disattivato sul server';

  @override
  String get errGuestDisabledFix =>
      'Inserisci nome utente e password. Windows 11 Pro blocca gli ospiti per impostazione predefinita.';

  @override
  String get errAuthenticationFailedTitle => 'Nome utente o password errati';

  @override
  String get errAuthenticationFailedFix =>
      'Controlla tutti e tre: nome utente, password e dominio. Alcuni server vogliono il dominio o il nome del computer.';

  @override
  String get errAccessDeniedTitle => 'Accesso negato';

  @override
  String get errAccessDeniedFix =>
      'L\'accesso è riuscito, ma questo account non può farlo. Controlla i permessi della condivisione sul server.';

  @override
  String get errAccountUnusableTitle => 'Questo account non è utilizzabile';

  @override
  String get errAccountUnusableFix =>
      'Può essere disattivato, bloccato, scaduto o in attesa di una nuova password. Serve un amministratore.';

  @override
  String get errShareNotFoundTitle => 'Nessuna condivisione con quel nome';

  @override
  String get errShareNotFoundFix =>
      'Controlla come l\'hai scritto, oppure torna indietro e scegline una dall\'elenco.';

  @override
  String get errNotFoundTitle => 'Questo file o cartella non c\'è più';

  @override
  String get errNotFoundFix =>
      'Può essere stato spostato o eliminato. Aggiorna per vedere cosa c\'è adesso.';

  @override
  String get errAlreadyExistsTitle => 'Qualcosa si chiama già così';

  @override
  String get errAlreadyExistsFix => 'Scegli un altro nome.';

  @override
  String get errDirectoryNotEmptyTitle => 'La cartella non è vuota';

  @override
  String get errDirectoryNotEmptyFix =>
      'Svuotala prima, oppure eliminala insieme al suo contenuto.';

  @override
  String get errNoSpaceTitle => 'Spazio esaurito sul server';

  @override
  String get errNoSpaceFix => 'Libera spazio sulla condivisione e riprova.';

  @override
  String get errSharingViolationTitle =>
      'Un altro programma sta usando quel file';

  @override
  String get errSharingViolationFix => 'Chiudilo dove è aperto e riprova.';

  @override
  String get errReadOnlyTitle => 'È in sola lettura';

  @override
  String get errReadOnlyFix =>
      'La condivisione o il file non consente modifiche.';

  @override
  String get errDfsTitle => 'Quel percorso porta altrove';

  @override
  String get errDfsFix =>
      'Il server ha risposto con un rinvio DFS, che questa app non segue. Connettiti al server che contiene davvero i file.';

  @override
  String get errTimeoutTitle => 'Il server non risponde più';

  @override
  String get errTimeoutFix =>
      'Può essere occupato o in standby. Controlla la rete e riprova.';

  @override
  String get errConnectionLostTitle => 'Connessione interrotta';

  @override
  String get errConnectionLostFix =>
      'Riprova. Se continua, controlla la rete Wi-Fi o se il server va in standby.';

  @override
  String get errLocalNetworkDeniedTitle =>
      'Accesso alla rete locale disattivato';

  @override
  String get errLocalNetworkDeniedFix =>
      'SambaGo ha bisogno del permesso per raggiungere i dispositivi sulla rete. Concedilo nelle impostazioni di sistema e riprova.';

  @override
  String get errCancelledTitle => 'Annullato';

  @override
  String get errCancelledFix => '';

  @override
  String get errUnknownTitle => 'Qualcosa è andato storto';

  @override
  String get errUnknownFix =>
      'Riprova. I dettagli qui sotto possono essere utili se continua a succedere.';

  @override
  String get playbackOpen => 'Riproduci';

  @override
  String get playbackOpenWith => 'Apri con…';

  @override
  String get playbackOpenInApp => 'Riproduci in SambaGo';

  @override
  String get playbackView => 'Visualizza';

  @override
  String get playbackShare => 'Condividi';

  @override
  String get playbackPreparing => 'Preparazione…';

  @override
  String playbackPreparingNamed(String name) {
    return 'Preparazione di «$name»…';
  }

  @override
  String playbackFetching(String done, String total) {
    return 'Scaricati $done di $total';
  }

  @override
  String get playbackNoPlayer =>
      'Nessuna app su questo telefono può riprodurre questo file';

  @override
  String get playbackNoPlayerBody =>
      'Installa un lettore come VLC o MX Player, oppure riproducilo in SambaGo.';

  @override
  String get playbackNoViewer =>
      'Nessuna app su questo telefono può aprire questo file';

  @override
  String get playbackCouldNotStart =>
      'Impossibile avviare il server multimediale locale';

  @override
  String playbackResumeTitle(String name) {
    return 'Riprendere «$name»?';
  }

  @override
  String playbackResumeBody(String position) {
    return 'Ti eri fermato a $position.';
  }

  @override
  String get playbackResume => 'Riprendi';

  @override
  String get playbackFromStart => 'Dall\'inizio';

  @override
  String get playbackStreamingChannel => 'Streaming';

  @override
  String get playbackStreamingChannelDescription =>
      'Mostrato mentre un file viene trasmesso a un lettore';

  @override
  String get playbackStreamingTitle => 'Streaming';

  @override
  String get playbackStop => 'Interrompi';

  @override
  String get playbackStopped => 'Streaming interrotto';

  @override
  String playbackSubtitleTrack(String name) {
    return 'Sottotitoli: $name';
  }

  @override
  String get playbackNoSubtitles =>
      'Nessun sottotitolo trovato accanto a questo file';

  @override
  String viewerOf(int index, int total) {
    return '$index di $total';
  }

  @override
  String get viewerFailed => 'Impossibile caricare questa immagine';

  @override
  String get viewerRetry => 'Riprova';

  @override
  String get playerBuffering => 'Buffering…';

  @override
  String get playerFailed => 'Impossibile riprodurre questo file';

  @override
  String get playerFailedBody =>
      'Il dispositivo potrebbe non essere in grado di decodificarlo. Prova un lettore esterno.';

  @override
  String get playerPlay => 'Riproduci';

  @override
  String get playerPause => 'Pausa';

  @override
  String get playerReplay => 'Riproduci di nuovo';

  @override
  String get playerSubtitlesOff => 'Disattivati';

  @override
  String get playerSubtitles => 'Sottotitoli';

  @override
  String get cacheClear => 'Svuota la cache';

  @override
  String cacheCleared(String size) {
    return 'Liberati $size';
  }

  @override
  String get actionMore => 'Altro';

  @override
  String get settingsTitle => 'Impostazioni';

  @override
  String get settingsOpen => 'Impostazioni';

  @override
  String get settingsPlayback => 'Riproduzione';

  @override
  String get settingsDefaultOpenAction => 'Riproduci i video in';

  @override
  String get settingsOpenExternal => 'Il lettore che scelgo io';

  @override
  String get settingsOpenExternalDetail =>
      'Passa il file a VLC, MX Player o a ciò che lo apre';

  @override
  String get settingsOpenInApp => 'SambaGo';

  @override
  String get settingsOpenInAppDetail =>
      'Riproduce MKV, HEVC e AC-3 che altri lettori possono rifiutare';

  @override
  String get settingsBrowsing => 'Esplorazione';

  @override
  String get settingsShowHidden => 'Mostra i file nascosti';

  @override
  String get settingsShowHiddenDetail =>
      'File e cartelle che il server segna come nascosti';

  @override
  String get settingsThumbnails => 'Anteprime';

  @override
  String get settingsThumbnailsOff => 'Disattivate';

  @override
  String get settingsThumbnailsUnmetered => 'Solo su Wi-Fi';

  @override
  String get settingsThumbnailsAlways => 'Sempre';

  @override
  String get settingsThumbnailsMeteredWarning =>
      'Scaricare le anteprime con i dati mobili può costare.';

  @override
  String get settingsStorage => 'Spazio';

  @override
  String get settingsCacheSize => 'Dimensione della cache';

  @override
  String settingsCacheInUse(String used, String cap) {
    return '$used di $cap in uso';
  }

  @override
  String get settingsTransfers => 'Trasferimenti';

  @override
  String get settingsConcurrency => 'Trasferimenti in parallelo';

  @override
  String get settingsConcurrencyDetail =>
      'Più non è sempre più veloce: oltre due, la maggior parte dei NAS rallenta.';

  @override
  String get settingsSmb => 'SMB';

  @override
  String get settingsSigning => 'Richiedi la firma';

  @override
  String get settingsSigningDetail =>
      'Rifiuta un server che non firma la sessione';

  @override
  String get settingsEncryption => 'Preferisci la cifratura';

  @override
  String get settingsEncryptionDetail =>
      'Chiede una sessione cifrata quando il server la offre';

  @override
  String get settingsDiagnostics => 'Diagnostica';

  @override
  String get settingsVerboseLogging => 'Log dettagliato';

  @override
  String get settingsVerboseLoggingDetail =>
      'Traccia SMB e HTTP. Più lento, utile solo per una segnalazione.';

  @override
  String get settingsExportDiagnostics => 'Esporta la diagnostica';

  @override
  String get settingsExportDiagnosticsDetail =>
      'Un log depurato, per una segnalazione. Non contiene mai una password.';

  @override
  String get settingsAbout => 'Informazioni';

  @override
  String get settingsLicenses => 'Licenze open source';

  @override
  String settingsVersion(String version) {
    return 'Versione $version';
  }

  @override
  String get settingsReset => 'Ripristina i valori predefiniti';

  @override
  String get settingsResetConfirm =>
      'Ripristinare tutte le impostazioni ai valori predefiniti?';

  @override
  String get settingsResetDone => 'Impostazioni ripristinate';

  @override
  String get settingsApplyOnNextTransfer =>
      'Si applica al prossimo trasferimento';

  @override
  String get diagnosticsExported => 'Diagnostica esportata';

  @override
  String get diagnosticsExportFailed => 'Impossibile scrivere la diagnostica';

  @override
  String get diagnosticsEmpty => 'Non c\'è ancora niente nel log';

  @override
  String get diagnosticsRedactedNotice =>
      'Password, token e nomi host vengono rimossi.';

  @override
  String get errorGeneric => 'Qualcosa è andato storto';

  @override
  String get discoveryTitle => 'Server su questa rete';

  @override
  String get discoveryFind => 'Cerca i server';

  @override
  String get discoverySearching => 'Ricerca dei server…';

  @override
  String get discoveryNothingFound => 'Nessun server ha risposto';

  @override
  String get discoveryNothingFoundDetail =>
      'Non tutti i server si annunciano. Puoi comunque aggiungerne uno digitando il suo indirizzo.';

  @override
  String get discoveryUnavailable =>
      'Questo dispositivo non può cercare sulla rete';

  @override
  String get discoveryUnavailableDetail =>
      'Aggiungi il server digitando il suo indirizzo.';

  @override
  String get discoveryAgain => 'Cerca di nuovo';

  @override
  String get discoveryAddManually => 'Digita un indirizzo';

  @override
  String discoveryCustomPort(int port) {
    return 'porta $port';
  }

  @override
  String get discoveryNeverConnects =>
      'Toccandone uno si compila il modulo. Niente si connette finché non lo dici tu.';

  @override
  String get localNetworkTitle => 'SambaGo deve raggiungere la tua rete';

  @override
  String get localNetworkRationale =>
      'I tuoi file sono su un server di questa rete, quindi SambaGo deve poter comunicare con esso. Android te lo chiede una volta sola.';

  @override
  String get localNetworkRationaleNote =>
      'SambaGo si connette solo ai server che aggiungi tu. Non analizza la tua rete.';

  @override
  String get localNetworkContinue => 'Continua';

  @override
  String get localNetworkNotNow => 'Non ora';

  @override
  String get localNetworkDeniedTitle => 'Accesso alla rete locale disattivato';

  @override
  String get localNetworkDeniedBody =>
      'Android impedisce a SambaGo di raggiungere i server di questa rete, quindi non è possibile aprire questo server.';

  @override
  String get localNetworkDeniedRetry => 'Consenti l\'accesso';

  @override
  String get localNetworkPermanentBody =>
      'Android non lo chiederà più. Puoi riattivare l\'accesso alla rete locale nelle Impostazioni.';

  @override
  String get localNetworkOpenSettings => 'Apri Impostazioni';

  @override
  String get localNetworkSettingsPath =>
      'Impostazioni › App › SambaGo › Autorizzazioni › Dispositivi nelle vicinanze';

  @override
  String get backgroundTaskTitle => 'SambaGo';

  @override
  String backgroundTaskDetail(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Trasferimento di $count file',
      one: 'Trasferimento di 1 file',
    );
    return '$_temp0';
  }

  @override
  String get formShowPassword => 'Mostra la password';

  @override
  String get formHidePassword => 'Nascondi la password';

  @override
  String viewerImageLabel(String name) {
    return 'Foto: $name';
  }

  @override
  String get viewerToggleChrome => 'Mostra o nascondi la barra degli strumenti';
}

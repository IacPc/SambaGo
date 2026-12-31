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
  String get actionAdd => 'Add';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClose => 'Close';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionDetails => 'Details';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionSave => 'Save';

  @override
  String get stateLoading => 'Loading…';

  @override
  String get errorDetailsTitle => 'Technical details';

  @override
  String get serversTitle => 'Servers';

  @override
  String get serversEmpty => 'No servers yet';

  @override
  String get serversEmptyAction => 'Add a server to get started';

  @override
  String get serversAdd => 'Add server';

  @override
  String get serversEdit => 'Edit server';

  @override
  String get serversLoadFailed => 'Your saved servers could not be read';

  @override
  String get serverGuestBadge => 'Guest';

  @override
  String serverDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get serverDeleteBody =>
      'This removes the saved server and its password from this device. Nothing on the server itself is changed.';

  @override
  String serverDeleted(String name) {
    return 'Deleted $name';
  }

  @override
  String get formNewServer => 'New server';

  @override
  String get formDisplayName => 'Display name';

  @override
  String get formDisplayNameHelp =>
      'Optional. The host is used when this is empty.';

  @override
  String get formHost => 'Host';

  @override
  String get formHostHelp => 'A name, a .local name, or an IP address';

  @override
  String get formPort => 'Port';

  @override
  String get formPortHelp => '445 unless your server was set up differently';

  @override
  String get formDomain => 'Domain or workgroup';

  @override
  String get formDomainHelp => 'Optional. Only some servers need one.';

  @override
  String get formUsername => 'Username';

  @override
  String get formPassword => 'Password';

  @override
  String get formPasswordKept => 'Saved. Leave blank to keep it.';

  @override
  String get formPasswordNotSaved =>
      'No keyring is running, so this password cannot be saved. SambaGo will ask for it when you connect. Install or enable a keyring (GNOME Keyring, or KWallet with its Secret Service compatibility) to have it remembered.';

  @override
  String get passwordPromptAction => 'Enter password';

  @override
  String passwordPromptTitle(String server) {
    return 'Password for $server';
  }

  @override
  String get passwordPromptHelp =>
      'Used until you close SambaGo. It is not saved.';

  @override
  String get passwordPromptConnect => 'Connect';

  @override
  String get formUseGuest => 'Connect as guest';

  @override
  String get formUseGuestHelp => 'No username or password';

  @override
  String get formDefaultShare => 'Default share';

  @override
  String get formDefaultShareHelp => 'Optional. Opens straight to this share.';

  @override
  String get formSectionConnection => 'Connection';

  @override
  String get formSectionCredentials => 'Sign-in';

  @override
  String get formSectionSecurity => 'Security';

  @override
  String get formMinimumDialect => 'Minimum SMB version';

  @override
  String get formDialectSmb2 => 'SMB 2.0.2 and later';

  @override
  String get formDialectSmb3 => 'SMB 3 only';

  @override
  String get formSigning => 'Require signing';

  @override
  String get formSigningHelp => 'Recommended. Windows 11 Pro requires it.';

  @override
  String get formSigningGuestHelp =>
      'A guest session has no key to sign with, so this does not apply.';

  @override
  String get formEncryption => 'Require SMB 3 encryption';

  @override
  String get formEncryptionHelp =>
      'Slower, but hides file contents from the network.';

  @override
  String get formShowAdminShares => 'Show administrative shares';

  @override
  String get formShowAdminSharesHelp => 'Shares ending in \$, such as C\$.';

  @override
  String get formDiscardTitle => 'Discard changes?';

  @override
  String get formDiscardBody => 'This server has unsaved changes.';

  @override
  String get formDiscardConfirm => 'Discard';

  @override
  String get formKeepEditing => 'Keep editing';

  @override
  String get valHostEmpty => 'Enter a host name or address';

  @override
  String get valHostScheme => 'Leave out the smb:// prefix';

  @override
  String get valHostPath =>
      'Enter the host on its own. The share has its own field.';

  @override
  String get valHostSpace => 'A host cannot contain a space';

  @override
  String get valHostPort => 'Put the port in the Port field';

  @override
  String get valPortNotANumber => 'A port is a number';

  @override
  String get valPortRange => 'A port is between 1 and 65535';

  @override
  String get valShareSeparator =>
      'Enter the share name on its own, with no slashes';

  @override
  String get valShareIllegal => 'That name has a character SMB cannot use';

  @override
  String get valUsernameRequired => 'Enter a username, or turn on guest';

  @override
  String get testConnection => 'Test connection';

  @override
  String get testRunning => 'Connecting…';

  @override
  String get testSucceeded => 'Connected';

  @override
  String testSucceededDetail(String dialect, int milliseconds) {
    return 'SMB $dialect in $milliseconds ms';
  }

  @override
  String get testSigned => 'signed';

  @override
  String get testEncrypted => 'encrypted';

  @override
  String get testUnsigned => 'not signed';

  @override
  String testFailedAt(String step) {
    return 'Stopped while $step';
  }

  @override
  String get stepDns => 'finding the server';

  @override
  String get stepTcp => 'opening a connection';

  @override
  String get stepDialect => 'agreeing on an SMB version';

  @override
  String get stepAuthentication => 'signing in';

  @override
  String get stepTreeConnect => 'opening the share';

  @override
  String get guestWarningTitle => 'Connect as guest?';

  @override
  String get guestWarningBody =>
      'A guest session is not signed in as anyone, so it cannot be signed or encrypted. Others on this network can see what you browse and could alter what you receive.\n\nMany servers refuse guests. Windows 11 Pro does by default.';

  @override
  String get guestWarningConfirm => 'Connect as guest';

  @override
  String get guestWarningRemember => 'Do not warn me again';

  @override
  String get sharesTitle => 'Shares';

  @override
  String get sharesEmpty => 'No shares to show';

  @override
  String get sharesEmptyHelp =>
      'This server has no shares this app can browse.';

  @override
  String get sharesOpenNamed => 'Open a share by name';

  @override
  String get sharesNameLabel => 'Share name';

  @override
  String get sharesOpen => 'Open';

  @override
  String get sharesEnumerationDeniedHelp =>
      'This server will not list its shares. If you know the name of one, you can open it directly.';

  @override
  String get browserEmpty => 'This folder is empty';

  @override
  String get browserFilterHint => 'Filter by name';

  @override
  String browserFilterNoMatch(String query) {
    return 'Nothing here matches “$query”';
  }

  @override
  String get browserClearFilter => 'Clear filter';

  @override
  String get browserRefresh => 'Refresh';

  @override
  String get browserSortBy => 'Sort by';

  @override
  String get browserSortName => 'Name';

  @override
  String get browserSortModified => 'Date modified';

  @override
  String get browserSortSize => 'Size';

  @override
  String get browserSortType => 'Type';

  @override
  String get browserSortAscending => 'Ascending';

  @override
  String get browserSortDescending => 'Descending';

  @override
  String get browserFoldersFirst => 'Folders first';

  @override
  String get browserShowHidden => 'Show hidden files';

  @override
  String get browserViewList => 'List view';

  @override
  String get browserViewGrid => 'Grid view';

  @override
  String get browserNameNotOpenable => 'That name cannot be opened';

  @override
  String get browserFolderLabel => 'Folder';

  @override
  String get browserParent => 'Up one level';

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

  @override
  String foldersAndFiles(int folders, int files, String separator) {
    String _temp0 = intl.Intl.pluralLogic(
      folders,
      locale: localeName,
      other: '$folders folders',
      one: '1 folder',
      zero: '',
    );
    String _temp1 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files files',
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
  String get transfersTitle => 'Transfers';

  @override
  String get transfersEmpty => 'No transfers yet';

  @override
  String get transfersEmptyDetail =>
      'Files you download from a share show up here.';

  @override
  String get transfersLoadFailed => 'The transfer queue could not be read';

  @override
  String transfersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transfers',
      one: '1 transfer',
    );
    return '$_temp0';
  }

  @override
  String get transfersSectionActive => 'Active';

  @override
  String get transfersSectionFinished => 'Finished';

  @override
  String get transferStateQueued => 'Queued';

  @override
  String get transferStateRunning => 'Downloading';

  @override
  String get transferStatePaused => 'Paused';

  @override
  String get transferStateWaitingForNetwork => 'Waiting for a network';

  @override
  String get transferStateFailed => 'Failed';

  @override
  String get transferStateCompleted => 'Saved';

  @override
  String get transferStateCancelled => 'Cancelled';

  @override
  String get transferPause => 'Pause';

  @override
  String get transferResume => 'Resume';

  @override
  String get transferCancel => 'Cancel transfer';

  @override
  String get transferRetry => 'Retry';

  @override
  String get transferPauseAll => 'Pause all';

  @override
  String get transferResumeAll => 'Resume all';

  @override
  String get transferCancelAll => 'Cancel all';

  @override
  String get transferClearFinished => 'Clear finished';

  @override
  String transferClearedFinished(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cleared $count finished transfers',
      one: 'Cleared 1 finished transfer',
      zero: 'Nothing to clear',
    );
    return '$_temp0';
  }

  @override
  String transferProgressOf(String done, String total) {
    return '$done of $total';
  }

  @override
  String transferEta(String duration) {
    return '$duration left';
  }

  @override
  String get transferCancelAllTitle => 'Cancel every unfinished transfer?';

  @override
  String get transferCancelAllBody =>
      'Partly downloaded files are discarded. Finished ones are kept.';

  @override
  String get transferQueued => 'Added to transfers';

  @override
  String get transferQueueFailed => 'That could not be added to the transfers';

  @override
  String get transfersNotificationsHidden =>
      'Transfers will run, but the progress notification is hidden until you allow notifications.';

  @override
  String transferRestartedSizeChanged(String name) {
    return '$name changed on the server, so it restarted';
  }

  @override
  String get browserDownload => 'Download';

  @override
  String get browserDownloadFolderUnsupported =>
      'Folders cannot be downloaded yet';

  @override
  String get browserSelect => 'Select';

  @override
  String browserSelectionTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '1 selected',
    );
    return '$_temp0';
  }

  @override
  String get browserSelectAll => 'Select all';

  @override
  String get browserSelectNone => 'Clear selection';

  @override
  String get browserCancelSelection => 'Done selecting';

  @override
  String get browserNewFolder => 'New folder';

  @override
  String get browserNewFolderName => 'Folder name';

  @override
  String get browserNewFolderCreate => 'Create';

  @override
  String browserNewFolderCreated(String name) {
    return 'Created “$name”';
  }

  @override
  String get browserRename => 'Rename';

  @override
  String get browserRenameTo => 'New name';

  @override
  String get browserRenameSave => 'Rename';

  @override
  String browserRenamed(String name) {
    return 'Renamed to “$name”';
  }

  @override
  String get browserDelete => 'Delete';

  @override
  String browserDeleteConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count items?',
      one: 'Delete this item?',
    );
    return '$_temp0';
  }

  @override
  String get browserDeleteConfirmBody => 'This cannot be undone.';

  @override
  String get browserDeleteConfirmFolderBody =>
      'A folder is deleted with everything inside it. This cannot be undone.';

  @override
  String get browserDeleteConfirm => 'Delete';

  @override
  String browserDeleted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted $count items',
      one: 'Deleted 1 item',
    );
    return '$_temp0';
  }

  @override
  String browserDeletedPartly(int done, int total) {
    return 'Deleted $done of $total';
  }

  @override
  String get browserDeleteNothing => 'Nothing was deleted';

  @override
  String get browserNameEmpty => 'Type a name';

  @override
  String get browserNameIllegal =>
      'That name uses a character SMB does not allow';

  @override
  String get browserNameTaken => 'Something with that name is already here';

  @override
  String get browserProperties => 'Properties';

  @override
  String get browserPropertyName => 'Name';

  @override
  String get browserPropertyKind => 'Kind';

  @override
  String get browserPropertySize => 'Size';

  @override
  String get browserPropertyModified => 'Modified';

  @override
  String get browserPropertyCreated => 'Created';

  @override
  String get browserPropertyPath => 'Path';

  @override
  String get browserPropertyServer => 'Server';

  @override
  String get browserPropertyAttributes => 'Attributes';

  @override
  String get browserAttributeHidden => 'Hidden';

  @override
  String get browserAttributeReadOnly => 'Read-only';

  @override
  String get browserAttributeNone => 'None';

  @override
  String get browserCopyPath => 'Copy path';

  @override
  String get browserPathCopied => 'Path copied';

  @override
  String get uploadHere => 'Upload files here';

  @override
  String get uploadPick => 'Choose files';

  @override
  String get uploadNothingPicked => 'No files chosen';

  @override
  String uploadQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files queued to upload',
      one: '1 file queued to upload',
    );
    return '$_temp0';
  }

  @override
  String get uploadUnreadable => 'That file could not be read';

  @override
  String uploadSharedQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shared files queued',
      one: '1 shared file queued',
    );
    return '$_temp0';
  }

  @override
  String get uploadSharedNoDestination =>
      'Open a folder first, then share the file again';

  @override
  String conflictTitle(String name) {
    return '“$name” is already there';
  }

  @override
  String get conflictBody => 'Choose what to do with it.';

  @override
  String get conflictOverwrite => 'Replace';

  @override
  String get conflictOverwriteDetail => 'The file on the server is replaced.';

  @override
  String get conflictKeepBoth => 'Keep both';

  @override
  String conflictKeepBothDetail(String name) {
    return 'Uploaded alongside, as “$name”.';
  }

  @override
  String get conflictSkip => 'Skip';

  @override
  String get conflictSkipDetail =>
      'Nothing is uploaded and the file stays as it is.';

  @override
  String get conflictApplyToAll => 'Do this for the rest too';

  @override
  String get conflictResolveAction => 'Choose';

  @override
  String conflictPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uploads need an answer',
      one: '1 upload needs an answer',
    );
    return '$_temp0';
  }

  @override
  String conflictAppliedToAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Applied to $count uploads',
      one: 'Applied to 1 upload',
    );
    return '$_temp0';
  }

  @override
  String get transferDirectionUpload => 'Upload';

  @override
  String get transferDirectionDownload => 'Download';

  @override
  String get transferUploadSkipped => 'Skipped; the file was already there';

  @override
  String transferUploadKeptBoth(String name) {
    return 'Uploaded as “$name”';
  }

  @override
  String get transferChannelName => 'File transfers';

  @override
  String get transferChannelDescription =>
      'Shows how far the current downloads have got. Dismissing it does not stop them.';

  @override
  String get transferNotifyIdle => 'No transfers running';

  @override
  String transferNotifyDownloading(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Downloading $count files',
      one: 'Downloading 1 file',
    );
    return '$_temp0';
  }

  @override
  String transferNotifyDownloadingPercent(String body, int percent) {
    return '$body · $percent%';
  }

  @override
  String get transferNotifyWaiting => 'Waiting for a network';

  @override
  String get transferNotifyPaused => 'Paused — open SambaGo to continue';

  @override
  String get downloadLocationTitle => 'Download location';

  @override
  String get downloadLocationDownloads => 'Downloads';

  @override
  String get downloadLocationDownloadsDetail =>
      'The phone\'s own Downloads folder';

  @override
  String get downloadLocationChoose => 'Choose a folder…';

  @override
  String downloadLocationChosen(String name) {
    return 'Saving to $name';
  }

  @override
  String get downloadLocationUnreachable =>
      'That folder can no longer be reached, so Downloads is used instead';

  @override
  String get downloadLocationIosDetail => 'The SambaGo folder in Files';

  @override
  String get errHostNotFoundTitle => 'Can\'t find that host';

  @override
  String get errHostNotFoundFix =>
      'Check the spelling. If it is a .local name, make sure you are on the same network as the server.';

  @override
  String get errHostUnreachableTitle => 'Can\'t reach that host';

  @override
  String get errHostUnreachableFix =>
      'The address answered to nothing on this port. Check the port, and that file sharing is switched on.';

  @override
  String get errDialectUnsupportedTitle => 'Server refused SMB 2 or later';

  @override
  String get errDialectUnsupportedFix =>
      'It probably speaks only SMB 1, which is insecure and not supported. Enable SMB 2 or later on the server.';

  @override
  String get errSigningRequiredTitle => 'Server requires SMB signing';

  @override
  String get errSigningRequiredFix =>
      'Turn on “Require signing” for this server. A guest session cannot be signed, so you will need a username and password.';

  @override
  String get errGuestDisabledTitle => 'Guest access is off on this server';

  @override
  String get errGuestDisabledFix =>
      'Enter a username and password. Windows 11 Pro blocks guests by default.';

  @override
  String get errAuthenticationFailedTitle => 'Wrong user name or password';

  @override
  String get errAuthenticationFailedFix =>
      'Check all three of the username, the password and the domain. Some servers want the domain or the computer name.';

  @override
  String get errAccessDeniedTitle => 'Access denied';

  @override
  String get errAccessDeniedFix =>
      'The sign-in worked, but this account may not do that. Check the share\'s permissions on the server.';

  @override
  String get errAccountUnusableTitle => 'That account cannot be used';

  @override
  String get errAccountUnusableFix =>
      'It may be disabled, locked out, expired, or waiting for a new password. An administrator will need to look at it.';

  @override
  String get errShareNotFoundTitle => 'No share by that name';

  @override
  String get errShareNotFoundFix =>
      'Check the spelling, or go back and pick one from the list.';

  @override
  String get errNotFoundTitle => 'That file or folder is gone';

  @override
  String get errNotFoundFix =>
      'It may have been moved or deleted. Refresh to see what is there now.';

  @override
  String get errAlreadyExistsTitle => 'Something is already called that';

  @override
  String get errAlreadyExistsFix => 'Choose another name.';

  @override
  String get errDirectoryNotEmptyTitle => 'That folder is not empty';

  @override
  String get errDirectoryNotEmptyFix =>
      'Empty it first, or delete it with its contents.';

  @override
  String get errNoSpaceTitle => 'The server is out of space';

  @override
  String get errNoSpaceFix => 'Free some space on the share and try again.';

  @override
  String get errSharingViolationTitle => 'Another program is using that file';

  @override
  String get errSharingViolationFix =>
      'Close it wherever it is open and try again.';

  @override
  String get errReadOnlyTitle => 'That is read-only';

  @override
  String get errReadOnlyFix => 'The share or the file does not allow changes.';

  @override
  String get errDfsTitle => 'That path leads somewhere else';

  @override
  String get errDfsFix =>
      'The server answered with a DFS referral, which this app does not follow. Connect to the server that actually holds the files.';

  @override
  String get errTimeoutTitle => 'The server stopped responding';

  @override
  String get errTimeoutFix =>
      'It may be busy or asleep. Check the network and try again.';

  @override
  String get errConnectionLostTitle => 'The connection dropped';

  @override
  String get errConnectionLostFix =>
      'Try again. If it keeps happening, check for Wi-Fi trouble or a sleeping server.';

  @override
  String get errLocalNetworkDeniedTitle => 'Local network access is off';

  @override
  String get errLocalNetworkDeniedFix =>
      'SambaGo needs permission to reach devices on your network. Grant it in system settings and try again.';

  @override
  String get errCancelledTitle => 'Cancelled';

  @override
  String get errCancelledFix => '';

  @override
  String get errUnknownTitle => 'Something went wrong';

  @override
  String get errUnknownFix =>
      'Try again. The details below may help if it keeps happening.';

  @override
  String get playbackOpen => 'Play';

  @override
  String get playbackOpenWith => 'Open with…';

  @override
  String get playbackOpenInApp => 'Play in SambaGo';

  @override
  String get playbackView => 'View';

  @override
  String get playbackShare => 'Share';

  @override
  String get playbackPreparing => 'Preparing…';

  @override
  String playbackPreparingNamed(String name) {
    return 'Preparing “$name”…';
  }

  @override
  String playbackFetching(String done, String total) {
    return 'Fetching $done of $total';
  }

  @override
  String get playbackNoPlayer => 'No app on this phone can play this file';

  @override
  String get playbackNoPlayerBody =>
      'Install a player such as VLC or MX Player, or play it in SambaGo.';

  @override
  String get playbackNoViewer => 'No app on this phone can open this file';

  @override
  String get playbackCouldNotStart => 'The local media server could not start';

  @override
  String playbackResumeTitle(String name) {
    return 'Resume “$name”?';
  }

  @override
  String playbackResumeBody(String position) {
    return 'You stopped at $position.';
  }

  @override
  String get playbackResume => 'Resume';

  @override
  String get playbackFromStart => 'From the start';

  @override
  String get playbackStreamingChannel => 'Streaming';

  @override
  String get playbackStreamingChannelDescription =>
      'Shown while a file is being streamed to a player';

  @override
  String get playbackStreamingTitle => 'Streaming';

  @override
  String get playbackStop => 'Stop';

  @override
  String get playbackStopped => 'Streaming stopped';

  @override
  String playbackSubtitleTrack(String name) {
    return 'Subtitles: $name';
  }

  @override
  String get playbackNoSubtitles => 'No subtitles found next to this file';

  @override
  String viewerOf(int index, int total) {
    return '$index of $total';
  }

  @override
  String get viewerFailed => 'This image could not be loaded';

  @override
  String get viewerRetry => 'Try again';

  @override
  String get playerBuffering => 'Buffering…';

  @override
  String get playerFailed => 'This file could not be played';

  @override
  String get playerFailedBody =>
      'The device may not be able to decode it. Try an external player.';

  @override
  String get playerPlay => 'Play';

  @override
  String get playerPause => 'Pause';

  @override
  String get playerReplay => 'Play again';

  @override
  String get playerSubtitlesOff => 'Off';

  @override
  String get playerSubtitles => 'Subtitles';

  @override
  String get cacheClear => 'Clear cache';

  @override
  String cacheCleared(String size) {
    return 'Freed $size';
  }

  @override
  String get actionMore => 'More';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsOpen => 'Settings';

  @override
  String get settingsPlayback => 'Playback';

  @override
  String get settingsDefaultOpenAction => 'Play videos in';

  @override
  String get settingsOpenExternal => 'The player I choose';

  @override
  String get settingsOpenExternalDetail =>
      'Hands the file to VLC, MX Player or whatever opens it';

  @override
  String get settingsOpenInApp => 'SambaGo';

  @override
  String get settingsOpenInAppDetail =>
      'Plays MKV, HEVC and AC-3 that other players may refuse';

  @override
  String get settingsBrowsing => 'Browsing';

  @override
  String get settingsShowHidden => 'Show hidden files';

  @override
  String get settingsShowHiddenDetail =>
      'Files and folders the server marks hidden';

  @override
  String get settingsThumbnails => 'Thumbnails';

  @override
  String get settingsThumbnailsOff => 'Off';

  @override
  String get settingsThumbnailsUnmetered => 'Only on Wi-Fi';

  @override
  String get settingsThumbnailsAlways => 'Always';

  @override
  String get settingsThumbnailsMeteredWarning =>
      'Fetching thumbnails on mobile data can be expensive.';

  @override
  String get settingsStorage => 'Storage';

  @override
  String get settingsCacheSize => 'Cache size';

  @override
  String settingsCacheInUse(String used, String cap) {
    return '$used of $cap in use';
  }

  @override
  String get settingsTransfers => 'Transfers';

  @override
  String get settingsConcurrency => 'Transfers at once';

  @override
  String get settingsConcurrencyDetail =>
      'More is not always faster: most NAS boxes slow down past two.';

  @override
  String get settingsSmb => 'SMB';

  @override
  String get settingsSigning => 'Require signing';

  @override
  String get settingsSigningDetail =>
      'Refuses a server that will not sign the session';

  @override
  String get settingsEncryption => 'Prefer encryption';

  @override
  String get settingsEncryptionDetail =>
      'Asks for an encrypted session when the server offers one';

  @override
  String get settingsDiagnostics => 'Diagnostics';

  @override
  String get settingsVerboseLogging => 'Verbose logging';

  @override
  String get settingsVerboseLoggingDetail =>
      'Traces SMB and HTTP. Slower, and only useful for a bug report.';

  @override
  String get settingsExportDiagnostics => 'Export diagnostics';

  @override
  String get settingsExportDiagnosticsDetail =>
      'A redacted log, for a bug report. Never contains a password.';

  @override
  String get settingsAbout => 'About';

  @override
  String get settingsLicenses => 'Open-source licences';

  @override
  String settingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String get settingsReset => 'Restore defaults';

  @override
  String get settingsResetConfirm => 'Restore every setting to its default?';

  @override
  String get settingsResetDone => 'Settings restored';

  @override
  String get settingsApplyOnNextTransfer => 'Takes effect on the next transfer';

  @override
  String get diagnosticsExported => 'Diagnostics exported';

  @override
  String get diagnosticsExportFailed => 'The diagnostics could not be written';

  @override
  String get diagnosticsEmpty => 'There is nothing logged yet';

  @override
  String get diagnosticsRedactedNotice =>
      'Passwords, tokens and hostnames are removed.';

  @override
  String get errorGeneric => 'Something went wrong';

  @override
  String get discoveryTitle => 'Servers on this network';

  @override
  String get discoveryFind => 'Find servers';

  @override
  String get discoverySearching => 'Looking for servers…';

  @override
  String get discoveryNothingFound => 'No servers answered';

  @override
  String get discoveryNothingFoundDetail =>
      'Not every server advertises itself. You can still add one by typing its address.';

  @override
  String get discoveryUnavailable => 'This device cannot search the network';

  @override
  String get discoveryUnavailableDetail =>
      'Add the server by typing its address instead.';

  @override
  String get discoveryAgain => 'Search again';

  @override
  String get discoveryAddManually => 'Type an address instead';

  @override
  String discoveryCustomPort(int port) {
    return 'port $port';
  }

  @override
  String get discoveryNeverConnects =>
      'Tapping one fills in the form. Nothing connects until you say so.';

  @override
  String get localNetworkTitle => 'SambaGo needs to reach your network';

  @override
  String get localNetworkRationale =>
      'Your files are on a server on this network, so SambaGo has to be allowed to talk to it. Android asks you once.';

  @override
  String get localNetworkRationaleNote =>
      'SambaGo only connects to the servers you add. It does not scan your network.';

  @override
  String get localNetworkContinue => 'Continue';

  @override
  String get localNetworkNotNow => 'Not now';

  @override
  String get localNetworkDeniedTitle => 'Local network access is off';

  @override
  String get localNetworkDeniedBody =>
      'Android is blocking SambaGo from reaching servers on this network, so this server cannot be opened.';

  @override
  String get localNetworkDeniedRetry => 'Allow access';

  @override
  String get localNetworkPermanentBody =>
      'Android will not ask again. You can turn local network access back on in Settings.';

  @override
  String get localNetworkOpenSettings => 'Open Settings';

  @override
  String get localNetworkSettingsPath =>
      'Settings › Apps › SambaGo › Permissions › Nearby devices';

  @override
  String get backgroundTaskTitle => 'SambaGo';

  @override
  String backgroundTaskDetail(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Transferring $count files',
      one: 'Transferring 1 file',
    );
    return '$_temp0';
  }

  @override
  String get formShowPassword => 'Show password';

  @override
  String get formHidePassword => 'Hide password';

  @override
  String viewerImageLabel(String name) {
    return 'Photo: $name';
  }

  @override
  String get viewerToggleChrome => 'Show or hide the toolbar';
}

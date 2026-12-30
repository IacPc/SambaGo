import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppL10n
/// returned by `AppL10n.of(context)`.
///
/// Applications need to include `AppL10n.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppL10n.localizationsDelegates,
///   supportedLocales: AppL10n.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppL10n.supportedLocales
/// property.
abstract class AppL10n {
  AppL10n(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppL10n of(BuildContext context) {
    return Localizations.of<AppL10n>(context, AppL10n)!;
  }

  static const LocalizationsDelegate<AppL10n> delegate = _AppL10nDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('it'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SambaGo'**
  String get appTitle;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get actionDetails;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @stateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get stateLoading;

  /// No description provided for @errorDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Technical details'**
  String get errorDetailsTitle;

  /// No description provided for @serversTitle.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get serversTitle;

  /// No description provided for @serversEmpty.
  ///
  /// In en, this message translates to:
  /// **'No servers yet'**
  String get serversEmpty;

  /// No description provided for @serversEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Add a server to get started'**
  String get serversEmptyAction;

  /// No description provided for @serversAdd.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get serversAdd;

  /// No description provided for @serversEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit server'**
  String get serversEdit;

  /// No description provided for @serversLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Your saved servers could not be read'**
  String get serversLoadFailed;

  /// No description provided for @serverGuestBadge.
  ///
  /// In en, this message translates to:
  /// **'Guest'**
  String get serverGuestBadge;

  /// No description provided for @serverDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String serverDeleteTitle(String name);

  /// No description provided for @serverDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This removes the saved server and its password from this device. Nothing on the server itself is changed.'**
  String get serverDeleteBody;

  /// No description provided for @serverDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted {name}'**
  String serverDeleted(String name);

  /// No description provided for @formNewServer.
  ///
  /// In en, this message translates to:
  /// **'New server'**
  String get formNewServer;

  /// No description provided for @formDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get formDisplayName;

  /// No description provided for @formDisplayNameHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional. The host is used when this is empty.'**
  String get formDisplayNameHelp;

  /// No description provided for @formHost.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get formHost;

  /// No description provided for @formHostHelp.
  ///
  /// In en, this message translates to:
  /// **'A name, a .local name, or an IP address'**
  String get formHostHelp;

  /// No description provided for @formPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get formPort;

  /// No description provided for @formPortHelp.
  ///
  /// In en, this message translates to:
  /// **'445 unless your server was set up differently'**
  String get formPortHelp;

  /// No description provided for @formDomain.
  ///
  /// In en, this message translates to:
  /// **'Domain or workgroup'**
  String get formDomain;

  /// No description provided for @formDomainHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional. Only some servers need one.'**
  String get formDomainHelp;

  /// No description provided for @formUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get formUsername;

  /// No description provided for @formPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get formPassword;

  /// No description provided for @formPasswordKept.
  ///
  /// In en, this message translates to:
  /// **'Saved. Leave blank to keep it.'**
  String get formPasswordKept;

  /// No description provided for @formPasswordNotSaved.
  ///
  /// In en, this message translates to:
  /// **'No keyring is running, so this password cannot be saved. SambaGo will ask for it when you connect. Install or enable a keyring (GNOME Keyring, or KWallet with its Secret Service compatibility) to have it remembered.'**
  String get formPasswordNotSaved;

  /// No description provided for @passwordPromptAction.
  ///
  /// In en, this message translates to:
  /// **'Enter password'**
  String get passwordPromptAction;

  /// No description provided for @passwordPromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Password for {server}'**
  String passwordPromptTitle(String server);

  /// No description provided for @passwordPromptHelp.
  ///
  /// In en, this message translates to:
  /// **'Used until you close SambaGo. It is not saved.'**
  String get passwordPromptHelp;

  /// No description provided for @passwordPromptConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get passwordPromptConnect;

  /// No description provided for @formUseGuest.
  ///
  /// In en, this message translates to:
  /// **'Connect as guest'**
  String get formUseGuest;

  /// No description provided for @formUseGuestHelp.
  ///
  /// In en, this message translates to:
  /// **'No username or password'**
  String get formUseGuestHelp;

  /// No description provided for @formDefaultShare.
  ///
  /// In en, this message translates to:
  /// **'Default share'**
  String get formDefaultShare;

  /// No description provided for @formDefaultShareHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional. Opens straight to this share.'**
  String get formDefaultShareHelp;

  /// No description provided for @formSectionConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get formSectionConnection;

  /// No description provided for @formSectionCredentials.
  ///
  /// In en, this message translates to:
  /// **'Sign-in'**
  String get formSectionCredentials;

  /// No description provided for @formSectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get formSectionSecurity;

  /// No description provided for @formMinimumDialect.
  ///
  /// In en, this message translates to:
  /// **'Minimum SMB version'**
  String get formMinimumDialect;

  /// No description provided for @formDialectSmb2.
  ///
  /// In en, this message translates to:
  /// **'SMB 2.0.2 and later'**
  String get formDialectSmb2;

  /// No description provided for @formDialectSmb3.
  ///
  /// In en, this message translates to:
  /// **'SMB 3 only'**
  String get formDialectSmb3;

  /// No description provided for @formSigning.
  ///
  /// In en, this message translates to:
  /// **'Require signing'**
  String get formSigning;

  /// No description provided for @formSigningHelp.
  ///
  /// In en, this message translates to:
  /// **'Recommended. Windows 11 Pro requires it.'**
  String get formSigningHelp;

  /// No description provided for @formSigningGuestHelp.
  ///
  /// In en, this message translates to:
  /// **'A guest session has no key to sign with, so this does not apply.'**
  String get formSigningGuestHelp;

  /// No description provided for @formEncryption.
  ///
  /// In en, this message translates to:
  /// **'Require SMB 3 encryption'**
  String get formEncryption;

  /// No description provided for @formEncryptionHelp.
  ///
  /// In en, this message translates to:
  /// **'Slower, but hides file contents from the network.'**
  String get formEncryptionHelp;

  /// No description provided for @formShowAdminShares.
  ///
  /// In en, this message translates to:
  /// **'Show administrative shares'**
  String get formShowAdminShares;

  /// No description provided for @formShowAdminSharesHelp.
  ///
  /// In en, this message translates to:
  /// **'Shares ending in \$, such as C\$.'**
  String get formShowAdminSharesHelp;

  /// No description provided for @formDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get formDiscardTitle;

  /// No description provided for @formDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'This server has unsaved changes.'**
  String get formDiscardBody;

  /// No description provided for @formDiscardConfirm.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get formDiscardConfirm;

  /// No description provided for @formKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get formKeepEditing;

  /// No description provided for @valHostEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a host name or address'**
  String get valHostEmpty;

  /// No description provided for @valHostScheme.
  ///
  /// In en, this message translates to:
  /// **'Leave out the smb:// prefix'**
  String get valHostScheme;

  /// No description provided for @valHostPath.
  ///
  /// In en, this message translates to:
  /// **'Enter the host on its own. The share has its own field.'**
  String get valHostPath;

  /// No description provided for @valHostSpace.
  ///
  /// In en, this message translates to:
  /// **'A host cannot contain a space'**
  String get valHostSpace;

  /// No description provided for @valHostPort.
  ///
  /// In en, this message translates to:
  /// **'Put the port in the Port field'**
  String get valHostPort;

  /// No description provided for @valPortNotANumber.
  ///
  /// In en, this message translates to:
  /// **'A port is a number'**
  String get valPortNotANumber;

  /// No description provided for @valPortRange.
  ///
  /// In en, this message translates to:
  /// **'A port is between 1 and 65535'**
  String get valPortRange;

  /// No description provided for @valShareSeparator.
  ///
  /// In en, this message translates to:
  /// **'Enter the share name on its own, with no slashes'**
  String get valShareSeparator;

  /// No description provided for @valShareIllegal.
  ///
  /// In en, this message translates to:
  /// **'That name has a character SMB cannot use'**
  String get valShareIllegal;

  /// No description provided for @valUsernameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a username, or turn on guest'**
  String get valUsernameRequired;

  /// No description provided for @testConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get testConnection;

  /// No description provided for @testRunning.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get testRunning;

  /// No description provided for @testSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get testSucceeded;

  /// No description provided for @testSucceededDetail.
  ///
  /// In en, this message translates to:
  /// **'SMB {dialect} in {milliseconds} ms'**
  String testSucceededDetail(String dialect, int milliseconds);

  /// No description provided for @testSigned.
  ///
  /// In en, this message translates to:
  /// **'signed'**
  String get testSigned;

  /// No description provided for @testEncrypted.
  ///
  /// In en, this message translates to:
  /// **'encrypted'**
  String get testEncrypted;

  /// No description provided for @testUnsigned.
  ///
  /// In en, this message translates to:
  /// **'not signed'**
  String get testUnsigned;

  /// No description provided for @testFailedAt.
  ///
  /// In en, this message translates to:
  /// **'Stopped while {step}'**
  String testFailedAt(String step);

  /// No description provided for @stepDns.
  ///
  /// In en, this message translates to:
  /// **'finding the server'**
  String get stepDns;

  /// No description provided for @stepTcp.
  ///
  /// In en, this message translates to:
  /// **'opening a connection'**
  String get stepTcp;

  /// No description provided for @stepDialect.
  ///
  /// In en, this message translates to:
  /// **'agreeing on an SMB version'**
  String get stepDialect;

  /// No description provided for @stepAuthentication.
  ///
  /// In en, this message translates to:
  /// **'signing in'**
  String get stepAuthentication;

  /// No description provided for @stepTreeConnect.
  ///
  /// In en, this message translates to:
  /// **'opening the share'**
  String get stepTreeConnect;

  /// No description provided for @guestWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect as guest?'**
  String get guestWarningTitle;

  /// No description provided for @guestWarningBody.
  ///
  /// In en, this message translates to:
  /// **'A guest session is not signed in as anyone, so it cannot be signed or encrypted. Others on this network can see what you browse and could alter what you receive.\n\nMany servers refuse guests. Windows 11 Pro does by default.'**
  String get guestWarningBody;

  /// No description provided for @guestWarningConfirm.
  ///
  /// In en, this message translates to:
  /// **'Connect as guest'**
  String get guestWarningConfirm;

  /// No description provided for @guestWarningRemember.
  ///
  /// In en, this message translates to:
  /// **'Do not warn me again'**
  String get guestWarningRemember;

  /// No description provided for @sharesTitle.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get sharesTitle;

  /// No description provided for @sharesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No shares to show'**
  String get sharesEmpty;

  /// No description provided for @sharesEmptyHelp.
  ///
  /// In en, this message translates to:
  /// **'This server has no shares this app can browse.'**
  String get sharesEmptyHelp;

  /// No description provided for @sharesOpenNamed.
  ///
  /// In en, this message translates to:
  /// **'Open a share by name'**
  String get sharesOpenNamed;

  /// No description provided for @sharesNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Share name'**
  String get sharesNameLabel;

  /// No description provided for @sharesOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get sharesOpen;

  /// No description provided for @sharesEnumerationDeniedHelp.
  ///
  /// In en, this message translates to:
  /// **'This server will not list its shares. If you know the name of one, you can open it directly.'**
  String get sharesEnumerationDeniedHelp;

  /// No description provided for @browserEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get browserEmpty;

  /// No description provided for @browserFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Filter by name'**
  String get browserFilterHint;

  /// No description provided for @browserFilterNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Nothing here matches “{query}”'**
  String browserFilterNoMatch(String query);

  /// No description provided for @browserClearFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear filter'**
  String get browserClearFilter;

  /// No description provided for @browserRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get browserRefresh;

  /// No description provided for @browserSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get browserSortBy;

  /// No description provided for @browserSortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get browserSortName;

  /// No description provided for @browserSortModified.
  ///
  /// In en, this message translates to:
  /// **'Date modified'**
  String get browserSortModified;

  /// No description provided for @browserSortSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get browserSortSize;

  /// No description provided for @browserSortType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get browserSortType;

  /// No description provided for @browserSortAscending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get browserSortAscending;

  /// No description provided for @browserSortDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get browserSortDescending;

  /// No description provided for @browserFoldersFirst.
  ///
  /// In en, this message translates to:
  /// **'Folders first'**
  String get browserFoldersFirst;

  /// No description provided for @browserShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get browserShowHidden;

  /// No description provided for @browserViewList.
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get browserViewList;

  /// No description provided for @browserViewGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get browserViewGrid;

  /// No description provided for @browserNameNotOpenable.
  ///
  /// In en, this message translates to:
  /// **'That name cannot be opened'**
  String get browserNameNotOpenable;

  /// No description provided for @browserFolderLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get browserFolderLabel;

  /// No description provided for @browserParent.
  ///
  /// In en, this message translates to:
  /// **'Up one level'**
  String get browserParent;

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No items} =1{1 item} other{{count} items}}'**
  String itemsCount(int count);

  /// No description provided for @foldersAndFiles.
  ///
  /// In en, this message translates to:
  /// **'{folders, plural, =0{} =1{1 folder} other{{folders} folders}}{separator}{files, plural, =0{} =1{1 file} other{{files} files}}'**
  String foldersAndFiles(int folders, int files, String separator);

  /// No description provided for @bytesPerSecond.
  ///
  /// In en, this message translates to:
  /// **'{value}/s'**
  String bytesPerSecond(String value);

  /// No description provided for @transfersTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get transfersTitle;

  /// No description provided for @transfersEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transfers yet'**
  String get transfersEmpty;

  /// No description provided for @transfersEmptyDetail.
  ///
  /// In en, this message translates to:
  /// **'Files you download from a share show up here.'**
  String get transfersEmptyDetail;

  /// No description provided for @transfersLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'The transfer queue could not be read'**
  String get transfersLoadFailed;

  /// No description provided for @transfersActive.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 transfer} other{{count} transfers}}'**
  String transfersActive(int count);

  /// No description provided for @transfersSectionActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get transfersSectionActive;

  /// No description provided for @transfersSectionFinished.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get transfersSectionFinished;

  /// No description provided for @transferStateQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get transferStateQueued;

  /// No description provided for @transferStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get transferStateRunning;

  /// No description provided for @transferStatePaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get transferStatePaused;

  /// No description provided for @transferStateWaitingForNetwork.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a network'**
  String get transferStateWaitingForNetwork;

  /// No description provided for @transferStateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get transferStateFailed;

  /// No description provided for @transferStateCompleted.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get transferStateCompleted;

  /// No description provided for @transferStateCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get transferStateCancelled;

  /// No description provided for @transferPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get transferPause;

  /// No description provided for @transferResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get transferResume;

  /// No description provided for @transferCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel transfer'**
  String get transferCancel;

  /// No description provided for @transferRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get transferRetry;

  /// No description provided for @transferPauseAll.
  ///
  /// In en, this message translates to:
  /// **'Pause all'**
  String get transferPauseAll;

  /// No description provided for @transferResumeAll.
  ///
  /// In en, this message translates to:
  /// **'Resume all'**
  String get transferResumeAll;

  /// No description provided for @transferCancelAll.
  ///
  /// In en, this message translates to:
  /// **'Cancel all'**
  String get transferCancelAll;

  /// No description provided for @transferClearFinished.
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get transferClearFinished;

  /// No description provided for @transferClearedFinished.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing to clear} =1{Cleared 1 finished transfer} other{Cleared {count} finished transfers}}'**
  String transferClearedFinished(int count);

  /// No description provided for @transferProgressOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String transferProgressOf(String done, String total);

  /// No description provided for @transferEta.
  ///
  /// In en, this message translates to:
  /// **'{duration} left'**
  String transferEta(String duration);

  /// No description provided for @transferCancelAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancel every unfinished transfer?'**
  String get transferCancelAllTitle;

  /// No description provided for @transferCancelAllBody.
  ///
  /// In en, this message translates to:
  /// **'Partly downloaded files are discarded. Finished ones are kept.'**
  String get transferCancelAllBody;

  /// No description provided for @transferQueued.
  ///
  /// In en, this message translates to:
  /// **'Added to transfers'**
  String get transferQueued;

  /// No description provided for @transferQueueFailed.
  ///
  /// In en, this message translates to:
  /// **'That could not be added to the transfers'**
  String get transferQueueFailed;

  /// No description provided for @transfersNotificationsHidden.
  ///
  /// In en, this message translates to:
  /// **'Transfers will run, but the progress notification is hidden until you allow notifications.'**
  String get transfersNotificationsHidden;

  /// No description provided for @transferRestartedSizeChanged.
  ///
  /// In en, this message translates to:
  /// **'{name} changed on the server, so it restarted'**
  String transferRestartedSizeChanged(String name);

  /// No description provided for @browserDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get browserDownload;

  /// No description provided for @browserDownloadFolderUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Folders cannot be downloaded yet'**
  String get browserDownloadFolderUnsupported;

  /// No description provided for @browserSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get browserSelect;

  /// No description provided for @browserSelectionTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 selected} other{{count} selected}}'**
  String browserSelectionTitle(int count);

  /// No description provided for @browserSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get browserSelectAll;

  /// No description provided for @browserSelectNone.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get browserSelectNone;

  /// No description provided for @browserCancelSelection.
  ///
  /// In en, this message translates to:
  /// **'Done selecting'**
  String get browserCancelSelection;

  /// No description provided for @browserNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get browserNewFolder;

  /// No description provided for @browserNewFolderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get browserNewFolderName;

  /// No description provided for @browserNewFolderCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get browserNewFolderCreate;

  /// No description provided for @browserNewFolderCreated.
  ///
  /// In en, this message translates to:
  /// **'Created “{name}”'**
  String browserNewFolderCreated(String name);

  /// No description provided for @browserRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get browserRename;

  /// No description provided for @browserRenameTo.
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get browserRenameTo;

  /// No description provided for @browserRenameSave.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get browserRenameSave;

  /// No description provided for @browserRenamed.
  ///
  /// In en, this message translates to:
  /// **'Renamed to “{name}”'**
  String browserRenamed(String name);

  /// No description provided for @browserDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get browserDelete;

  /// No description provided for @browserDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete this item?} other{Delete {count} items?}}'**
  String browserDeleteConfirmTitle(int count);

  /// No description provided for @browserDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get browserDeleteConfirmBody;

  /// No description provided for @browserDeleteConfirmFolderBody.
  ///
  /// In en, this message translates to:
  /// **'A folder is deleted with everything inside it. This cannot be undone.'**
  String get browserDeleteConfirmFolderBody;

  /// No description provided for @browserDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get browserDeleteConfirm;

  /// No description provided for @browserDeleted.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Deleted 1 item} other{Deleted {count} items}}'**
  String browserDeleted(int count);

  /// No description provided for @browserDeletedPartly.
  ///
  /// In en, this message translates to:
  /// **'Deleted {done} of {total}'**
  String browserDeletedPartly(int done, int total);

  /// No description provided for @browserDeleteNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing was deleted'**
  String get browserDeleteNothing;

  /// No description provided for @browserNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Type a name'**
  String get browserNameEmpty;

  /// No description provided for @browserNameIllegal.
  ///
  /// In en, this message translates to:
  /// **'That name uses a character SMB does not allow'**
  String get browserNameIllegal;

  /// No description provided for @browserNameTaken.
  ///
  /// In en, this message translates to:
  /// **'Something with that name is already here'**
  String get browserNameTaken;

  /// No description provided for @browserProperties.
  ///
  /// In en, this message translates to:
  /// **'Properties'**
  String get browserProperties;

  /// No description provided for @browserPropertyName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get browserPropertyName;

  /// No description provided for @browserPropertyKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get browserPropertyKind;

  /// No description provided for @browserPropertySize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get browserPropertySize;

  /// No description provided for @browserPropertyModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get browserPropertyModified;

  /// No description provided for @browserPropertyCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get browserPropertyCreated;

  /// No description provided for @browserPropertyPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get browserPropertyPath;

  /// No description provided for @browserPropertyServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get browserPropertyServer;

  /// No description provided for @browserPropertyAttributes.
  ///
  /// In en, this message translates to:
  /// **'Attributes'**
  String get browserPropertyAttributes;

  /// No description provided for @browserAttributeHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get browserAttributeHidden;

  /// No description provided for @browserAttributeReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get browserAttributeReadOnly;

  /// No description provided for @browserAttributeNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get browserAttributeNone;

  /// No description provided for @browserCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get browserCopyPath;

  /// No description provided for @browserPathCopied.
  ///
  /// In en, this message translates to:
  /// **'Path copied'**
  String get browserPathCopied;

  /// No description provided for @uploadHere.
  ///
  /// In en, this message translates to:
  /// **'Upload files here'**
  String get uploadHere;

  /// No description provided for @uploadPick.
  ///
  /// In en, this message translates to:
  /// **'Choose files'**
  String get uploadPick;

  /// No description provided for @uploadNothingPicked.
  ///
  /// In en, this message translates to:
  /// **'No files chosen'**
  String get uploadNothingPicked;

  /// No description provided for @uploadQueued.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file queued to upload} other{{count} files queued to upload}}'**
  String uploadQueued(int count);

  /// No description provided for @uploadUnreadable.
  ///
  /// In en, this message translates to:
  /// **'That file could not be read'**
  String get uploadUnreadable;

  /// No description provided for @uploadSharedQueued.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shared file queued} other{{count} shared files queued}}'**
  String uploadSharedQueued(int count);

  /// No description provided for @uploadSharedNoDestination.
  ///
  /// In en, this message translates to:
  /// **'Open a folder first, then share the file again'**
  String get uploadSharedNoDestination;

  /// No description provided for @conflictTitle.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is already there'**
  String conflictTitle(String name);

  /// No description provided for @conflictBody.
  ///
  /// In en, this message translates to:
  /// **'Choose what to do with it.'**
  String get conflictBody;

  /// No description provided for @conflictOverwrite.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get conflictOverwrite;

  /// No description provided for @conflictOverwriteDetail.
  ///
  /// In en, this message translates to:
  /// **'The file on the server is replaced.'**
  String get conflictOverwriteDetail;

  /// No description provided for @conflictKeepBoth.
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get conflictKeepBoth;

  /// No description provided for @conflictKeepBothDetail.
  ///
  /// In en, this message translates to:
  /// **'Uploaded alongside, as “{name}”.'**
  String conflictKeepBothDetail(String name);

  /// No description provided for @conflictSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get conflictSkip;

  /// No description provided for @conflictSkipDetail.
  ///
  /// In en, this message translates to:
  /// **'Nothing is uploaded and the file stays as it is.'**
  String get conflictSkipDetail;

  /// No description provided for @conflictApplyToAll.
  ///
  /// In en, this message translates to:
  /// **'Do this for the rest too'**
  String get conflictApplyToAll;

  /// No description provided for @conflictResolveAction.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get conflictResolveAction;

  /// No description provided for @conflictPending.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 upload needs an answer} other{{count} uploads need an answer}}'**
  String conflictPending(int count);

  /// No description provided for @conflictAppliedToAll.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Applied to 1 upload} other{Applied to {count} uploads}}'**
  String conflictAppliedToAll(int count);

  /// No description provided for @transferDirectionUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get transferDirectionUpload;

  /// No description provided for @transferDirectionDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get transferDirectionDownload;

  /// No description provided for @transferUploadSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped; the file was already there'**
  String get transferUploadSkipped;

  /// No description provided for @transferUploadKeptBoth.
  ///
  /// In en, this message translates to:
  /// **'Uploaded as “{name}”'**
  String transferUploadKeptBoth(String name);

  /// No description provided for @transferChannelName.
  ///
  /// In en, this message translates to:
  /// **'File transfers'**
  String get transferChannelName;

  /// No description provided for @transferChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Shows how far the current downloads have got. Dismissing it does not stop them.'**
  String get transferChannelDescription;

  /// No description provided for @transferNotifyIdle.
  ///
  /// In en, this message translates to:
  /// **'No transfers running'**
  String get transferNotifyIdle;

  /// No description provided for @transferNotifyDownloading.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Downloading 1 file} other{Downloading {count} files}}'**
  String transferNotifyDownloading(int count);

  /// No description provided for @transferNotifyDownloadingPercent.
  ///
  /// In en, this message translates to:
  /// **'{body} · {percent}%'**
  String transferNotifyDownloadingPercent(String body, int percent);

  /// No description provided for @transferNotifyWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for a network'**
  String get transferNotifyWaiting;

  /// No description provided for @transferNotifyPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused — open SambaGo to continue'**
  String get transferNotifyPaused;

  /// No description provided for @downloadLocationTitle.
  ///
  /// In en, this message translates to:
  /// **'Download location'**
  String get downloadLocationTitle;

  /// No description provided for @downloadLocationDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloadLocationDownloads;

  /// No description provided for @downloadLocationDownloadsDetail.
  ///
  /// In en, this message translates to:
  /// **'The phone\'s own Downloads folder'**
  String get downloadLocationDownloadsDetail;

  /// No description provided for @downloadLocationChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder…'**
  String get downloadLocationChoose;

  /// No description provided for @downloadLocationChosen.
  ///
  /// In en, this message translates to:
  /// **'Saving to {name}'**
  String downloadLocationChosen(String name);

  /// No description provided for @downloadLocationUnreachable.
  ///
  /// In en, this message translates to:
  /// **'That folder can no longer be reached, so Downloads is used instead'**
  String get downloadLocationUnreachable;

  /// No description provided for @downloadLocationIosDetail.
  ///
  /// In en, this message translates to:
  /// **'The SambaGo folder in Files'**
  String get downloadLocationIosDetail;

  /// No description provided for @errHostNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t find that host'**
  String get errHostNotFoundTitle;

  /// No description provided for @errHostNotFoundFix.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling. If it is a .local name, make sure you are on the same network as the server.'**
  String get errHostNotFoundFix;

  /// No description provided for @errHostUnreachableTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach that host'**
  String get errHostUnreachableTitle;

  /// No description provided for @errHostUnreachableFix.
  ///
  /// In en, this message translates to:
  /// **'The address answered to nothing on this port. Check the port, and that file sharing is switched on.'**
  String get errHostUnreachableFix;

  /// No description provided for @errDialectUnsupportedTitle.
  ///
  /// In en, this message translates to:
  /// **'Server refused SMB 2 or later'**
  String get errDialectUnsupportedTitle;

  /// No description provided for @errDialectUnsupportedFix.
  ///
  /// In en, this message translates to:
  /// **'It probably speaks only SMB 1, which is insecure and not supported. Enable SMB 2 or later on the server.'**
  String get errDialectUnsupportedFix;

  /// No description provided for @errSigningRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Server requires SMB signing'**
  String get errSigningRequiredTitle;

  /// No description provided for @errSigningRequiredFix.
  ///
  /// In en, this message translates to:
  /// **'Turn on “Require signing” for this server. A guest session cannot be signed, so you will need a username and password.'**
  String get errSigningRequiredFix;

  /// No description provided for @errGuestDisabledTitle.
  ///
  /// In en, this message translates to:
  /// **'Guest access is off on this server'**
  String get errGuestDisabledTitle;

  /// No description provided for @errGuestDisabledFix.
  ///
  /// In en, this message translates to:
  /// **'Enter a username and password. Windows 11 Pro blocks guests by default.'**
  String get errGuestDisabledFix;

  /// No description provided for @errAuthenticationFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Wrong user name or password'**
  String get errAuthenticationFailedTitle;

  /// No description provided for @errAuthenticationFailedFix.
  ///
  /// In en, this message translates to:
  /// **'Check all three of the username, the password and the domain. Some servers want the domain or the computer name.'**
  String get errAuthenticationFailedFix;

  /// No description provided for @errAccessDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Access denied'**
  String get errAccessDeniedTitle;

  /// No description provided for @errAccessDeniedFix.
  ///
  /// In en, this message translates to:
  /// **'The sign-in worked, but this account may not do that. Check the share\'s permissions on the server.'**
  String get errAccessDeniedFix;

  /// No description provided for @errAccountUnusableTitle.
  ///
  /// In en, this message translates to:
  /// **'That account cannot be used'**
  String get errAccountUnusableTitle;

  /// No description provided for @errAccountUnusableFix.
  ///
  /// In en, this message translates to:
  /// **'It may be disabled, locked out, expired, or waiting for a new password. An administrator will need to look at it.'**
  String get errAccountUnusableFix;

  /// No description provided for @errShareNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'No share by that name'**
  String get errShareNotFoundTitle;

  /// No description provided for @errShareNotFoundFix.
  ///
  /// In en, this message translates to:
  /// **'Check the spelling, or go back and pick one from the list.'**
  String get errShareNotFoundFix;

  /// No description provided for @errNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'That file or folder is gone'**
  String get errNotFoundTitle;

  /// No description provided for @errNotFoundFix.
  ///
  /// In en, this message translates to:
  /// **'It may have been moved or deleted. Refresh to see what is there now.'**
  String get errNotFoundFix;

  /// No description provided for @errAlreadyExistsTitle.
  ///
  /// In en, this message translates to:
  /// **'Something is already called that'**
  String get errAlreadyExistsTitle;

  /// No description provided for @errAlreadyExistsFix.
  ///
  /// In en, this message translates to:
  /// **'Choose another name.'**
  String get errAlreadyExistsFix;

  /// No description provided for @errDirectoryNotEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'That folder is not empty'**
  String get errDirectoryNotEmptyTitle;

  /// No description provided for @errDirectoryNotEmptyFix.
  ///
  /// In en, this message translates to:
  /// **'Empty it first, or delete it with its contents.'**
  String get errDirectoryNotEmptyFix;

  /// No description provided for @errNoSpaceTitle.
  ///
  /// In en, this message translates to:
  /// **'The server is out of space'**
  String get errNoSpaceTitle;

  /// No description provided for @errNoSpaceFix.
  ///
  /// In en, this message translates to:
  /// **'Free some space on the share and try again.'**
  String get errNoSpaceFix;

  /// No description provided for @errSharingViolationTitle.
  ///
  /// In en, this message translates to:
  /// **'Another program is using that file'**
  String get errSharingViolationTitle;

  /// No description provided for @errSharingViolationFix.
  ///
  /// In en, this message translates to:
  /// **'Close it wherever it is open and try again.'**
  String get errSharingViolationFix;

  /// No description provided for @errReadOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'That is read-only'**
  String get errReadOnlyTitle;

  /// No description provided for @errReadOnlyFix.
  ///
  /// In en, this message translates to:
  /// **'The share or the file does not allow changes.'**
  String get errReadOnlyFix;

  /// No description provided for @errDfsTitle.
  ///
  /// In en, this message translates to:
  /// **'That path leads somewhere else'**
  String get errDfsTitle;

  /// No description provided for @errDfsFix.
  ///
  /// In en, this message translates to:
  /// **'The server answered with a DFS referral, which this app does not follow. Connect to the server that actually holds the files.'**
  String get errDfsFix;

  /// No description provided for @errTimeoutTitle.
  ///
  /// In en, this message translates to:
  /// **'The server stopped responding'**
  String get errTimeoutTitle;

  /// No description provided for @errTimeoutFix.
  ///
  /// In en, this message translates to:
  /// **'It may be busy or asleep. Check the network and try again.'**
  String get errTimeoutFix;

  /// No description provided for @errConnectionLostTitle.
  ///
  /// In en, this message translates to:
  /// **'The connection dropped'**
  String get errConnectionLostTitle;

  /// No description provided for @errConnectionLostFix.
  ///
  /// In en, this message translates to:
  /// **'Try again. If it keeps happening, check for Wi-Fi trouble or a sleeping server.'**
  String get errConnectionLostFix;

  /// No description provided for @errLocalNetworkDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Local network access is off'**
  String get errLocalNetworkDeniedTitle;

  /// No description provided for @errLocalNetworkDeniedFix.
  ///
  /// In en, this message translates to:
  /// **'SambaGo needs permission to reach devices on your network. Grant it in system settings and try again.'**
  String get errLocalNetworkDeniedFix;

  /// No description provided for @errCancelledTitle.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get errCancelledTitle;

  /// No description provided for @errCancelledFix.
  ///
  /// In en, this message translates to:
  /// **''**
  String get errCancelledFix;

  /// No description provided for @errUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errUnknownTitle;

  /// No description provided for @errUnknownFix.
  ///
  /// In en, this message translates to:
  /// **'Try again. The details below may help if it keeps happening.'**
  String get errUnknownFix;

  /// No description provided for @playbackOpen.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playbackOpen;

  /// No description provided for @playbackOpenWith.
  ///
  /// In en, this message translates to:
  /// **'Open with…'**
  String get playbackOpenWith;

  /// No description provided for @playbackOpenInApp.
  ///
  /// In en, this message translates to:
  /// **'Play in SambaGo'**
  String get playbackOpenInApp;

  /// No description provided for @playbackView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get playbackView;

  /// No description provided for @playbackShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get playbackShare;

  /// No description provided for @playbackPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing…'**
  String get playbackPreparing;

  /// No description provided for @playbackPreparingNamed.
  ///
  /// In en, this message translates to:
  /// **'Preparing “{name}”…'**
  String playbackPreparingNamed(String name);

  /// No description provided for @playbackFetching.
  ///
  /// In en, this message translates to:
  /// **'Fetching {done} of {total}'**
  String playbackFetching(String done, String total);

  /// No description provided for @playbackNoPlayer.
  ///
  /// In en, this message translates to:
  /// **'No app on this phone can play this file'**
  String get playbackNoPlayer;

  /// No description provided for @playbackNoPlayerBody.
  ///
  /// In en, this message translates to:
  /// **'Install a player such as VLC or MX Player, or play it in SambaGo.'**
  String get playbackNoPlayerBody;

  /// No description provided for @playbackNoViewer.
  ///
  /// In en, this message translates to:
  /// **'No app on this phone can open this file'**
  String get playbackNoViewer;

  /// No description provided for @playbackCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'The local media server could not start'**
  String get playbackCouldNotStart;

  /// No description provided for @playbackResumeTitle.
  ///
  /// In en, this message translates to:
  /// **'Resume “{name}”?'**
  String playbackResumeTitle(String name);

  /// No description provided for @playbackResumeBody.
  ///
  /// In en, this message translates to:
  /// **'You stopped at {position}.'**
  String playbackResumeBody(String position);

  /// No description provided for @playbackResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get playbackResume;

  /// No description provided for @playbackFromStart.
  ///
  /// In en, this message translates to:
  /// **'From the start'**
  String get playbackFromStart;

  /// No description provided for @playbackStreamingChannel.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get playbackStreamingChannel;

  /// No description provided for @playbackStreamingChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Shown while a file is being streamed to a player'**
  String get playbackStreamingChannelDescription;

  /// No description provided for @playbackStreamingTitle.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get playbackStreamingTitle;

  /// No description provided for @playbackStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get playbackStop;

  /// No description provided for @playbackStopped.
  ///
  /// In en, this message translates to:
  /// **'Streaming stopped'**
  String get playbackStopped;

  /// No description provided for @playbackSubtitleTrack.
  ///
  /// In en, this message translates to:
  /// **'Subtitles: {name}'**
  String playbackSubtitleTrack(String name);

  /// No description provided for @playbackNoSubtitles.
  ///
  /// In en, this message translates to:
  /// **'No subtitles found next to this file'**
  String get playbackNoSubtitles;

  /// No description provided for @viewerOf.
  ///
  /// In en, this message translates to:
  /// **'{index} of {total}'**
  String viewerOf(int index, int total);

  /// No description provided for @viewerFailed.
  ///
  /// In en, this message translates to:
  /// **'This image could not be loaded'**
  String get viewerFailed;

  /// No description provided for @viewerRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get viewerRetry;

  /// No description provided for @playerBuffering.
  ///
  /// In en, this message translates to:
  /// **'Buffering…'**
  String get playerBuffering;

  /// No description provided for @playerFailed.
  ///
  /// In en, this message translates to:
  /// **'This file could not be played'**
  String get playerFailed;

  /// No description provided for @playerFailedBody.
  ///
  /// In en, this message translates to:
  /// **'The device may not be able to decode it. Try an external player.'**
  String get playerFailedBody;

  /// No description provided for @playerPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playerPlay;

  /// No description provided for @playerPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get playerPause;

  /// No description provided for @playerReplay.
  ///
  /// In en, this message translates to:
  /// **'Play again'**
  String get playerReplay;

  /// No description provided for @playerSubtitlesOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get playerSubtitlesOff;

  /// No description provided for @playerSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get playerSubtitles;

  /// No description provided for @cacheClear.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get cacheClear;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Freed {size}'**
  String cacheCleared(String size);

  /// No description provided for @actionMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get actionMore;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsOpen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsOpen;

  /// No description provided for @settingsPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsPlayback;

  /// No description provided for @settingsDefaultOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Play videos in'**
  String get settingsDefaultOpenAction;

  /// No description provided for @settingsOpenExternal.
  ///
  /// In en, this message translates to:
  /// **'The player I choose'**
  String get settingsOpenExternal;

  /// No description provided for @settingsOpenExternalDetail.
  ///
  /// In en, this message translates to:
  /// **'Hands the file to VLC, MX Player or whatever opens it'**
  String get settingsOpenExternalDetail;

  /// No description provided for @settingsOpenInApp.
  ///
  /// In en, this message translates to:
  /// **'SambaGo'**
  String get settingsOpenInApp;

  /// No description provided for @settingsOpenInAppDetail.
  ///
  /// In en, this message translates to:
  /// **'Plays MKV, HEVC and AC-3 that other players may refuse'**
  String get settingsOpenInAppDetail;

  /// No description provided for @settingsBrowsing.
  ///
  /// In en, this message translates to:
  /// **'Browsing'**
  String get settingsBrowsing;

  /// No description provided for @settingsShowHidden.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get settingsShowHidden;

  /// No description provided for @settingsShowHiddenDetail.
  ///
  /// In en, this message translates to:
  /// **'Files and folders the server marks hidden'**
  String get settingsShowHiddenDetail;

  /// No description provided for @settingsThumbnails.
  ///
  /// In en, this message translates to:
  /// **'Thumbnails'**
  String get settingsThumbnails;

  /// No description provided for @settingsThumbnailsOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingsThumbnailsOff;

  /// No description provided for @settingsThumbnailsUnmetered.
  ///
  /// In en, this message translates to:
  /// **'Only on Wi-Fi'**
  String get settingsThumbnailsUnmetered;

  /// No description provided for @settingsThumbnailsAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get settingsThumbnailsAlways;

  /// No description provided for @settingsThumbnailsMeteredWarning.
  ///
  /// In en, this message translates to:
  /// **'Fetching thumbnails on mobile data can be expensive.'**
  String get settingsThumbnailsMeteredWarning;

  /// No description provided for @settingsStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsStorage;

  /// No description provided for @settingsCacheSize.
  ///
  /// In en, this message translates to:
  /// **'Cache size'**
  String get settingsCacheSize;

  /// No description provided for @settingsCacheInUse.
  ///
  /// In en, this message translates to:
  /// **'{used} of {cap} in use'**
  String settingsCacheInUse(String used, String cap);

  /// No description provided for @settingsTransfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get settingsTransfers;

  /// No description provided for @settingsConcurrency.
  ///
  /// In en, this message translates to:
  /// **'Transfers at once'**
  String get settingsConcurrency;

  /// No description provided for @settingsConcurrencyDetail.
  ///
  /// In en, this message translates to:
  /// **'More is not always faster: most NAS boxes slow down past two.'**
  String get settingsConcurrencyDetail;

  /// No description provided for @settingsSmb.
  ///
  /// In en, this message translates to:
  /// **'SMB'**
  String get settingsSmb;

  /// No description provided for @settingsSigning.
  ///
  /// In en, this message translates to:
  /// **'Require signing'**
  String get settingsSigning;

  /// No description provided for @settingsSigningDetail.
  ///
  /// In en, this message translates to:
  /// **'Refuses a server that will not sign the session'**
  String get settingsSigningDetail;

  /// No description provided for @settingsEncryption.
  ///
  /// In en, this message translates to:
  /// **'Prefer encryption'**
  String get settingsEncryption;

  /// No description provided for @settingsEncryptionDetail.
  ///
  /// In en, this message translates to:
  /// **'Asks for an encrypted session when the server offers one'**
  String get settingsEncryptionDetail;

  /// No description provided for @settingsDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get settingsDiagnostics;

  /// No description provided for @settingsVerboseLogging.
  ///
  /// In en, this message translates to:
  /// **'Verbose logging'**
  String get settingsVerboseLogging;

  /// No description provided for @settingsVerboseLoggingDetail.
  ///
  /// In en, this message translates to:
  /// **'Traces SMB and HTTP. Slower, and only useful for a bug report.'**
  String get settingsVerboseLoggingDetail;

  /// No description provided for @settingsExportDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Export diagnostics'**
  String get settingsExportDiagnostics;

  /// No description provided for @settingsExportDiagnosticsDetail.
  ///
  /// In en, this message translates to:
  /// **'A redacted log, for a bug report. Never contains a password.'**
  String get settingsExportDiagnosticsDetail;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get settingsLicenses;

  /// No description provided for @settingsVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String settingsVersion(String version);

  /// No description provided for @settingsReset.
  ///
  /// In en, this message translates to:
  /// **'Restore defaults'**
  String get settingsReset;

  /// No description provided for @settingsResetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore every setting to its default?'**
  String get settingsResetConfirm;

  /// No description provided for @settingsResetDone.
  ///
  /// In en, this message translates to:
  /// **'Settings restored'**
  String get settingsResetDone;

  /// No description provided for @settingsApplyOnNextTransfer.
  ///
  /// In en, this message translates to:
  /// **'Takes effect on the next transfer'**
  String get settingsApplyOnNextTransfer;

  /// No description provided for @diagnosticsExported.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics exported'**
  String get diagnosticsExported;

  /// No description provided for @diagnosticsExportFailed.
  ///
  /// In en, this message translates to:
  /// **'The diagnostics could not be written'**
  String get diagnosticsExportFailed;

  /// No description provided for @diagnosticsEmpty.
  ///
  /// In en, this message translates to:
  /// **'There is nothing logged yet'**
  String get diagnosticsEmpty;

  /// No description provided for @diagnosticsRedactedNotice.
  ///
  /// In en, this message translates to:
  /// **'Passwords, tokens and hostnames are removed.'**
  String get diagnosticsRedactedNotice;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// No description provided for @discoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Servers on this network'**
  String get discoveryTitle;

  /// No description provided for @discoveryFind.
  ///
  /// In en, this message translates to:
  /// **'Find servers'**
  String get discoveryFind;

  /// No description provided for @discoverySearching.
  ///
  /// In en, this message translates to:
  /// **'Looking for servers…'**
  String get discoverySearching;

  /// No description provided for @discoveryNothingFound.
  ///
  /// In en, this message translates to:
  /// **'No servers answered'**
  String get discoveryNothingFound;

  /// No description provided for @discoveryNothingFoundDetail.
  ///
  /// In en, this message translates to:
  /// **'Not every server advertises itself. You can still add one by typing its address.'**
  String get discoveryNothingFoundDetail;

  /// No description provided for @discoveryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This device cannot search the network'**
  String get discoveryUnavailable;

  /// No description provided for @discoveryUnavailableDetail.
  ///
  /// In en, this message translates to:
  /// **'Add the server by typing its address instead.'**
  String get discoveryUnavailableDetail;

  /// No description provided for @discoveryAgain.
  ///
  /// In en, this message translates to:
  /// **'Search again'**
  String get discoveryAgain;

  /// No description provided for @discoveryAddManually.
  ///
  /// In en, this message translates to:
  /// **'Type an address instead'**
  String get discoveryAddManually;

  /// No description provided for @discoveryCustomPort.
  ///
  /// In en, this message translates to:
  /// **'port {port}'**
  String discoveryCustomPort(int port);

  /// No description provided for @discoveryNeverConnects.
  ///
  /// In en, this message translates to:
  /// **'Tapping one fills in the form. Nothing connects until you say so.'**
  String get discoveryNeverConnects;

  /// No description provided for @localNetworkTitle.
  ///
  /// In en, this message translates to:
  /// **'SambaGo needs to reach your network'**
  String get localNetworkTitle;

  /// No description provided for @localNetworkRationale.
  ///
  /// In en, this message translates to:
  /// **'Your files are on a server on this network, so SambaGo has to be allowed to talk to it. Android asks you once.'**
  String get localNetworkRationale;

  /// No description provided for @localNetworkRationaleNote.
  ///
  /// In en, this message translates to:
  /// **'SambaGo only connects to the servers you add. It does not scan your network.'**
  String get localNetworkRationaleNote;

  /// No description provided for @localNetworkContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get localNetworkContinue;

  /// No description provided for @localNetworkNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get localNetworkNotNow;

  /// No description provided for @localNetworkDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Local network access is off'**
  String get localNetworkDeniedTitle;

  /// No description provided for @localNetworkDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'Android is blocking SambaGo from reaching servers on this network, so this server cannot be opened.'**
  String get localNetworkDeniedBody;

  /// No description provided for @localNetworkDeniedRetry.
  ///
  /// In en, this message translates to:
  /// **'Allow access'**
  String get localNetworkDeniedRetry;

  /// No description provided for @localNetworkPermanentBody.
  ///
  /// In en, this message translates to:
  /// **'Android will not ask again. You can turn local network access back on in Settings.'**
  String get localNetworkPermanentBody;

  /// No description provided for @localNetworkOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get localNetworkOpenSettings;

  /// No description provided for @localNetworkSettingsPath.
  ///
  /// In en, this message translates to:
  /// **'Settings › Apps › SambaGo › Permissions › Nearby devices'**
  String get localNetworkSettingsPath;

  /// No description provided for @backgroundTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'SambaGo'**
  String get backgroundTaskTitle;

  /// No description provided for @backgroundTaskDetail.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Transferring 1 file} other{Transferring {count} files}}'**
  String backgroundTaskDetail(int count);

  /// No description provided for @formShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get formShowPassword;

  /// No description provided for @formHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get formHidePassword;

  /// No description provided for @viewerImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo: {name}'**
  String viewerImageLabel(String name);

  /// No description provided for @viewerToggleChrome.
  ///
  /// In en, this message translates to:
  /// **'Show or hide the toolbar'**
  String get viewerToggleChrome;
}

class _AppL10nDelegate extends LocalizationsDelegate<AppL10n> {
  const _AppL10nDelegate();

  @override
  Future<AppL10n> load(Locale locale) {
    return SynchronousFuture<AppL10n>(lookupAppL10n(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppL10nDelegate old) => false;
}

AppL10n lookupAppL10n(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppL10nEn();
    case 'it':
      return AppL10nIt();
  }

  throw FlutterError(
    'AppL10n.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

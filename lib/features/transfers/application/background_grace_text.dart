/// The words iOS 26+ puts in its own progress UI.
library;

import 'package:meta/meta.dart';

/// Already-translated strings for the system background-task UI.
///
/// Passed down rather than looked up, for the same reason as
/// `TransferNotificationText`: the queue runs where there is no
/// `BuildContext`, and on iOS the strings are rendered by the system rather
/// than by the app, so they cannot be deferred to a widget either.
@immutable
final class BackgroundGraceText {
  /// Creates the text.
  const new({required this.title, required this.detail});

  /// English, for the service isolate and for tests.
  ///
  /// A fallback rather than a default: iOS shows these to the user, so a build
  /// that reached this constant in production would be showing untranslated
  /// text. It exists because the alternative -- a required argument
  /// everywhere -- would make every test that constructs a queue carry two
  /// strings it does not care about.
  const new fallback() : title = 'SambaGo', detail = 'Transferring files';

  /// The task's title.
  final String title;

  /// A line under it.
  final String detail;
}

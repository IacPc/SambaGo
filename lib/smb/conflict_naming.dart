/// The "keep both" naming rule from section 4.3.
///
/// Its own file rather than a corner of `dart_smb2_repository.dart`, because
/// it is pure string arithmetic that both the real repository and the fake
/// need -- and the fake must not import the one file in the project that
/// pulls in `dart_smb2`.
library;

/// The "keep both" naming rule from section 4.3.
abstract final class ConflictNaming {
  /// How many alternatives to try before giving up.
  static const maxAttempts = 1000;

  /// Splits [name] into its stem and its extension, including the dot.
  ///
  /// A leading dot does not start an extension, so `.profile` is all stem.
  /// A double extension keeps only the last part, so `archive.tar.gz`
  /// becomes `archive.tar` + `.gz`, which is what desktop file managers do.
  static (String stem, String extension) split(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return (name, '');
    return (name.substring(0, dot), name.substring(dot));
  }

  /// `name (1).ext`, `name (2).ext`, ... for [name].
  static Iterable<String> candidates(String name) sync* {
    final (stem, extension) = split(name);
    for (var i = 1; i <= maxAttempts; i++) {
      yield '$stem ($i)$extension';
    }
  }

  /// The [n]th alternative name for [name].
  static String nth(String name, int n) {
    final (stem, extension) = split(name);
    return '$stem ($n)$extension';
  }
}

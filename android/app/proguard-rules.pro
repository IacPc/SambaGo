# dart_smb2 binds libsmb2 through @Native FFI from Dart, so no Java/Kotlin
# reflection is involved and nothing needs keeping for it. These rules cover
# the plugins that do use reflection.

# flutter_foreground_task starts its service and task handler by name.
-keep class com.pravera.flutter_foreground_task.** { *; }

# flutter_secure_storage's Keystore interaction.
-keep class androidx.security.crypto.** { *; }

# Flutter's own embedding, which the engine looks up reflectively.
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }

# Keep annotations used by the plugins above.
-keepattributes *Annotation*

# Flutter's embedding references the Play Core split-install API from
# PlayStoreDeferredComponentManager. SambaGo does not use deferred components,
# so Play Core is not a dependency and those classes are genuinely absent.
# R8 treats a missing class as an error, so without this the release build
# fails at minifyReleaseWithR8 on code that can never run.
-dontwarn com.google.android.play.core.**

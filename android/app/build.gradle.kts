plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin
    // Gradle plugins. It applies the Kotlin plugin itself, which is why
    // `kotlin-android` is deliberately absent: declaring it as well pulls in
    // AGP 9's deprecated extension accessor and fails script compilation.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.samba_go"

    // Section 6.1: targetSdk 36 is the current Play requirement for new apps
    // and updates. These are pinned rather than tracking `flutter.*`, so an
    // SDK bump is a deliberate change with its own commit.
    //
    // compileSdk is 37 rather than the 36 the spec names, because
    // permission_handler_android and receive_sharing_intent are themselves
    // compiled against 37 and AGP refuses to build against an older SDK than
    // its dependencies. This is only the API level the code compiles against;
    // targetSdk stays at 36, so no new runtime behaviour is opted into and
    // the Play requirement is still met. Recorded as a deviation in
    // docs/reports/M0.md.
    compileSdk = 37

    // Section 6.1: every native library shipped must be 16 KB aligned. NDK
    // r27 and later align to 16 KB by default; r28 is pinned explicitly so
    // the guarantee does not depend on a tool default.
    // See docs/decisions/0005-16kb-alignment.md.
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.samba_go"
        // Section 1: minSdk 24 is also the floor libsmb2 is built for.
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Only the architectures dart_smb2 ships a libsmb2 for. 32-bit x86 is
        // excluded: there is no binary for it and Play no longer requires it.
        ndk {
            abiFilters.addAll(listOf("arm64-v8a", "armeabi-v7a", "x86_64"))
        }
    }

    packaging {
        jniLibs {
            // Needed for the 16 KB page-size check to mean anything: an
            // uncompressed .so is what `zipalign -P 16` inspects, and it is
            // what lets Android map the library straight out of the APK.
            useLegacyPackaging = false
        }
    }

    buildTypes {
        release {
            // A real upload key is a release-time task, not an M0 one; it is
            // recorded in KNOWN_LIMITATIONS.md. Debug keys keep
            // `flutter build apk --release` working until then.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Pigeon generates `suspend fun` for an @async host method and dispatches
    // it with `CoroutineScope(Dispatchers.Main).launch`, so the coroutines
    // runtime is a requirement of the generated code rather than a choice.
    // The version is the one the Kotlin stdlib the Flutter Gradle plugin
    // selects is built against.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}

flutter {
    source = "../.."
}

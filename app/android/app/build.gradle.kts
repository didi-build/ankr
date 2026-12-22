plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The real app ("Ankr", build.didi.ankr) when ANKR_RELEASE=true or -Pankr.release=true; otherwise the
// test build "Ankr next". `flutter build` can't pass -P, so CI sets the environment variable.
val isRelease = (project.findProperty("ankr.release") as String?) == "true" ||
    System.getenv("ANKR_RELEASE") == "true"

// A build that finds, downloads and installs its own updates from the GitHub releases (ADR 0034).
// Off unless asked for, so a Play Store build never carries the install permission by accident.
val updatesItself = System.getenv("ANKR_SELF_UPDATE") == "true"

android {
    namespace = "build.didi.ankr"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // ADR 0029: test builds are "build.didi.ankr.next" so they install beside the real app;
        // the real build (ANKR_RELEASE=true) is "build.didi.ankr", the same package and signing
        // key as the old Trusted Web Activity, so it installs over it.
        applicationId = if (isRelease) "build.didi.ankr" else "build.didi.ankr.next"
        manifestPlaceholders["appLabel"] = if (isRelease) "Ankr" else "Ankr next"
        // Same floor as the Trusted Web Activity (Android 7).
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // CI passes its run number as the build number (flutter.yml, ADR 0034); a build made by hand
        // uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (updatesItself) {
        sourceSets.getByName("release").manifest.srcFile("src/selfUpdate/AndroidManifest.xml")
    }

    // Release signing reads the key from the environment, never from the repo (ADR 0021): CI sets
    // these from the GitHub Actions secrets. Without them a release build uses the debug key, so
    // `flutter run --release` still works locally.
    val keystorePath = System.getenv("ANKR_KEYSTORE_PATH")
    signingConfigs {
        create("release") {
            if (keystorePath != null) {
                storeFile = file(keystorePath)
                storePassword = System.getenv("ANKR_KEYSTORE_PASSWORD")
                keyAlias = "ankr"
                keyPassword = System.getenv("ANKR_KEYSTORE_PASSWORD")
            }
        }
    }

    // The release build's "vital" lint pass analyses every plugin's own sources too, and AGP's lint
    // crashes inside camera_android_camerax's Java (NoSuchMethodError in its JavaDocParser, a lint
    // bug, not a finding). Plugin code isn't ours to lint; our Kotlin is still compiled, and the
    // CI dex check confirms MainActivity ships. Revisit when AGP or the camera plugin moves on.
    lint {
        checkReleaseBuilds = false
    }

    buildTypes {
        release {
            signingConfig =
                if (keystorePath != null) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // FileProvider, which hands Android's installer a downloaded update (UpdatesChannel.kt).
    implementation("androidx.core:core:1.16.0")
    // Android's account sheet: Google sign-in and passkeys (CredentialsChannel.kt).
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}

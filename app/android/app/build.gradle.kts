plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/** True for the switch-over build that replaces the Trusted Web Activity (ADR 0029). */
val isRelease = (project.findProperty("ankr.release") as String?) == "true"

android {
    namespace = "build.didi.ankr"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // ADR 0029: test builds are "build.didi.ankr.next" so they install beside the current app;
        // the switch-over build passes -Pankr.release=true to become "build.didi.ankr" and install
        // over it (same package and signing key).
        applicationId = if (isRelease) "build.didi.ankr" else "build.didi.ankr.next"
        manifestPlaceholders["appLabel"] = if (isRelease) "Ankr" else "Ankr next"
        // Same floor as the Trusted Web Activity (Android 7).
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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
    // Android's account sheet: Google sign-in and passkeys (CredentialsChannel.kt).
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    implementation("com.google.android.libraries.identity.googleid:googleid:1.2.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
}

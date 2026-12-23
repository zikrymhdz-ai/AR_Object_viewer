plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.arviewer.ar_object_viewer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.arviewer.ar_object_viewer"
        // ARCore requires Android 7.0 (API 24) or newer.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Signed with the debug key so `flutter run --release` works out of
            // the box. Replace with your own signingConfig before publishing.
            signingConfig = signingConfigs.getByName("debug")
            // ar_flutter_plugin_plus needs a non-debuggable release build for
            // reliable ARCore tracking. See its README.
            isDebuggable = false
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Used directly by MainActivity to check ARCore availability and to open
    // the Play Store listing. ar_flutter_plugin_plus exposes ARCore only as an
    // `implementation` dependency, so the app declares it explicitly.
    implementation("com.google.ar:core:1.52.0")
}

flutter {
    source = "../.."
}

import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Upload key for Google Play: android/key.properties (git-ignored).
val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties()
if (keyPropertiesFile.exists()) {
    FileInputStream(keyPropertiesFile).use { keyProperties.load(it) }
}
val releaseStoreFile = (keyProperties["storeFile"] as? String)?.let { file(it) }
val hasReleaseKeystore = releaseStoreFile != null && releaseStoreFile.exists()

// SIDELOAD=1 builds a debug-signed release APK as a separate ".dev" app, so it
// installs next to the Play version. Used by CI; never for Play.
val sideload = System.getenv("SIDELOAD") == "1"

android {
    namespace = "io.github.leondgarse.humanskills"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Permanent once uploaded to Google Play.
        applicationId = "io.github.leondgarse.humanskills"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keyProperties["keyAlias"] as String
                keyPassword = keyProperties["keyPassword"] as String
                storeFile = releaseStoreFile
                storePassword = keyProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".dev"
        }
        release {
            if (sideload) {
                applicationIdSuffix = ".dev"
                signingConfig = signingConfigs.getByName("debug")
            } else if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

// No silent debug-key fallback: Play rejects a debug-signed bundle.
gradle.taskGraph.whenReady {
    val releaseTask = allTasks.any {
        it.project == project && it.name.contains("Release") &&
            (it.name.startsWith("bundle") || it.name.startsWith("assemble"))
    }
    if (releaseTask && !sideload && !hasReleaseKeystore) {
        throw GradleException(
            "Release build needs the upload key: set storeFile in " +
                "android/key.properties, or SIDELOAD=1 for a debug-signed APK"
        )
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

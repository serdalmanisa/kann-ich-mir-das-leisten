import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

// --- Release Signing (key.properties) ---
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")

if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.test_app"   // <- kannst du später ändern (Play Store: unique!)
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "de.serdal.entscheidungsapp"  // <- MUSS später einzigartig sein
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion

        // Flutter setzt die Versionen über pubspec + flutter tools
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            // key.properties MUSS existieren, sonst bleibt es leer
            val storeFileName = keystoreProperties["storeFile"]?.toString()

            if (storeFileName != null) {
                // Wichtig: rootProject.file(...) weil deine upload-keystore.jks in /android liegt
                storeFile = rootProject.file(storeFileName)
                storePassword = keystoreProperties["storePassword"]?.toString()
                keyAlias = keystoreProperties["keyAlias"]?.toString()
                keyPassword = keystoreProperties["keyPassword"]?.toString()
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")

            // Erstmal AUS (weniger Fehler). Später können wir minify anmachen.
            isMinifyEnabled = false
            isShrinkResources = false
        }

        debug {
            // bleibt default
        }
    }
}

flutter {
    source = "../.."
}

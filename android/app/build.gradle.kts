import groovy.json.JsonSlurper
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Name and application id of this installation. The namespace below never changes.
val brandFile = rootProject.file("../config/app.json").takeIf { it.exists() } ?: rootProject.file("../config/app.example.json")
val brand = JsonSlurper().parse(brandFile) as Map<*, *>

val signingFile = rootProject.file("key.properties")
val signing = Properties().apply { if (signingFile.exists()) signingFile.inputStream().use { load(it) } }

android {
    namespace = "app.vartalo.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures { resValues = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = brand["APPLICATION_ID"] as String
        manifestPlaceholders["appName"] = brand["APP_NAME"] as String
        // Firebase starts from these before Flutter does, so that a tap on a notification works when the app is closed.
        if (!(brand["FIREBASE_ANDROID_APP_ID"] as String?).isNullOrEmpty()) {
            resValue("string", "google_app_id", brand["FIREBASE_ANDROID_APP_ID"] as String)
            resValue("string", "google_api_key", brand["FIREBASE_ANDROID_API_KEY"] as String)
            resValue("string", "gcm_defaultSenderId", brand["FIREBASE_SENDER_ID"] as String)
            resValue("string", "project_id", brand["FIREBASE_PROJECT_ID"] as String)
        }
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingFile.exists()) {
            create("release") {
                storeFile = file(signing.getProperty("storeFile"))
                storePassword = signing.getProperty("storePassword")
                keyAlias = signing.getProperty("keyAlias")
                keyPassword = signing.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without key.properties the build is signed with the debug key, which stores refuse.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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

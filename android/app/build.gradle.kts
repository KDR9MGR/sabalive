import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

// All signing secrets live outside the repo in one dedicated folder, never
// inside the project tree. Falls back to the old in-repo location so a
// clone without access to that folder still builds (debug-signed).
val keystoreProperties = Properties()
val externalKeystorePropertiesFile = File("/Users/abdulrazak/sabalive-secrets/android/key.properties")
val keystorePropertiesFile = if (externalKeystorePropertiesFile.exists()) {
    externalKeystorePropertiesFile
} else {
    rootProject.file("key.properties")
}
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.sabalive.in"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications (used for local
        // notifications when a push arrives while the app is foregrounded)
        // even though we don't schedule anything — see its own README.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.sabalive.in"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Optional, for a SMALLER test APK (scripts/staging/build_apk.sh with STAGING_TARGET_PLATFORM): keep the native libraries of ONE phone type only. Flutter's own
            // --target-platform only filters Flutter's libraries, and its Gradle plugin sets its own abiFilters on every build type (so a defaultConfig filter is overridden): this
            // runs after it and replaces them, for ALL libraries (video, games, face). Normal builds (Play, the universal APK) do not set it and are unchanged. The version code is
            // NOT touched (unlike --split-per-abi).
            (project.findProperty("abiOnly") as String?)?.takeIf { it.isNotBlank() }?.let { abi ->
                ndk {
                    abiFilters.clear()
                    abiFilters.add(abi)
                }
            }
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // The Flutter plugin only brings the Java crash reporter; this one adds crashes inside native code (the video / audio
    // engine, the renderer, the animation decoders), which is where a phone that just "closes" usually dies. Same BOM
    // version the FlutterFire plugins use (firebase_core 3.15.2), so every Firebase library stays on one release.
    implementation(platform("com.google.firebase:firebase-bom:33.16.0"))
    implementation("com.google.firebase:firebase-crashlytics-ndk")
    // The beauty filter for lives on MS cloud (android/app/src/main/kotlin/com/sabalive/in/beauty) draws the camera frames itself, so the app compiles against the video
    // library's own classes (org.webrtc.*). flutter_webrtc brings this exact library at run time; keep the version equal to the one in
    // flutter_webrtc/android/build.gradle (1.6.3 uses 150.7871.04), or the filter is compiled against one API and run on another.
    implementation("io.github.webrtc-sdk:android:150.7871.04")
    // Face tracking for the AR face filters (android/app/src/main/kotlin/com/sabalive/in/ar): Google's MediaPipe Face Landmarker (Apache-2.0), the model is
    // assets/ar/face_landmarker.task. Pinned: the docs say "latest.release", which would change the app under our feet. 0.10.35 (from Google's Maven repository)
    // keeps the API the code is written for; the 1.x line pulls in more libraries (about 32 MB of native code instead of 21).
    implementation("com.google.mediapipe:tasks-vision:0.10.35")
    // unit tests of the pure sound maths of the MS cloud music mixer (android/app/src/test), run on the JVM: ./gradlew :app:testDebugUnitTest
    testImplementation("junit:junit:4.13.2")
}

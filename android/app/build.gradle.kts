import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The AdMob app ID (lib/src/core/ads/ad_mob_ids.dart reads the same .env
// key for the ad units). Google's sample one until .env has the real one:
// a release build then shows test ads, and says so here.
val googleSampleAdMobPublisher = "ca-app-pub-3940256099942544"
val sampleAdMobAppId = "$googleSampleAdMobPublisher~3347511713"
val dotEnv = Properties().apply {
    val file = rootProject.file("../.env")
    if (file.isFile) {
        file.inputStream().use { load(it) }
    }
}
val adMobAppId = dotEnv.getProperty("ADMOB_ANDROID_APP_ID")
    ?.trim()
    ?.takeIf {
        Regex("^ca-app-pub-\\d{16}~\\d{10}$").matches(it) &&
            !it.startsWith(googleSampleAdMobPublisher)
    }
if (adMobAppId == null &&
    gradle.startParameter.taskNames.any { it.contains("Release") }
) {
    logger.warn(
        "warning: .env has no real ADMOB_ANDROID_APP_ID, so this release " +
            "build shows Google's test ads.",
    )
}

// App links (Feature.appLinks, AndroidManifest.xml): the host from .env. A
// reserved name that never resolves until it is set, so the link filter
// matches no real link.
val appLinkHost = dotEnv.getProperty("APP_LINK_HOST")
    ?.trim()
    ?.lowercase()
    ?.takeIf { Regex("^[a-z0-9-]+(\\.[a-z0-9-]+)+$").matches(it) }
    ?: "app-links.invalid"

// Firebase reads its config from google-services.json (README). A build
// without it still works, with Firebase off: no crash reports, analytics or
// Remote Config.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

// The upload key, from android/key.properties (git-ignored, README
// Release). Without it a release build is signed with the debug key, so
// `flutter run --release` works, and tool/release.sh refuses to build.
val keyFile = rootProject.file("key.properties")
val keyProperties = Properties().apply {
    if (keyFile.isFile) {
        keyFile.inputStream().use { load(it) }
    }
}

fun signingKey(name: String): String =
    keyProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: error("android/key.properties has no $name (README, Release).")

android {
    namespace = "dev.chungxon.flutter_app_template"
    // flutter_local_notifications 23 needs 37 (Flutter's default is 36).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications schedules with java.time on old Androids.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    androidResources {
        // AGP's default pattern without `.*`, which drops `.env` from the APK.
        // Since Flutter 3.50, AGP merges flutter_assets and applies it.
        ignoreAssetsPattern =
            "!.svn:!.git:!.ds_store:!*.scc:<dir>_*:!CVS:!thumbs.db:!picasa.ini:!*~"
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.chungxon.flutter_app_template"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["adMobAppId"] = adMobAppId ?: sampleAdMobAppId
        manifestPlaceholders["appLinkHost"] = appLinkHost
    }

    signingConfigs {
        if (keyFile.isFile) {
            create("release") {
                keyAlias = signingKey("keyAlias")
                keyPassword = signingKey("keyPassword")
                // Relative to android/app, or absolute (no ~).
                storeFile = file(signingKey("storeFile"))
                storePassword = signingKey("storePassword")
            }
        }
    }

    buildTypes {
        // A developer's phone never shows (or clicks) a real ad.
        debug {
            manifestPlaceholders["adMobAppId"] = sampleAdMobAppId
        }
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // play-services-ads brings WorkManager 2.7 with Room 2.2, whose R8
    // rules keep the generated WorkDatabase_Impl but not its constructor:
    // R8 in full mode (AGP 9) drops it and a release build crashes at
    // launch. A newer WorkManager brings a Room that keeps it. An app
    // without ads removes this line.
    implementation("androidx.work:work-runtime:2.11.2")
}

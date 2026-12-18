import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val flutterTargetPlatforms = (project.findProperty("target-platform") as? String)
    ?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() }.orEmpty()
val lvguoSelectedAbis: List<String> = if (flutterTargetPlatforms.isEmpty()) {
    listOf("arm64-v8a", "armeabi-v7a")
} else {
    buildList {
        if (flutterTargetPlatforms.any { it.contains("arm64", ignoreCase = true) }) add("arm64-v8a")
        if (flutterTargetPlatforms.any { it.equals("android-arm", ignoreCase = true) || it.endsWith("-arm") }) add("armeabi-v7a")
        if (flutterTargetPlatforms.any { it.contains("x64", ignoreCase = true) }) add("x86_64")
    }.ifEmpty { listOf("arm64-v8a", "armeabi-v7a") }
}

android {
    namespace = "com.hongguomi.ajun"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hongguomi.ajun"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = 35
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters.addAll(lvguoSelectedAbis)
        }
    }

    flavorDimensions += "form"
    productFlavors {
        create("mobile") {
            dimension = "form"
        }
        create("car") {
            dimension = "form"
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
            excludes += listOf("arm64-v8a", "armeabi-v7a", "x86_64", "x86")
                .filterNot { it in lvguoSelectedAbis }
                .map { "lib/$it/**" }
        }
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    signingConfigs {
        val keystorePropsFile = rootProject.file("key.properties")
        val keystoreProps = Properties().apply {
            if (keystorePropsFile.isFile) {
                FileInputStream(keystorePropsFile).use { load(it) }
            }
        }
        val storePath = keystoreProps.getProperty("storeFile") ?: System.getenv("LVGUO_KEYSTORE")
        val storePass = keystoreProps.getProperty("storePassword")
            ?: System.getenv("LVGUO_KEYSTORE_PASSWORD")
            ?: System.getenv("LVGUO_STORE_PASSWORD")
        val aliasName = keystoreProps.getProperty("keyAlias") ?: System.getenv("LVGUO_KEY_ALIAS")
        val aliasPass = keystoreProps.getProperty("keyPassword") ?: System.getenv("LVGUO_KEY_PASSWORD")
        if (!storePath.isNullOrBlank() && !storePass.isNullOrBlank() && !aliasName.isNullOrBlank() && !aliasPass.isNullOrBlank()) {
            create("release") {
                storeFile = file(storePath)
                storePassword = storePass
                keyAlias = aliasName
                keyPassword = aliasPass
            }
        }
    }

    buildTypes {
        release {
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

import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "ink.pengfei.lvguo_mobile"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "ink.pengfei.lvguo_mobile"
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
    }

    flavorDimensions += "form"
    productFlavors {
        create("mobile") {
            dimension = "form"
        }
        create("car") {
            dimension = "form"
            applicationId = "ink.pengfei.lvguo_mobile.car"
            versionNameSuffix = "-car"
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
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

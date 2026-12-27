plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.wd_fz.lscards"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.wd_fz.lscards"
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }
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
    }

    // Resolve signing material only on the build machine. Never fall back to
    // the debug certificate for an APK intended for distribution.
    val releaseKey = signingConfigs.create("release") {
        storeFile = System.getenv("ANDROID_KEYSTORE_PATH")?.let { file(it) }
        storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
        keyAlias = System.getenv("ANDROID_KEY_ALIAS")
        keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
    }
    buildTypes {
        release { signingConfig = releaseKey }
    }

    val checkReleaseKey = tasks.register("checkReleaseKey") {
        doLast {
            check(releaseKey.storeFile?.isFile == true &&
                !releaseKey.keyAlias.isNullOrBlank() &&
                !releaseKey.storePassword.isNullOrEmpty() &&
                !releaseKey.keyPassword.isNullOrEmpty()) {
                "Release builds require Android signing credentials. See docs/DEPLOYMENT.md."
            }
        }
    }
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        dependsOn(checkReleaseKey)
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

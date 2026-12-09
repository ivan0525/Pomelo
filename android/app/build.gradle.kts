import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
    val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
    val resolvedStoreFile = if (storeFilePath.isNotEmpty()) {
        val direct = file(storeFilePath)
        if (direct.isAbsolute) direct else rootProject.file(storeFilePath)
    } else {
        null
    }
    resolvedStoreFile != null && resolvedStoreFile.exists()
} else {
    false
}

val requestedTasks = gradle.startParameter.taskNames.map { it.lowercase() }
val isBundleTask = requestedTasks.any { it.contains("bundle") }
val isReleaseApkTask = requestedTasks.any {
    it.contains("assemble") && (it.contains("release") || it.contains("profile"))
}
val compressNativeLibs = when (
    (project.findProperty("pomelo.compressNativeLibs") as? String)?.trim()?.lowercase()
) {
    "true" -> true
    "false" -> false
    else -> !isBundleTask && isReleaseApkTask
}

android {
    namespace = "com.pomelo.pomelo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.pomelo.pomelo"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile").trim()
                val direct = file(storeFilePath)
                storeFile = if (direct.isAbsolute) direct else rootProject.file(storeFilePath)
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                logger.lifecycle(
                    "[Pomelo] android/key.properties 未配置或 keystore 不存在，Release 暂时回退为 debug 签名。"
                )
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    androidResources {
        localeFilters += listOf("zh", "zh-rCN", "en")
    }

    packaging {
        jniLibs {
            // Direct release APKs compress .so files to cut download size by ~60 MB
            // (all .so ELF PT_LOAD segments remain 16 KB aligned for Android 15+).
            // Play Store AAB builds keep uncompressed .so files so Play handles transfer compression
            // while devices can mmap directly from base.apk.
            useLegacyPackaging = compressNativeLibs
            // Keep Play App Bundle cleanly 64-bit (arm64-v8a + x86_64) matching mihomo-core.aar
            excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**")
        }
    }
}

dependencies {
    implementation("com.google.android.play:app-update-ktx:2.1.0")
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.aar", "*.jar"))))
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

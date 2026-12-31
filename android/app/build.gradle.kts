import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.xhcfs.beebetter"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.xhcfs.beebetter"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // the upload key stays outside the repository and android/key.properties points to it
    val keys = Properties().apply {
        rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
    }
    signingConfigs {
        if (!keys.isEmpty) create("upload") {
            storeFile = file(keys.getProperty("storeFile"))
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("keyPassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
            // shrinking strips plugin classes that are only reached through Flutter channels
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // stretching a password is slow on purpose, so the tests that do it run side by side
    testOptions.unitTests.all { it.maxParallelForks = 2 }

    packaging {
        jniLibs {
            // Handle duplicate native libraries (e.g., libonnxruntime.so)
            // Pick the first occurrence when duplicates are found
            pickFirsts += listOf("**/libonnxruntime.so")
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

// Configure Cargokit to only build for Android 64-bit targets
// This prevents the "Unknown darwin target or platform" error
// by filtering out unsupported platforms before Cargokit processes them
afterEvaluate {
    // Configure Cargokit tasks directly - they are Exec tasks
    tasks.withType<org.gradle.api.tasks.Exec>().configureEach {
        if (name.contains("cargokit", ignoreCase = true)) {
            doFirst {
                val currentTargets = System.getenv("CARGOKIT_TARGET_PLATFORMS")
                if (currentTargets != null) {
                    // Filter to only supported Android 64-bit targets
                    val supportedTargets = currentTargets.split(",")
                        .filter { it == "android-arm64" || it == "android-x64" }
                        .joinToString(",")
                    
                    if (supportedTargets.isNotEmpty()) {
                        // Override the environment variable for this Exec task
                        environment("CARGOKIT_TARGET_PLATFORMS", supportedTargets)
                    }
                }
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.13.2")
}

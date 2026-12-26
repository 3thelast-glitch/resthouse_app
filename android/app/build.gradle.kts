import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseProperties = Properties()
val releasePropertiesFile = rootProject.file("key.properties")
val hasReleaseProperties = releasePropertiesFile.exists()
if (hasReleaseProperties) {
    releasePropertiesFile.inputStream().use { releaseProperties.load(it) }
}
val productionApplicationId = "com.aziz.resthouse"
val requestedApplicationId = providers.gradleProperty("resthouseApplicationId").orNull

android {
    namespace = "com.aziz.resthouse"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = if (!requestedApplicationId.isNullOrBlank()) {
            requestedApplicationId
        } else {
            productionApplicationId
        }
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseProperties) {
            create("release") {
                storeFile = rootProject.file(releaseProperties.getProperty("storeFile"))
                storePassword = releaseProperties.getProperty("storePassword")
                keyAlias = releaseProperties.getProperty("keyAlias")
                keyPassword = releaseProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseProperties) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

val validateReleaseConfiguration = tasks.register("validateReleaseConfiguration") {
    doLast {
        if (productionApplicationId != "com.aziz.resthouse") {
            throw GradleException("Release applicationId must be com.aziz.resthouse.")
        }
        if (!requestedApplicationId.isNullOrBlank() &&
            requestedApplicationId != productionApplicationId) {
            throw GradleException("Release applicationId must be com.aziz.resthouse. Legacy or override IDs are rejected for production builds.")
        }
        if (requestedApplicationId?.startsWith("com.example.") == true) {
            throw GradleException("com.example application IDs are rejected for production builds.")
        }
        if (!hasReleaseProperties) {
            throw GradleException(
                "Release builds require android/key.properties with the official signing key. Debug builds are unaffected.",
            )
        }
        val storeFilePath = releaseProperties.getProperty("storeFile")
        val storePassword = releaseProperties.getProperty("storePassword")
        val keyAlias = releaseProperties.getProperty("keyAlias")
        val keyPassword = releaseProperties.getProperty("keyPassword")
        if (storeFilePath.isNullOrBlank() ||
            storePassword.isNullOrBlank() ||
            keyAlias.isNullOrBlank() ||
            keyPassword.isNullOrBlank()) {
            throw GradleException(
                "android/key.properties is missing storeFile, storePassword, keyAlias, or keyPassword.",
            )
        }
        if (!rootProject.file(storeFilePath).exists()) {
            throw GradleException(
                "Release keystore file was not found: $storeFilePath",
            )
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(validateReleaseConfiguration)
}

flutter {
    source = "../.."
}

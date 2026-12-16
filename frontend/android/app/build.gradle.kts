import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = keystorePropertiesFile.isFile
if (hasReleaseSigning) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "in.nyayamitra.app"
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
        applicationId = "in.nyayamitra.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
                val storePasswordVal = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
                val keyAliasVal = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
                val keyPasswordVal = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()
                if (
                    storeFilePath.isEmpty() ||
                    storePasswordVal.isEmpty() ||
                    keyAliasVal.isEmpty() ||
                    keyPasswordVal.isEmpty()
                ) {
                    throw GradleException(
                        "Incomplete android/key.properties. Required keys: storeFile, storePassword, keyAlias, keyPassword."
                    )
                }
                val resolvedStoreFile = rootProject.file(storeFilePath)
                if (!resolvedStoreFile.isFile) {
                    throw GradleException(
                        "Release keystore file does not exist at android/$storeFilePath."
                    )
                }
                storeFile = resolvedStoreFile
                storePassword = storePasswordVal
                keyAlias = keyAliasVal
                keyPassword = keyPasswordVal
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) signingConfigs.getByName("release") else null
        }
    }
}

gradle.taskGraph.whenReady {
    val requiresReleaseSigning = allTasks.any {
        it.project == project &&
            (it.name.contains("Release") &&
                (it.name.startsWith("assemble") ||
                    it.name.startsWith("bundle") ||
                    it.name.startsWith("package") ||
                    it.name.startsWith("sign")))
    }
    if (requiresReleaseSigning && !hasReleaseSigning) {
        throw GradleException(
            "Android release signing is not configured. Create gitignored android/key.properties " +
                "and a dedicated upload/release keystore (see docs/android-release-signing.md) " +
                "before running release builds."
        )
    }
}

flutter {
    source = "../.."
}

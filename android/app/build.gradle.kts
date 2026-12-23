plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keyPath = System.getenv("VAULT_KEYSTORE")

android {
    namespace = "com.musicvault.data"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }

    defaultConfig {
        applicationId = "com.musicvault.data"
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (!keyPath.isNullOrBlank()) {
            create("vaultRelease") {
                storeFile = file(requireNotNull(keyPath))
                storePassword = requireNotNull(System.getenv("STORE_PASSWORD"))
                keyAlias = requireNotNull(System.getenv("KEY_ALIAS"))
                keyPassword = requireNotNull(System.getenv("KEY_PASSWORD"))
            }
        }
    }

    buildTypes {
        release {
            // A temporary key allows portfolio builds without production secrets.
            signingConfig = signingConfigs.getByName(
                if (keyPath.isNullOrBlank()) "debug" else "vaultRelease"
            )
        }
    }
}

flutter {
    source = "../.."
}

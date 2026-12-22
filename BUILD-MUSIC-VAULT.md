# Music Vault 1.0.0 • Android build 3

Use the folder containing pubspec.yaml as the repository root. This package can also build as a standalone Android demo.

## Updating an existing project

1. Keep a backup. Compare android/app/build.gradle.kts before merging. The supplied application ID and namespace are com.musicvault.app. For an existing installation, retain your original applicationId, namespace, and signing settings. The uploaded project did not include this file.
2. Merge lib, android, pubspec.yaml, pubspec.lock and .github/workflows/android-apk.yml. Retain existing launcher images, splash styles, and assets. Skip the included android/app/src/main/res folder if the existing project already has ic_launcher, LaunchTheme and NormalTheme. The standalone project has a fallback vector music icon. The optional launcher icon generator needs your original PNGs.
3. Push to main or master, or run Music Vault APK under GitHub Actions. Ensure the hidden .github folder is tracked. Download Music-Vault-1.0.0 from Artifacts after the job passes. No separate MainActivity source is required because the manifest launches AudioServiceActivity.
4. Test audio permission, background playback with the screen locked, notification buttons, search, sort and saved playlists on Android.

## Signing

Without secrets the release build uses a temporary debug key. Different runs may use different certificates. An APK signed with a different key cannot update an installed copy. Avoid uninstalling an existing copy with valuable local playlists or edits.

For consistent signing, set GitHub Actions repository secrets KEYSTORE_BASE64 (your Base64-encoded keystore), STORE_PASSWORD, KEY_ALIAS, and KEY_PASSWORD. Use the same key that signed your previous installation. Keep keystores and credentials out of the repository.

## Toolchain

Flutter 3.38.9, Java 17, Android SDK 36, Android Gradle Plugin 8.11.1, Kotlin 2.2.20 and Gradle 8.14. The root Gradle script supplies the missing namespace for on_audio_query_android. Android versionName and versionCode come from pubspec.yaml. For future releases also update the About label, workflow version check and artifact name.

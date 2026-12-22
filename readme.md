# Music Vault - setup guide

This folder has the Dart source (`lib/`) and `pubspec.yaml`, built on the same
structure as Notefy. It is **not** a complete Flutter project yet - a few
native (non-Dart) steps are needed before it will run, and I couldn't
generate or compile-check those here since this environment has no Flutter
SDK / no access to pub.dev.

## 1. Turn this into a real Flutter project

```bash
flutter create --org com.musicvault --project-name music_vault .
```

Run this **inside** the `music_vault` folder. Since `pubspec.yaml` and `lib/`
already exist, this just fills in the missing `android/`, `ios/`, etc.
platform folders around them - it will not overwrite your code.

Then:

```bash
flutter pub get
```

## 2. Android permissions (`android/app/src/main/AndroidManifest.xml`)

Add these above `<application ...>`:

```xml
<uses-permission android:name="android.permission.READ_MEDIA_AUDIO"/>
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"
    android:maxSdkVersion="32"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>
<uses-permission android:name="android.permission.WAKE_LOCK"/>
```

`READ_MEDIA_AUDIO` covers Android 13+, `READ_EXTERNAL_STORAGE` (capped at
SDK 32) covers older versions - `on_audio_query`'s permission calls in
`audio_storage.dart` handle asking for whichever one applies.

`just_audio_background` needs its service declared inside `<application>`:

```xml
<service android:name="com.ryanheise.audioservice.AudioService"
    android:foregroundServiceType="mediaPlayback"
    android:exported="true">
  <intent-filter>
    <action android:name="android.media.browse.MediaBrowserService" />
  </intent-filter>
</service>

<receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
    android:exported="true">
  <intent-filter>
    <action android:name="android.intent.action.MEDIA_BUTTON" />
  </intent-filter>
</receiver>
```

Also set, in `android/app/build.gradle`:
- `minSdkVersion 21` or higher
- `compileSdkVersion 34` (or whatever `flutter doctor` recommends)

## 2b. If a *different* plugin throws the same "Namespace not specified" error

This is a known, recurring problem across the Flutter plugin ecosystem for
any plugin whose Android module hasn't been updated for Android Gradle
Plugin 8+ (which requires every module to declare a `namespace`). We already
avoided it for audio scanning by using `on_audio_query_pluse` instead of the
unmaintained `on_audio_query`. If `just_audio_background`, `image_picker`,
or anything else ever throws the same error, add this to the **root**
`android/build.gradle` (not `android/app/build.gradle`) as a safety net -
it reads each plugin's own `AndroidManifest.xml` package name and uses it
as the namespace when the plugin's build file doesn't declare one:

```groovy
subprojects {
    afterEvaluate { project ->
        if (project.plugins.hasPlugin("com.android.library")) {
            def android = project.extensions.findByName("android")
            if (android != null && android.namespace == null) {
                def manifestFile = file("${project.projectDir}/src/main/AndroidManifest.xml")
                if (manifestFile.exists()) {
                    def manifest = new XmlSlurper().parse(manifestFile)
                    android.namespace = manifest.@package.text()
                }
            }
        }
    }
}
```

## 3. iOS

Apple's sandbox doesn't allow scanning arbitrary device audio the way
Android does - `on_audio_query` on iOS only sees what's in the user's Apple
Music library, and needs an `NSAppleMusicUsageDescription` entry in
`Info.plist`. Treat this build as **Android-first**, same as Notefy's own
storage approach; iOS would need its own pass if you want it later.

## 4. Design decisions carried over from our chat

- **Edited Title / Artist / Album are an overlay**, stored in
  `overrides.json` inside the app's own folder - the actual audio file's
  tags on disk are never rewritten. This was flagged and agreed on earlier
  in the conversation, since real ID3 tag-writing is unreliable across
  Android versions/storage scopes.
- **Cover photos** work the same way: a chosen photo is copied into
  `MusicVault/covers/<songId>.<ext>` and referenced from the overlay. No
  cover + no embedded artwork falls back to the disc icon (`Icons.album`
  on a theme-colored tile), matching Notefy's `ImagePlaceholder` pattern.
- **Sort**: Title / Artist / Album / Date added / Duration, each
  ascending or descending, picked from a bottom sheet (`song_list.dart`).
- **Package versions** in `pubspec.yaml` (`on_audio_query`, `just_audio`,
  `just_audio_background`, `audio_service`, `image_picker`) are pinned to
  versions that were current and mutually compatible as of my knowledge -
  since I can't run `pub get` here, run it yourself and let me know if the
  resolver flags a conflict; I can adjust version constraints.

## 5. File map

| File | Purpose |
|---|---|
| `lib/main.dart` | App entry, permission screen, bottom-nav shell, mini player |
| `lib/theme.dart` | Palettes, derived colors, `ThemeData`, dark/light toggle |
| `lib/audio_storage.dart` | Scanning, overrides, favorites, playlists, sort, theme persistence |
| `lib/player_service.dart` | Singleton wrapping `just_audio` (queue, shuffle, loop, position) |
| `lib/widgets.dart` | `CoverArt`/`DiscIcon`, `MiniPlayerBar`, dialogs |
| `lib/song_list.dart` | Reusable song list: search, sort, favorite, menu |
| `lib/playlists.dart` | Playlist list, detail (reorder/play/shuffle), add-to-playlist sheet |
| `lib/now_playing.dart` | Full-screen player: seek bar, transport controls, favorite, edit |
| `lib/edit.dart` | Edit Title/Artist/Album + set or remove custom cover |
| `lib/settings.dart` | Appearance, library stats, rescan, about |

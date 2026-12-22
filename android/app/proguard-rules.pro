# Music Vault - keep the background audio service and plugins from being
# stripped or renamed by R8 in release builds.

# background playback + notification
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.just_audio.** { *; }
-keep class androidx.media.** { *; }
-keep class android.support.v4.media.** { *; }

# audio engine
-keep class androidx.media3.** { *; }
-keep class com.google.android.exoplayer2.** { *; }
-dontwarn androidx.media3.**
-dontwarn com.google.android.exoplayer2.**

# finds the mp3 files on the phone
-keep class com.lucasjosino.on_audio_query.** { *; }

# Flutter plugins
-keep class io.flutter.plugin.** { *; }
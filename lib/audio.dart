import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:music_vault/storage.dart';
import 'package:permission_handler/permission_handler.dart';

// =====================================================================
//  THE PLAYER  (one player for the whole app)
//  Every screen uses [audioPlayer] for play / pause / seek,
//  and listens to [currentSong] to know which song is playing.
// =====================================================================
final AudioPlayer audioPlayer = AudioPlayer();

// the song that is playing now (null = nothing yet)
final ValueNotifier<Map<String, String>?> currentSong = ValueNotifier(null);

// lets this file show a message (snackbar) without a BuildContext
final GlobalKey<ScaffoldMessengerState> messengerKey =
    GlobalKey<ScaffoldMessengerState>();

// filled in for the "Playback diagnostics" screen (Settings)
String? backgroundInitError; // problem while starting the background service
String? lastPlayerError; // last problem reported by the player

List<Map<String, String>> _queue = [];
bool _listening = false;

void _listen() {
  if (_listening) return;
  _listening = true;

  // keeps [currentSong] in step with the player (next / previous / auto-advance)
  audioPlayer.currentIndexStream.listen((index) {
    if (index != null && index >= 0 && index < _queue.length) {
      currentSong.value = _queue[index];
    }
  });

  // remember player errors, so they can be shown in the diagnostics screen
  audioPlayer.playbackEventStream.listen(
    (_) {},
    onError: (Object error, StackTrace stackTrace) {
      lastPlayerError = error.toString();
      debugPrint('Player error: $error');
    },
  );

  // when a song is edited, the queue and the player screens get the new info
  songsNotifier.addListener(_syncQueue);
}

void _syncQueue() {
  if (_queue.isEmpty) return;
  final byPath = {for (final s in songsNotifier.value) s['path']!: s};

  for (var i = 0; i < _queue.length; i++) {
    final fresh = byPath[_queue[i]['path']];
    if (fresh != null) _queue[i] = fresh;
  }

  final current = currentSong.value;
  if (current != null) {
    final fresh = byPath[current['path']];
    if (fresh != null) currentSong.value = fresh;
  }
}

// The picture shown in the notification / lock screen:
// the custom cover photo (a file on the phone), if the song has one.
// (Pictures inside the mp3 are not used here: a wrong kind of address makes
// the notification fail to appear, and the notification matters more.)
Uri? _artUri(Map<String, String> song) {
  final own = song['cover'] ?? '';
  if (own.isNotEmpty) return Uri.file(own);
  final album = song['albumCover'] ?? '';
  if (album.isNotEmpty) return Uri.file(album);
  return null;
}

// Plays [songs] starting from [index].
// Next / previous then move through this same list.
Future<void> playQueue(
  List<Map<String, String>> songs,
  int index, {
  bool shuffle = false,
}) async {
  if (songs.isEmpty) return;
  _listen();
  _queue = List<Map<String, String>>.of(songs);

  final source = ConcatenatingAudioSource(
    children: [
      for (final s in _queue)
        AudioSource.uri(
          Uri.file(s['path']!),
          // shown in the notification and on the lock screen
          tag: MediaItem(
            id: s['id']!,
            title: s['title'] ?? '',
            artist: s['artist'],
            album: s['album'],
            artUri: _artUri(s),
            duration: Duration(
              milliseconds: int.tryParse(s['duration'] ?? '') ?? 0,
            ),
          ),
        ),
    ],
  );

  try {
    await audioPlayer.setShuffleModeEnabled(shuffle);
    await audioPlayer.setAudioSource(
      source,
      initialIndex: index,
      initialPosition: Duration.zero,
    );
    if (shuffle) await audioPlayer.shuffle();
    currentSong.value = _queue[index];
    audioPlayer.play(); // not awaited: it only finishes when the song ends
    _notificationHint();
  } catch (e) {
    lastPlayerError = e.toString();
    debugPrint('Could not play: $e');
  }
}

// If notifications are blocked, Android hides the playing song, so tell the
// user once (with a button) instead of failing silently.
bool _hintShown = false;

Future<void> _notificationHint() async {
  if (_hintShown) return;
  if (await hasNotificationPermission()) return;
  _hintShown = true;

  messengerKey.currentState?.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 8),
      content: const Text(
        'Notifications are off, so the playing song is hidden.',
      ),
      action: SnackBarAction(
        label: 'Allow',
        onPressed: () async {
          final granted = await requestNotificationPermission();
          if (!granted) await openSystemSettings();
        },
      ),
    ),
  );
}

// =====================================================================
//  APP SWIPED AWAY FROM RECENT APPS
//  - music playing  -> keeps playing (like every music app)
//  - music paused   -> stop, so the card leaves the notification panel
//  Android keeps this app's engine alive after the swipe and tells it the
//  app is "detached", which is the moment we use here.
// =====================================================================
class _AppCloseWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached && !audioPlayer.playing) {
      audioPlayer.stop(); // releases the background service and its card
      currentSong.value = null;
    }
  }
}

final _AppCloseWatcher _closeWatcher = _AppCloseWatcher();

// call once at start-up (main.dart)
void watchAppClose() {
  WidgetsBinding.instance.addObserver(_closeWatcher);
}

// Previous button: restart the song if it already played a few seconds
Future<void> playPrevious() async {
  if (audioPlayer.position.inSeconds > 3 || !audioPlayer.hasPrevious) {
    await audioPlayer.seek(Duration.zero);
  } else {
    await audioPlayer.seekToPrevious();
  }
}

Future<void> playNext() async {
  if (audioPlayer.hasNext) {
    await audioPlayer.seekToNext();
  } else {
    // end of the list: go back to the first song and keep playing
    await audioPlayer.seek(Duration.zero, index: 0);
  }
}

Future<void> toggleShuffle() async {
  final enable = !audioPlayer.shuffleModeEnabled;
  if (enable) await audioPlayer.shuffle();
  await audioPlayer.setShuffleModeEnabled(enable);
}

// off -> repeat all -> repeat one -> off
Future<void> cycleRepeat() async {
  switch (audioPlayer.loopMode) {
    case LoopMode.off:
      await audioPlayer.setLoopMode(LoopMode.all);
      break;
    case LoopMode.all:
      await audioPlayer.setLoopMode(LoopMode.one);
      break;
    case LoopMode.one:
      await audioPlayer.setLoopMode(LoopMode.off);
      break;
  }
}

// ===== NOTIFICATION PERMISSION =====
// Android 13+ hides the "now playing" notification until the user allows it.
// (Older Android versions always say "granted".)
Future<bool> hasNotificationPermission() async {
  try {
    return await Permission.notification.isGranted;
  } catch (e) {
    debugPrint('Could not check notification permission: $e');
    return false;
  }
}

Future<bool> requestNotificationPermission() async {
  try {
    if (await Permission.notification.isGranted) return true;
    final status = await Permission.notification.request();
    return status.isGranted;
  } catch (e) {
    debugPrint('Could not ask notification permission: $e');
    return false;
  }
}

// opens this app's page in the phone's system settings
Future<void> openSystemSettings() async {
  await openAppSettings();
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/edit.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';

// =====================================================================
//  NOW PLAYING  (the full player screen)
//  big artwork, title, seek bar, shuffle / previous / play / next / repeat
// =====================================================================
class NowPlaying extends StatefulWidget {
  const NowPlaying({super.key});

  @override
  State<NowPlaying> createState() => _NowPlayingState();
}

class _NowPlayingState extends State<NowPlaying> {
  double? _dragMs; // while the user drags the seek bar

  // ===== SEEK BAR =====
  Widget _seekBar(BuildContext context, Map<String, String> song) {
    final muted = mutedColorOf(context);
    final songMs = int.tryParse(song['duration'] ?? '') ?? 0;

    return StreamBuilder<Duration>(
      stream: audioPlayer.positionStream,
      builder: (context, snapshot) {
        final totalMs = math.max(
          1,
          audioPlayer.duration?.inMilliseconds ?? songMs,
        );
        final posMs = (snapshot.data ?? Duration.zero).inMilliseconds;
        final shown = (_dragMs ?? posMs.toDouble())
            .clamp(0.0, totalMs.toDouble())
            .toDouble();

        return Column(
          children: [
            Slider(
              value: shown,
              max: totalMs.toDouble(),
              onChanged: (v) => setState(() => _dragMs = v),
              onChangeEnd: (v) async {
                await audioPlayer.seek(Duration(milliseconds: v.round()));
                if (mounted) setState(() => _dragMs = null);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatDuration(shown.round()),
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  Text(
                    formatDuration(totalMs),
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ===== SHUFFLE / PREVIOUS / PLAY / NEXT / REPEAT =====
  Widget _controls(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        StreamBuilder<bool>(
          stream: audioPlayer.shuffleModeEnabledStream,
          builder: (context, snapshot) {
            final on = snapshot.data ?? false;
            return IconButton(
              tooltip: on ? 'Shuffle on' : 'Shuffle off',
              iconSize: 26,
              icon: Icon(Icons.shuffle, color: on ? scheme.secondary : muted),
              onPressed: toggleShuffle,
            );
          },
        ),
        IconButton(
          tooltip: 'Previous',
          iconSize: 40,
          icon: const Icon(Icons.skip_previous),
          onPressed: playPrevious,
        ),
        const PlayPauseButton(size: 72, filled: true),
        IconButton(
          tooltip: 'Next',
          iconSize: 40,
          icon: const Icon(Icons.skip_next),
          onPressed: playNext,
        ),
        StreamBuilder<LoopMode>(
          stream: audioPlayer.loopModeStream,
          builder: (context, snapshot) {
            final mode = snapshot.data ?? LoopMode.off;
            return IconButton(
              tooltip: mode == LoopMode.off
                  ? 'Repeat off'
                  : mode == LoopMode.all
                  ? 'Repeat all'
                  : 'Repeat one',
              iconSize: 26,
              icon: Icon(
                mode == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                color: mode == LoopMode.off ? muted : scheme.secondary,
              ),
              onPressed: cycleRepeat,
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    return ValueListenableBuilder<Map<String, String>?>(
      valueListenable: currentSong,
      builder: (context, song, _) {
        if (song == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Text('Nothing is playing', style: TextStyle(color: muted)),
            ),
          );
        }

        final path = song['path'] ?? '';

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.keyboard_arrow_down, size: 32),
              onPressed: () => Navigator.pop(context),
            ),
            title: const Text('Now playing'),
            actions: [
              // ===== FAVORITE =====
              ValueListenableBuilder<Set<String>>(
                valueListenable: favoritesNotifier,
                builder: (context, favorites, _) {
                  final isFavorite = favorites.contains(path);
                  return IconButton(
                    tooltip: isFavorite ? 'Remove from favorites' : 'Favorite',
                    icon: Icon(
                      isFavorite ? Icons.star : Icons.star_border,
                      color: isFavorite ? scheme.secondary : null,
                    ),
                    onPressed: () => toggleFavorite(path),
                  );
                },
              ),
              // ===== EDIT / ADD TO PLAYLIST =====
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (value) {
                  if (value == 'edit') {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditSong(song: song),
                      ),
                    );
                  } else if (value == 'playlist') {
                    showAddToPlaylistSheet(context, [path]);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_outlined, size: 20),
                        SizedBox(width: 12),
                        Text('Edit info'),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'playlist',
                    child: Row(
                      children: [
                        Icon(Icons.playlist_add, size: 20),
                        SizedBox(width: 12),
                        Text('Add to playlist'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // the artwork shrinks on small screens so nothing overflows
                final art = math.min(
                  constraints.maxWidth - 56,
                  constraints.maxHeight * 0.42,
                );

                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // artwork
                          SongArtwork(
                            song: song,
                            size: math.max(120, art),
                            radius: 28,
                          ),
                          const SizedBox(height: 24),

                          // title + artist + album
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              children: [
                                Text(
                                  song['title'] ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  song['artist'] ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.secondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  song['album'] ?? '',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, color: muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // seek bar + buttons
                          _seekBar(context, song),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: _controls(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/detail.dart';
import 'package:music_vault/edit.dart';
import 'package:music_vault/messages.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:on_audio_query/on_audio_query.dart';

// =====================================================================
//  MUSIC ICON  (used everywhere in the app)
// =====================================================================
class MusicIcon extends StatelessWidget {
  final double? size;
  final Color? color;

  const MusicIcon({super.key, this.size, this.color});

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.library_music_outlined, size: size, color: color);
  }
}

// A rounded tile with an icon inside.
// Colors default to the current theme color.
class ImagePlaceholder extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  final bool circle;
  final IconData? icon; // null = the Music Vault icon
  final double iconSize;
  final Color? background;
  final Color? iconColor;

  const ImagePlaceholder({
    super.key,
    required this.width,
    required this.height,
    this.radius = 12,
    this.circle = false,
    this.icon,
    this.iconSize = 28,
    this.background,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = iconColor ?? scheme.onPrimary;

    return ClipRRect(
      borderRadius: BorderRadius.circular(circle ? 999 : radius),
      child: Container(
        width: width,
        height: height,
        color: background ?? scheme.primary,
        alignment: Alignment.center,
        child: icon == null
            ? MusicIcon(size: iconSize, color: color)
            : Icon(icon, size: iconSize, color: color),
      ),
    );
  }
}

// A picture file from the app folder, with a fallback if it is missing
Widget _fileImage(String path, double size, double radius, Widget fallback) {
  return SizedBox(
    width: size,
    height: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.file(
        File(path),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (context, error, stackTrace) => fallback,
      ),
    ),
  );
}

// =====================================================================
//  SONG ARTWORK
//  1) the custom cover photo the user chose,
//  2) the picture inside the mp3 file,
//  3) a colored tile with a music note.
// =====================================================================
class SongArtwork extends StatelessWidget {
  final Map<String, String> song;
  final double size;
  final double radius;
  final double? placeholderIconSize;

  const SongArtwork({
    super.key,
    required this.song,
    required this.size,
    this.radius = 14,
    this.placeholderIconSize,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final id = int.tryParse(song['id'] ?? '') ?? 0;
    // the song's own picture first, then its album's picture
    final ownCover = song['cover'] ?? '';
    final albumCover = song['albumCover'] ?? '';
    final cover = ownCover.isNotEmpty ? ownCover : albumCover;

    final placeholder = ImagePlaceholder(
      width: size,
      height: size,
      radius: radius,
      icon: Icons.music_note,
      iconSize: placeholderIconSize ?? size * 0.5,
      background: scheme.primary,
      iconColor: scheme.onPrimary,
    );

    final embedded = SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: QueryArtworkWidget(
          id: id,
          type: ArtworkType.AUDIO,
          size: size > 120 ? 800 : 200,
          artworkWidth: size,
          artworkHeight: size,
          artworkFit: BoxFit.cover,
          artworkBorder: BorderRadius.zero,
          artworkQuality: FilterQuality.medium,
          keepOldArtwork: true,
          nullArtworkWidget: placeholder,
        ),
      ),
    );

    if (cover.isEmpty) return embedded;
    return _fileImage(cover, size, radius, embedded);
  }
}

// =====================================================================
//  COLLECTION ARTWORK  (albums, artists, playlists, favorites)
//  Uses the collection's own cover photo if it has one, otherwise the
//  picture of its first song, otherwise a colored tile with an icon.
// =====================================================================
class CollectionArtwork extends StatelessWidget {
  final String cover;
  final List<Map<String, String>> songs;
  final double size;
  final double radius;
  final IconData icon;
  // true (albums, artists): without its own picture, show only the picture
  // inside the mp3, not the pictures chosen for single songs
  final bool embeddedOnly;

  const CollectionArtwork({
    super.key,
    this.cover = '',
    this.songs = const [],
    this.embeddedOnly = false,
    required this.size,
    this.radius = 14,
    this.icon = Icons.library_music,
  });

  @override
  Widget build(BuildContext context) {
    final placeholder = ImagePlaceholder(
      width: size,
      height: size,
      radius: radius,
      icon: icon,
      iconSize: size * 0.45,
    );

    if (cover.isNotEmpty) {
      return _fileImage(cover, size, radius, placeholder);
    }

    if (songs.isNotEmpty) {
      final first = embeddedOnly
          ? {...songs.first, 'cover': '', 'albumCover': ''}
          : songs.first;
      return SongArtwork(song: first, size: size, radius: radius);
    }

    return placeholder;
  }
}

// =====================================================================
//  EMPTY STATE  (big icon + message, used when a list has nothing to show)
// =====================================================================
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool scrollable; // true = pull-to-refresh also works on this screen

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.scrollable = true,
  });

  @override
  Widget build(BuildContext context) {
    final muted = mutedColorOf(context);

    final body = Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ImagePlaceholder(
            width: 84,
            height: 84,
            radius: 24,
            icon: icon,
            iconSize: 42,
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    );

    if (!scrollable) return Center(child: body);

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: body),
          ),
        );
      },
    );
  }
}

// =====================================================================
//  SONG CARD  (one song in a list: artwork + title + artist + star + menu)
//  The menu has: Edit info, Add to playlist, (Remove from playlist)
// =====================================================================
class SongCard extends StatelessWidget {
  final Map<String, String> song;
  final VoidCallback onTap;
  final VoidCallback? onRemove; // only set inside a playlist

  const SongCard({
    super.key,
    required this.song,
    required this.onTap,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);
    final path = song['path'] ?? '';
    final length = formatDuration(int.tryParse(song['duration'] ?? '') ?? 0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ListenableBuilder(
        listenable: Listenable.merge([currentSong, favoritesNotifier]),
        builder: (context, _) {
          final playing = currentSong.value;
          final isCurrent = playing != null && playing['path'] == path;
          final isFavorite = favoritesNotifier.value.contains(path);

          return Material(
            color: scheme.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                // the song that is playing right now gets a colored border
                color: isCurrent ? scheme.primary : borderColorOf(context),
                width: isCurrent ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SongArtwork(
                      song: song,
                      size: 48,
                      radius: 12,
                      placeholderIconSize: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song['title'] ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: isCurrent ? scheme.secondary : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${song['artist'] ?? ''}  ·  $length',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 40,
                          ),
                          padding: EdgeInsets.zero,
                          tooltip: isFavorite
                              ? 'Remove from Favorites'
                              : 'Favorite',
                          icon: Icon(
                            isFavorite ? Icons.star : Icons.star_border,
                            size: 20,
                            color: isFavorite ? scheme.secondary : muted,
                          ),
                          onPressed: () => toggleFavorite(path),
                        ),
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          tooltip: 'More',
                          icon: const Icon(Icons.more_vert, size: 20),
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
                            } else if (value == 'remove') {
                              onRemove?.call();
                            }
                          },
                          itemBuilder: (context) => [
                            _menuItem('edit', Icons.edit_outlined, 'Edit Info'),
                            _menuItem(
                              'playlist',
                              Icons.playlist_add,
                              'Add to Playlist',
                            ),
                            if (onRemove != null)
                              _menuItem(
                                'remove',
                                Icons.remove_circle_outline,
                                'Remove from Playlist',
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

PopupMenuItem<String> _menuItem(String value, IconData icon, String label) {
  return PopupMenuItem<String>(
    value: value,
    child: Row(
      children: [Icon(icon, size: 20), const SizedBox(width: 12), Text(label)],
    ),
  );
}

// =====================================================================
//  PLAY / PAUSE BUTTON  (shared by the mini player and the player screen)
// =====================================================================
class PlayPauseButton extends StatelessWidget {
  final double size;
  final bool filled; // true = round colored button

  const PlayPauseButton({super.key, this.size = 48, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return StreamBuilder<PlayerState>(
      stream: audioPlayer.playerStateStream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final playing = state?.playing ?? false;
        final processing = state?.processingState;
        final loading =
            processing == ProcessingState.loading ||
            processing == ProcessingState.buffering;
        final completed = processing == ProcessingState.completed;
        final iconColor = filled ? scheme.onPrimary : null;

        final Widget icon = loading
            ? SizedBox(
                width: size * 0.45,
                height: size * 0.45,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: iconColor,
                ),
              )
            : Icon(
                (playing && !completed) ? Icons.pause : Icons.play_arrow,
                size: size * 0.62,
                color: iconColor,
              );

        return Material(
          color: filled ? scheme.primary : Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (completed) {
                audioPlayer.seek(Duration.zero, index: 0);
                audioPlayer.play();
              } else if (playing) {
                audioPlayer.pause();
              } else {
                audioPlayer.play();
              }
            },
            child: SizedBox(
              width: size,
              height: size,
              child: Center(child: icon),
            ),
          ),
        );
      },
    );
  }
}

// =====================================================================
//  MINI PLAYER  (the small bar above the bottom navigation)
//  Tap it to open the full player. Hidden until a song is played.
// =====================================================================
class MiniPlayer extends StatelessWidget {
  final VoidCallback onTap;

  const MiniPlayer({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    return ValueListenableBuilder<Map<String, String>?>(
      valueListenable: currentSong,
      builder: (context, song, _) {
        if (song == null) return const SizedBox.shrink();
        final songMs = int.tryParse(song['duration'] ?? '') ?? 0;

        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: borderColorOf(context))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // thin progress line
              StreamBuilder<Duration>(
                stream: audioPlayer.positionStream,
                builder: (context, snapshot) {
                  final total = audioPlayer.duration?.inMilliseconds ?? songMs;
                  final pos = snapshot.data?.inMilliseconds ?? 0;
                  final value = total <= 0
                      ? 0.0
                      : (pos / total).clamp(0.0, 1.0).toDouble();
                  return LinearProgressIndicator(
                    value: value,
                    minHeight: 2,
                    backgroundColor: borderColorOf(context),
                    color: scheme.primary,
                  );
                },
              ),
              InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      SongArtwork(song: song, size: 44, radius: 10),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              song['title'] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              song['artist'] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: muted),
                            ),
                          ],
                        ),
                      ),
                      const PlayPauseButton(size: 44),
                      IconButton(
                        tooltip: 'Next',
                        icon: const Icon(Icons.skip_next),
                        onPressed: playNext,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// =====================================================================
//  DIALOGS AND SHEETS
// =====================================================================

// One nice-looking confirm dialog (delete, discard...)
// Returns true if the user pressed the confirm button.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmText,
  String cancelText = 'Cancel',
  IconData icon = Icons.help_outline,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Center(
          child: ImagePlaceholder(
            width: 64,
            height: 64,
            radius: 18,
            icon: icon,
            iconSize: 32,
          ),
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(message, textAlign: TextAlign.center),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(cancelText),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmText),
          ),
        ],
      );
    },
  );
  return result == true;
}

// Asks for one line of text (playlist name). Returns null if cancelled.
Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
  required String confirmText,
}) async {
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _TextInputDialog(
      title: title,
      hint: hint,
      initial: initial,
      confirmText: confirmText,
    ),
  );
  if (result == null || result.trim().isEmpty) return null;
  return result.trim();
}

class _TextInputDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String initial;
  final String confirmText;

  const _TextInputDialog({
    required this.title,
    required this.hint,
    required this.initial,
    required this.confirmText,
  });

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AlertDialog(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        widget.title,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(100, 44)),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.confirmText),
        ),
      ],
    );
  }
}

// What the user picked in the cover photo sheet
enum CoverAction { choose, remove }

Future<CoverAction?> showCoverSheet(
  BuildContext context, {
  required bool hasCover,
}) {
  return showModalBottomSheet<CoverAction>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) {
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text(
                'Choose from Gallery',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () => Navigator.pop(sheetContext, CoverAction.choose),
            ),
            if (hasCover)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text(
                  'Remove Cover Photo',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () => Navigator.pop(sheetContext, CoverAction.remove),
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

// Bottom sheet: pick a playlist (or make a new one) for the given songs
Future<void> showAddToPlaylistSheet(
  BuildContext context,
  List<String> paths,
) async {
  final page = pageMessages.page;

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) {
      return SafeArea(
        child: ValueListenableBuilder<List<Playlist>>(
          valueListenable: playlistsNotifier,
          builder: (context, playlists, _) {
            return ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Add to Playlist',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                ListTile(
                  leading: const ImagePlaceholder(
                    width: 44,
                    height: 44,
                    radius: 10,
                    icon: Icons.add,
                    iconSize: 24,
                  ),
                  title: const Text(
                    'New Playlist',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () async {
                    final name = await showTextInputDialog(
                      sheetContext,
                      title: 'New Playlist',
                      hint: 'Playlist Name',
                      confirmText: 'Create',
                    );
                    if (name == null) return;
                    final created = await createPlaylist(name, songs: paths);
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                    pageMessages.show(
                      'Added to "${created.name}"',
                      fromPage: page,
                    );
                  },
                ),
                for (final p in playlists)
                  ListTile(
                    leading: CollectionArtwork(
                      cover: p.cover,
                      songs: songsOfPaths(p.songs),
                      size: 44,
                      radius: 10,
                      icon: Icons.queue_music,
                    ),
                    title: Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${songsOfPaths(p.songs).length} songs',
                      style: TextStyle(color: mutedColorOf(context)),
                    ),
                    onTap: () async {
                      await addToPlaylist(p.id, paths);
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      pageMessages.show('Added to "${p.name}"', fromPage: page);
                    },
                  ),
              ],
            );
          },
        ),
      );
    },
  );
}

// Dialog that tells the user what Music Vault is
Future<void> showInfoDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      final muted = mutedColorOf(dialogContext);

      Widget infoRow(IconData icon, String text) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: scheme.secondary),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
            ],
          ),
        );
      }

      return AlertDialog(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const Center(
          child: ImagePlaceholder(
            width: 64,
            height: 64,
            radius: 18,
            iconSize: 36,
          ),
        ),
        title: const Text(
          'Music Vault',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'Version 1.0.0 · Portfolio Demo',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Play MP3 files stored on your phone, even with the screen off.',
                style: TextStyle(height: 1.4),
              ),
              const SizedBox(height: 16),
              infoRow(Icons.album_outlined, 'Browse albums and artists'),
              infoRow(Icons.queue_music, 'Create playlists and save favorites'),
              infoRow(Icons.edit_outlined, 'Edit song details and cover art'),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Got It'),
          ),
        ],
      );
    },
  );
}

// =====================================================================
//  BOTTOM BAR  (mini player + navigation bar, always together)
//  Used by the home screen AND by the album / artist / playlist pages,
//  so the playing song stays right above the navigation bar everywhere.
//  Tapping a tab on another page goes back home and opens that tab.
// =====================================================================

// which tab of the home screen is open
// (0 Songs, 1 Albums, 2 Artists, 3 Playlists, 4 Settings)
final ValueNotifier<int> tabNotifier = ValueNotifier<int>(0);

class VaultBottomBar extends StatelessWidget {
  final int? selected; // tab to highlight (null = the open tab)
  final bool isHome; // false = this bar is on a page above the home screen

  const VaultBottomBar({super.key, this.selected, this.isHome = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MiniPlayer(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const NowPlaying()),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: borderColorOf(context))),
          ),
          child: ValueListenableBuilder<int>(
            valueListenable: tabNotifier,
            builder: (context, tab, _) {
              return NavigationBar(
                selectedIndex: selected ?? tab,
                onDestinationSelected: (index) {
                  tabNotifier.value = index;
                  if (!isHome) {
                    // go back to the home screen, which shows that tab
                    Navigator.popUntil(context, (route) => route.isFirst);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.music_note_outlined),
                    selectedIcon: Icon(Icons.music_note),
                    label: 'Songs',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.album_outlined),
                    selectedIcon: Icon(Icons.album),
                    label: 'Albums',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline),
                    selectedIcon: Icon(Icons.person),
                    label: 'Artists',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.queue_music_outlined),
                    selectedIcon: Icon(Icons.queue_music),
                    label: 'Playlists',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings),
                    label: 'Settings',
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

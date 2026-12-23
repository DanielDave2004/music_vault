import 'dart:math';
import 'package:music_vault/groups.dart';
import 'package:flutter/material.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/messages.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';

// =====================================================================
//  GROUPS  (songs compiled by album name or by artist name)
// =====================================================================
class SongGroup {
  final String name;
  final List<Map<String, String>> songs = [];

  SongGroup(this.name);
}

// Songs with the same [field] ('album' or 'artist') end up in one group.
// Upper / lower case does not matter. Because the edited names are used,
// renaming a song's album moves it to another group.
List<SongGroup> groupSongs(List<Map<String, String>> songs, String field) {
  final groups = <String, SongGroup>{
    for (final name in savedGroupNames(field)) groupKey(name): SongGroup(name),
  };
  for (final s in songs) {
    final name = (s[field] ?? '').trim();
    final key = name.toLowerCase();
    groups.putIfAbsent(key, () => SongGroup(name.isEmpty ? 'Unknown' : name));
    groups[key]!.songs.add(s);
  }
  final list = groups.values.toList();
  list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

String _songsText(int count) => count == 1 ? '1 song' : '$count songs';

// one row used by artists, playlists and favorites
class _Row extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _Row({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColorOf(context)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================================================================
//  ALBUMS / ARTISTS TAB
// =====================================================================
Future<bool> _editGroup(
  BuildContext context,
  String field, {
  String? previous,
  bool delete = false,
}) async {
  final label = field == 'album' ? 'Album' : 'Artist';
  final creating = previous == null;
  String? name;
  if (delete) {
    final ok = await showConfirmDialog(
      context,
      title: 'Delete $label?',
      message:
          'Remove “$previous” and its custom photo? Songs stay on your phone and move to ${unknownGroup(field)} in Music Vault.',
      confirmText: 'Delete',
      icon: Icons.delete_outline,
    );
    if (!ok) return false;
    name = previous;
  } else {
    name = await showTextInputDialog(
      context,
      title: creating ? 'New $label' : 'Rename $label',
      hint: '$label Name',
      initial: previous ?? '',
      confirmText: creating ? 'Create' : 'Rename',
    );
  }
  if (name == null || !context.mounted) return false;
  try {
    await saveLibraryGroup(field, name, previous: previous, delete: delete);
  } on FormatException catch (e) {
    pageMessages.show(e.message);
    return false;
  } catch (_) {
    pageMessages.show('Could not save the $field.');
    return false;
  }
  return true;
}

class _LibraryHeader extends StatelessWidget {
  final String label;
  final VoidCallback onCreate;

  const _LibraryHeader(this.label, this.onCreate);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 0, 12, 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'All ${label}s',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        TextButton.icon(
          onPressed: onCreate,
          style: TextButton.styleFrom(
            foregroundColor: selectedColorOf(context),
          ),
          icon: const Icon(Icons.add, size: 20),
          label: Text(label),
        ),
      ],
    ),
  );
}

class GroupsTab extends StatelessWidget {
  final VoidCallback onChanged;
  final bool albums; // true = albums, false = artists
  final String query;
  final Future<void> Function() onRefresh;

  const GroupsTab({
    super.key,
    required this.albums,
    required this.onChanged,
    required this.query,
    required this.onRefresh,
  });

  String get field => albums ? 'album' : 'artist';
  String get label => albums ? 'Album' : 'Artist';

  void _open(BuildContext context, SongGroup group) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SongListPage(
          kind: albums ? ListKind.album : ListKind.artist,
          name: group.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([songsNotifier, groupCoversNotifier]),
      builder: (context, _) {
        final songs = songsNotifier.value;
        var groups = groupSongs(songs, albums ? 'album' : 'artist');

        if (query.isNotEmpty) {
          final q = query.toLowerCase();
          groups = groups.where((g) {
            return g.name.toLowerCase().contains(q) ||
                g.songs.any(
                  (s) => (s['title'] ?? '').toLowerCase().contains(q),
                );
          }).toList();
        }

        Widget content;
        if (groups.isEmpty) {
          content = EmptyState(
            icon: albums ? Icons.album_outlined : Icons.person_outline,
            title: query.isEmpty ? 'No ${label}s Yet' : 'No Results',
            message: query.isEmpty
                ? 'Tap + $label to create one.'
                : 'Try a different word.',
          );
        } else if (albums) {
          content = LayoutBuilder(
            builder: (context, constraints) {
              final scaler = MediaQuery.textScalerOf(context);
              final width = (constraints.maxWidth - 42) / 2;
              return GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent:
                      width +
                      max(48.0, scaler.scale(16) * 1.4) +
                      scaler.scale(12) * 2.8 +
                      12,
                ),
                itemCount: groups.length,
                itemBuilder: (context, index) {
                  final group = groups[index];
                  return _AlbumTile(
                    group: group,
                    onTap: () => _open(context, group),
                  );
                },
              );
            },
          );
        } else {
          content = ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final group = groups[index];
              final albumCount = group.songs
                  .map((s) => (s['album'] ?? '').toLowerCase())
                  .toSet()
                  .length;
              return _Row(
                leading: CollectionArtwork(
                  cover: groupCoverOf('artist', group.name),
                  size: 48,
                  radius: 24, // round, like a profile picture
                  icon: Icons.person,
                ),
                title: group.name,
                subtitle:
                    '${_songsText(group.songs.length)}  ·  ${albumCount == 1 ? '1 album' : '$albumCount albums'}',
                trailing: _CollectionMenu(ListKind.artist, group.name),
                onTap: () => _open(context, group),
              );
            },
          );
        }

        // pull down = scan the phone again
        return Column(
          children: [
            _LibraryHeader(label, () async {
              if (await _editGroup(context, field) && context.mounted) {
                onChanged();
                pageMessages.show('$label Created');
              }
            }),
            Expanded(
              child: RefreshIndicator(onRefresh: onRefresh, child: content),
            ),
          ],
        );
      },
    );
  }
}

class _AlbumTile extends StatelessWidget {
  final SongGroup group;
  final VoidCallback onTap;

  const _AlbumTile({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    final artists = group.songs
        .map((s) => (s['artist'] ?? '').toLowerCase())
        .toSet();
    final artist = artists.length == 1
        ? (group.songs.first['artist'] ?? '')
        : 'Various Artists';

    return Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColorOf(context)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, box) => CollectionArtwork(
                  cover: groupCoverOf('album', group.name),
                  embeddedOnly: true,
                  songs: group.songs,
                  size: box.maxWidth,
                  radius: 0,
                  icon: Icons.album,
                ),
              ),
            ),
            Row(
              children: [
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _CollectionMenu(ListKind.album, group.name),
              ],
            ),
            for (final line in [
              group.songs.isEmpty ? 'No artist' : artist,
              _songsText(group.songs.length),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, height: 1.3, color: muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
//  PLAYLISTS TAB
// =====================================================================
Future<void> renamePlaylistDialog(
  BuildContext context,
  Playlist playlist,
) async {
  final name = await showTextInputDialog(
    context,
    title: 'Rename Playlist',
    hint: 'Playlist Name',
    initial: playlist.name,
    confirmText: 'Rename',
  );
  if (name != null) await renamePlaylist(playlist.id, name);
}

// returns true if the playlist was deleted
Future<bool> deletePlaylistDialog(
  BuildContext context,
  Playlist playlist,
) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Delete Playlist?',
    message:
        '"${playlist.name}" will be deleted. Your songs stay on the phone.',
    confirmText: 'Delete',
    icon: Icons.delete_outline,
  );
  if (ok) await deletePlaylist(playlist.id);
  return ok;
}

class PlaylistsTab extends StatelessWidget {
  final String query;

  final VoidCallback onChanged;

  const PlaylistsTab({super.key, required this.query, required this.onChanged});

  void _openPlaylist(BuildContext context, String id) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SongListPage(kind: ListKind.playlist, name: id),
      ),
    );
  }

  Future<void> _newPlaylist(BuildContext context) async {
    final name = await showTextInputDialog(
      context,
      title: 'New Playlist',
      hint: 'Playlist Name',
      confirmText: 'Create',
    );
    if (name == null || !context.mounted) return;
    final created = await createPlaylist(name);
    if (!context.mounted) return;
    onChanged();
    _openPlaylist(context, created.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([playlistsNotifier, songsNotifier]),
      builder: (context, _) {
        final q = query.toLowerCase();
        final playlists = playlistsNotifier.value
            .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
            .toList();
        return Column(
          children: [
            _LibraryHeader('Playlist', () => _newPlaylist(context)),
            Expanded(
              child: playlists.isEmpty
                  ? EmptyState(
                      icon: q.isEmpty ? Icons.queue_music : Icons.search_off,
                      title: q.isEmpty ? 'No Playlists Yet' : 'No Results',
                      message: q.isEmpty
                          ? 'Tap + Playlist to create one.'
                          : 'Try a different word.',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: playlists.length,
                      itemBuilder: (context, index) {
                        final playlist = playlists[index];
                        final songs = songsOfPaths(playlist.songs);
                        return _Row(
                          leading: CollectionArtwork(
                            cover: playlist.cover,
                            songs: songs,
                            size: 48,
                            radius: 12,
                            icon: Icons.queue_music,
                          ),
                          title: playlist.name,
                          subtitle: _songsText(songs.length),
                          trailing: _CollectionMenu(
                            ListKind.playlist,
                            playlist.id,
                          ),
                          onTap: () => _openPlaylist(context, playlist.id),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// =====================================================================
//  SONG LIST PAGE  (one album, one artist, one playlist, or Favorites)
//  Big cover + Play / Shuffle + the songs
// =====================================================================
enum ListKind { album, artist, playlist, favorites }

mixin _CollectionActions {
  ListKind get kind;
  String get name;

  Playlist? _playlist() {
    final found = playlistsNotifier.value.where((p) => p.id == name);
    return found.isEmpty ? null : found.first;
  }

  List<Map<String, String>> _songs() {
    final all = songsNotifier.value;
    final key = name.trim().toLowerCase();

    switch (kind) {
      case ListKind.album:
        return all
            .where((s) => (s['album'] ?? '').trim().toLowerCase() == key)
            .toList();
      case ListKind.artist:
        return all
            .where((s) => (s['artist'] ?? '').trim().toLowerCase() == key)
            .toList();
      case ListKind.favorites:
        final favorites = favoritesNotifier.value;
        return all.where((s) => favorites.contains(s['path'])).toList();
      case ListKind.playlist:
        final playlist = _playlist();
        return playlist == null ? [] : songsOfPaths(playlist.songs);
    }
  }

  // which tab of the bottom bar belongs to this page
  int get _tabIndex {
    switch (kind) {
      case ListKind.album:
        return 1;
      case ListKind.artist:
        return 2;
      case ListKind.playlist:
      case ListKind.favorites:
        return 3;
    }
  }

  // ===== COVER PHOTO =====
  // Each one has its OWN picture:
  //   playlist -> the playlist's picture
  //   album    -> the album's picture
  //   artist   -> the artist's picture
  // (the picture of a single song is changed on that song: Edit info)
  String get _coverType => kind == ListKind.album ? 'album' : 'artist';

  // the album / artist picture ('' for playlists and favorites)
  String get _groupCover => (kind == ListKind.album || kind == ListKind.artist)
      ? groupCoverOf(_coverType, name)
      : '';

  Future<void> _changeCover(BuildContext context, Playlist? playlist) async {
    final page = pageMessages.page;
    final hasCover = playlist != null
        ? playlist.cover.isNotEmpty
        : _groupCover.isNotEmpty;

    final action = await showCoverSheet(context, hasCover: hasCover);
    if (action == null) return;

    if (action == CoverAction.choose) {
      final file = await pickCoverImage();
      if (file == null) return;
      if (playlist != null) {
        await setPlaylistCover(playlist.id, file);
      } else {
        await setGroupCover(_coverType, name, file);
      }
      pageMessages.show('Cover Photo Updated', fromPage: page);
    } else {
      if (playlist != null) {
        await removePlaylistCover(playlist.id);
      } else {
        await removeGroupCover(_coverType, name);
      }
      pageMessages.show('Cover Photo Removed', fromPage: page);
    }
  }

  Future<void> _addSongs(BuildContext context, Playlist playlist) async {
    final picked = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (context) => PickSongsPage(exclude: playlist.songs.toSet()),
      ),
    );
    if (picked != null && picked.isNotEmpty) {
      await addToPlaylist(playlist.id, picked);
    }
  }

  Future<void> _moveSongs(
    BuildContext context,
    List<Map<String, String>> songs,
  ) async {
    final paths = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => PickSongsPage(
          exclude: songs.map((song) => song['path']!).toSet(),
          moving: true,
        ),
      ),
    );
    if (paths == null || paths.isEmpty || !context.mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Move Songs?',
      message:
          'Set the $_coverType of ${_songsText(paths.length)} to “$name”? This replaces their current $_coverType in Music Vault only.',
      confirmText: 'Move',
      icon: Icons.drive_file_move_outline,
    );
    if (!ok || !context.mounted) return;
    final page = pageMessages.page;
    try {
      await saveLibraryGroup(_coverType, name, movePaths: paths.toSet());
      pageMessages.show(
        'Moved ${paths.length} ${paths.length == 1 ? "Song" : "Songs"}',
        fromPage: page,
      );
    } catch (_) {
      pageMessages.show('Could not move songs.', fromPage: page);
    }
  }
}

enum _Action { rename, cover, add, delete }

class _CollectionMenu extends StatelessWidget with _CollectionActions {
  @override
  final ListKind kind;
  @override
  final String name;

  const _CollectionMenu(this.kind, this.name);

  String get label => switch (kind) {
    ListKind.artist => 'Artist',
    ListKind.album => 'Album',
    _ => 'Playlist',
  };

  Future<void> _select(BuildContext context, _Action action) async {
    final playlist = kind == ListKind.playlist ? _playlist() : null;
    if (kind == ListKind.playlist && playlist == null) return;
    switch (action) {
      case _Action.cover:
        await _changeCover(context, playlist);
      case _Action.add:
        if (playlist != null) {
          await _addSongs(context, playlist);
        } else {
          await _moveSongs(context, _songs());
        }
      case _Action.rename:
      case _Action.delete:
        final deleting = action == _Action.delete;
        if (playlist != null) {
          if (deleting) {
            await deletePlaylistDialog(context, playlist);
          } else {
            await renamePlaylistDialog(context, playlist);
          }
        } else if (await _editGroup(
          context,
          _coverType,
          previous: name,
          delete: deleting,
        )) {
          pageMessages.show('$label ${deleting ? "Deleted" : "Renamed"}');
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unknown =
        kind != ListKind.playlist &&
        groupKey(name) == groupKey(unknownGroup(_coverType));
    PopupMenuItem<_Action> item(_Action action, IconData icon, String title) {
      final color = action == _Action.delete
          ? Theme.of(context).colorScheme.error
          : null;
      return PopupMenuItem(
        value: action,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Flexible(
              child: Text(title, style: TextStyle(color: color)),
            ),
          ],
        ),
      );
    }

    return PopupMenuButton<_Action>(
      padding: EdgeInsets.zero,
      tooltip: '$label options',
      icon: Icon(Icons.more_vert, size: 20, color: mutedColorOf(context)),
      onSelected: (action) => _select(context, action),
      itemBuilder: (_) => [
        item(_Action.rename, Icons.edit_outlined, 'Rename $label'),
        item(
          _Action.cover,
          Icons.photo_outlined,
          kind == ListKind.artist
              ? 'Change Profile Photo'
              : 'Change Cover Photo',
        ),
        if (!unknown) item(_Action.add, Icons.playlist_add, 'Add Songs'),
        if (!unknown)
          item(_Action.delete, Icons.delete_outline, 'Delete $label'),
      ],
    );
  }
}

class SongListPage extends StatelessWidget with _CollectionActions {
  @override
  final ListKind kind;
  @override
  final String name; // album / artist name, or the playlist id

  const SongListPage({super.key, required this.kind, this.name = ''});

  Widget _header(
    BuildContext context,
    String title,
    IconData icon,
    List<Map<String, String>> songs,
    Playlist? playlist,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);
    final canCover = kind != ListKind.favorites;

    final totalMs = songs.fold<int>(
      0,
      (sum, s) => sum + (int.tryParse(s['duration'] ?? '') ?? 0),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: canCover ? () => _changeCover(context, playlist) : null,
            child: Stack(
              children: [
                CollectionArtwork(
                  cover: playlist?.cover ?? _groupCover,
                  embeddedOnly: kind == ListKind.album,
                  // Artist portraits never inherit artwork from a track.
                  songs: kind == ListKind.artist ? const [] : songs,
                  size: 128,
                  radius: kind == ListKind.artist ? 64 : 20,
                  icon: icon,
                ),
                if (canCover)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.photo_camera_outlined,
                        size: 16,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  songs.isEmpty
                      ? _songsText(0)
                      : '${_songsText(songs.length)}  ·  ${formatDuration(totalMs)}',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: songs.isEmpty
                          ? null
                          : () => playQueue(songs, 0),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Play'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      tooltip: 'Shuffle Play',
                      icon: const Icon(Icons.shuffle),
                      onPressed: songs.isEmpty
                          ? null
                          : () => playQueue(
                              songs,
                              Random().nextInt(songs.length),
                              shuffle: true,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        songsNotifier,
        favoritesNotifier,
        playlistsNotifier,
        groupCoversNotifier,
      ]),
      builder: (context, _) {
        final isPlaylist = kind == ListKind.playlist;
        final playlist = isPlaylist ? _playlist() : null;

        // the playlist was just deleted
        if (isPlaylist && playlist == null) {
          return Scaffold(appBar: AppBar(), body: const SizedBox.shrink());
        }

        final songs = _songs();
        final title = isPlaylist
            ? playlist!.name
            : kind == ListKind.favorites
            ? 'Favorites'
            : name;
        final icon = kind == ListKind.album
            ? Icons.album
            : kind == ListKind.artist
            ? Icons.person
            : kind == ListKind.favorites
            ? Icons.star
            : Icons.queue_music;
        final hasMenu = kind != ListKind.favorites;
        final isGroup = kind == ListKind.album || kind == ListKind.artist;
        final canMove =
            isGroup && groupKey(name) != groupKey(unknownGroup(_coverType));

        return Scaffold(
          appBar: AppBar(
            actions: [
              if (canMove)
                IconButton(
                  tooltip: 'Move Songs Here',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => _moveSongs(context, songs),
                ),
              if (isPlaylist)
                IconButton(
                  tooltip: 'Add Songs',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => _addSongs(context, playlist!),
                ),
              if (hasMenu)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (value) async {
                    if (value == 'cover') {
                      try {
                        await _changeCover(context, playlist);
                      } catch (_) {
                        if (context.mounted)
                          pageMessages.show(
                            'Could not update the cover photo.',
                          );
                      }
                    } else if (isGroup) {
                      final saved = await _editGroup(
                        context,
                        _coverType,
                        previous: name,
                        delete: value == 'delete',
                      );
                      if (saved && context.mounted) Navigator.pop(context);
                    } else if (value == 'rename') {
                      await renamePlaylistDialog(context, playlist!);
                    } else if (value == 'delete') {
                      final deleted = await deletePlaylistDialog(
                        context,
                        playlist!,
                      );
                      if (deleted && context.mounted) Navigator.pop(context);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'cover',
                      child: Row(
                        children: [
                          const Icon(Icons.photo_camera_outlined, size: 20),
                          const SizedBox(width: 12),
                          const Text('Change Cover Photo'),
                        ],
                      ),
                    ),
                    if (isGroup || isPlaylist)
                      const PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 20),
                            SizedBox(width: 12),
                            Text('Rename'),
                          ],
                        ),
                      ),
                    if (canMove)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            const Icon(Icons.delete_outline, size: 20),
                            const SizedBox(width: 12),
                            Text(
                              kind == ListKind.album
                                  ? 'Delete Album'
                                  : 'Delete Artist',
                            ),
                          ],
                        ),
                      ),
                    if (isPlaylist)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 20),
                            SizedBox(width: 12),
                            Text('Delete Playlist'),
                          ],
                        ),
                      ),
                  ],
                ),
              const SizedBox(width: 4),
            ],
          ),
          // mini player + navigation bar, same place as on the home screen
          bottomNavigationBar: VaultBottomBar(selected: _tabIndex),
          body: songs.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    _header(context, title, icon, songs, playlist),
                    EmptyState(
                      icon: icon,
                      title: isPlaylist ? 'No Songs Yet' : 'No Songs',
                      message: isPlaylist
                          ? 'Add songs to this playlist.'
                          : kind == ListKind.favorites
                          ? 'Tap the star on a song to keep it here.'
                          : 'There are no songs here.',
                      scrollable: false,
                      action: canMove
                          ? ElevatedButton.icon(
                              onPressed: () => _moveSongs(context, songs),
                              icon: const Icon(Icons.playlist_add),
                              label: const Text('Move Songs Here'),
                            )
                          : isPlaylist
                          ? ElevatedButton.icon(
                              onPressed: () => _addSongs(context, playlist!),
                              icon: const Icon(Icons.add),
                              label: const Text('Add Songs'),
                            )
                          : null,
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: songs.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _header(context, title, icon, songs, playlist);
                    }
                    final song = songs[index - 1];
                    return SongCard(
                      song: song,
                      onTap: () => playQueue(songs, index - 1),
                      onRemove: playlist == null
                          ? null
                          : () =>
                                removeFromPlaylist(playlist.id, song['path']!),
                    );
                  },
                ),
        );
      },
    );
  }
}

// =====================================================================
//  PICK SONGS  (tick the songs to add to a playlist)
// =====================================================================
class PickSongsPage extends StatefulWidget {
  final Set<String> exclude; // songs already in the playlist

  final bool moving;
  const PickSongsPage({
    super.key,
    this.moving = false,
    this.exclude = const {},
  });

  @override
  State<PickSongsPage> createState() => _PickSongsPageState();
}

class _PickSongsPageState extends State<PickSongsPage> {
  final Set<String> _selected = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final muted = mutedColorOf(context);
    final q = _query.toLowerCase();

    final songs = songsNotifier.value.where((s) {
      if (widget.exclude.contains(s['path'])) return false;
      if (q.isEmpty) return true;
      return (s['title'] ?? '').toLowerCase().contains(q) ||
          (s['artist'] ?? '').toLowerCase().contains(q) ||
          (s['album'] ?? '').toLowerCase().contains(q);
    }).toList();

    OutlineInputBorder pill(Color color, double width) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _selected.isEmpty
              ? (widget.moving ? 'Move Songs' : 'Add Songs')
              : '${_selected.length} selected',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: ElevatedButton.icon(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, _selected.toList()),
              icon: const Icon(Icons.check, size: 20),
              label: Text(widget.moving ? 'Next' : 'Add'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: InputDecoration(
                hintText: 'Search songs',
                prefixIcon: const Icon(Icons.search),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: pill(borderColorOf(context), 1),
                enabledBorder: pill(borderColorOf(context), 1),
                focusedBorder: pill(Theme.of(context).colorScheme.secondary, 2),
              ),
            ),
          ),
          Expanded(
            child: songs.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: 'No Songs Found',
                    message: q.isNotEmpty
                        ? 'Try another search.'
                        : 'There are no other songs available.',
                    scrollable: false,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: songs.length,
                    itemBuilder: (context, index) {
                      final song = songs[index];
                      final path = song['path']!;
                      return CheckboxListTile(
                        value: _selected.contains(path),
                        onChanged: (checked) {
                          setState(() {
                            if (checked == true) {
                              _selected.add(path);
                            } else {
                              _selected.remove(path);
                            }
                          });
                        },
                        secondary: SongArtwork(
                          song: song,
                          size: 48,
                          radius: 12,
                        ),
                        title: Text(
                          song['title'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          song['artist'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

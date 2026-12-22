import 'dart:math';
import 'package:flutter/material.dart';
import 'package:music_vault/audio.dart';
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
  final groups = <String, SongGroup>{};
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
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: muted),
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
class GroupsTab extends StatelessWidget {
  final bool albums; // true = albums, false = artists
  final String query;
  final Future<void> Function() onRefresh;

  const GroupsTab({
    super.key,
    required this.albums,
    required this.query,
    required this.onRefresh,
  });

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
            title: songs.isEmpty ? 'No music yet' : 'No results',
            message: songs.isEmpty
                ? 'Add MP3 files to your phone, then pull down to scan again.'
                : 'Try a different word.',
          );
        } else if (albums) {
          content = GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.72,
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
        } else {
          content = ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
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
                  embeddedOnly: true,
                  songs: group.songs,
                  size: 56,
                  radius: 28, // round, like a profile picture
                  icon: Icons.person,
                ),
                title: group.name,
                subtitle:
                    '${_songsText(group.songs.length)}  ·  ${albumCount == 1 ? '1 album' : '$albumCount albums'}',
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, group),
              );
            },
          );
        }

        // pull down = scan the phone again
        return RefreshIndicator(onRefresh: onRefresh, child: content);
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
        : 'Various artists';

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
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Text(
                group.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
              child: Text(
                '$artist  ·  ${_songsText(group.songs.length)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
//  PLAYLISTS TAB  (Favorites first, then your own playlists)
// =====================================================================
Future<void> renamePlaylistDialog(
  BuildContext context,
  Playlist playlist,
) async {
  final name = await showTextInputDialog(
    context,
    title: 'Rename playlist',
    hint: 'Playlist name',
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
    title: 'Delete playlist?',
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

  const PlaylistsTab({super.key, required this.query});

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
      title: 'New playlist',
      hint: 'Playlist name',
      confirmText: 'Create',
    );
    if (name == null || !context.mounted) return;
    final created = await createPlaylist(name);
    if (!context.mounted) return;
    _openPlaylist(context, created.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        playlistsNotifier,
        favoritesNotifier,
        songsNotifier,
      ]),
      builder: (context, _) {
        final q = query.toLowerCase();
        final playlists = playlistsNotifier.value
            .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
            .toList();
        final favoriteCount = songsNotifier.value
            .where((s) => favoritesNotifier.value.contains(s['path']))
            .length;
        final showFavorites = q.isEmpty || 'favorites'.contains(q);

        if (q.isNotEmpty && playlists.isEmpty && !showFavorites) {
          return const EmptyState(
            icon: Icons.search_off,
            title: 'No results',
            message: 'Try a different word.',
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (q.isEmpty)
              _Row(
                leading: ImagePlaceholder(
                  width: 56,
                  height: 56,
                  radius: 14,
                  icon: Icons.add,
                  iconSize: 30,
                  background: selectedTintOf(context),
                  iconColor: selectedColorOf(context),
                ),
                title: 'New playlist',
                subtitle: 'Make your own list of songs',
                onTap: () => _newPlaylist(context),
              ),
            if (showFavorites)
              _Row(
                leading: const ImagePlaceholder(
                  width: 56,
                  height: 56,
                  radius: 14,
                  icon: Icons.star,
                  iconSize: 30,
                ),
                title: 'Favorites',
                subtitle: _songsText(favoriteCount),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        const SongListPage(kind: ListKind.favorites),
                  ),
                ),
              ),
            for (final p in playlists)
              _Row(
                leading: CollectionArtwork(
                  cover: p.cover,
                  songs: songsOfPaths(p.songs),
                  size: 56,
                  radius: 14,
                  icon: Icons.queue_music,
                ),
                title: p.name,
                subtitle: _songsText(songsOfPaths(p.songs).length),
                trailing: PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: Icon(Icons.more_vert, color: mutedColorOf(context)),
                  onSelected: (value) {
                    if (value == 'rename') {
                      renamePlaylistDialog(context, p);
                    } else if (value == 'delete') {
                      deletePlaylistDialog(context, p);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 20),
                          SizedBox(width: 12),
                          Text('Rename'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, size: 20),
                          SizedBox(width: 12),
                          Text('Delete'),
                        ],
                      ),
                    ),
                  ],
                ),
                onTap: () => _openPlaylist(context, p.id),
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

class SongListPage extends StatelessWidget {
  final ListKind kind;
  final String name; // album / artist name, or the playlist id

  const SongListPage({super.key, required this.kind, this.name = ''});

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
    final messenger = ScaffoldMessenger.of(context);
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
      messenger.showSnackBar(
        const SnackBar(content: Text('Cover photo updated')),
      );
    } else {
      if (playlist != null) {
        await removePlaylistCover(playlist.id);
      } else {
        await removeGroupCover(_coverType, name);
      }
      messenger.showSnackBar(
        const SnackBar(content: Text('Cover photo removed')),
      );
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
                  embeddedOnly:
                      kind == ListKind.album || kind == ListKind.artist,
                  songs: songs,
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
                      tooltip: 'Shuffle play',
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

        return Scaffold(
          appBar: AppBar(
            actions: [
              if (isPlaylist)
                IconButton(
                  tooltip: 'Add songs',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => _addSongs(context, playlist!),
                ),
              if (hasMenu)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (value) async {
                    if (value == 'cover') {
                      await _changeCover(context, playlist);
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
                          const Text('Change cover photo'),
                        ],
                      ),
                    ),
                    if (isPlaylist)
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
                    if (isPlaylist)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 20),
                            SizedBox(width: 12),
                            Text('Delete playlist'),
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
                      title: isPlaylist ? 'No songs yet' : 'No songs',
                      message: isPlaylist
                          ? 'Add songs to this playlist.'
                          : kind == ListKind.favorites
                          ? 'Tap the star on a song to keep it here.'
                          : 'There are no songs here.',
                      scrollable: false,
                      action: isPlaylist
                          ? ElevatedButton.icon(
                              onPressed: () => _addSongs(context, playlist!),
                              icon: const Icon(Icons.add),
                              label: const Text('Add songs'),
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

  const PickSongsPage({super.key, this.exclude = const {}});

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
          _selected.isEmpty ? 'Add songs' : '${_selected.length} selected',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: ElevatedButton.icon(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, _selected.toList()),
              icon: const Icon(Icons.check, size: 20),
              label: const Text('Add'),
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
                ? const EmptyState(
                    icon: Icons.search_off,
                    title: 'No songs to add',
                    message: 'Every song is already in this playlist.',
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

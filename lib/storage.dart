import 'dart:convert';
import 'dart:io';
import 'package:music_vault/groups.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';

final OnAudioQuery _audioQuery = OnAudioQuery();

// The app listens to these so every screen updates instantly
final ValueNotifier<Set<String>> favoritesNotifier = ValueNotifier(<String>{});
final ValueNotifier<List<Map<String, String>>> songsNotifier = ValueNotifier(
  <Map<String, String>>[],
);
final ValueNotifier<List<Playlist>> playlistsNotifier = ValueNotifier(
  <Playlist>[],
);

Future<Directory>? _folderFuture;

// Settings, favorites, playlists, edits and cover photos are saved in the
// app's private folder. The music itself is NOT copied or changed:
// Music Vault reads the mp3 files where they already are on the phone.
Future<Directory> getVaultFolder() {
  _folderFuture ??= _findFolder();
  return _folderFuture!;
}

Future<Directory> _findFolder() async {
  final base = await getApplicationDocumentsDirectory();
  final folder = Directory('${base.path}/MusicVault');
  if (!await folder.exists()) {
    await folder.create(recursive: true);
  }
  return folder;
}

String _fileName(String path) => path.split('/').last;

// ===== SMALL JSON HELPERS =====
Future<Map<String, dynamic>> _readJson(String name) async {
  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/$name');
    if (await file.exists()) {
      final data = jsonDecode(await file.readAsString());
      if (data is Map) return Map<String, dynamic>.from(data);
    }
  } catch (e) {
    debugPrint('Could not read $name: $e');
  }
  return <String, dynamic>{};
}

Future<void> _writeJson(String name, Object data) async {
  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/$name');
    await file.writeAsString(jsonEncode(data));
  } catch (e) {
    debugPrint('Could not save $name: $e');
  }
}

// ===== PERMISSION =====
// Android 13+ asks for "Music and audio", older versions for "Storage"
Future<bool> hasAudioPermission() async {
  try {
    return await _audioQuery.permissionsStatus();
  } catch (e) {
    debugPrint('Could not check permission: $e');
    return false;
  }
}

Future<bool> requestAudioPermission() async {
  try {
    if (await _audioQuery.permissionsStatus()) return true;
    return await _audioQuery.permissionsRequest();
  } catch (e) {
    debugPrint('Could not ask permission: $e');
    return false;
  }
}

// ===== READ SONGS =====
// Finds every .mp3 file on the phone (newest first), then applies
// the name edits and cover photos the user saved.
// Each song is a small map:
//   id, path, title, artist, album, albumId, duration (ms), added (ms),
//   size (bytes), cover (custom cover file or ''), origTitle/origArtist/origAlbum
Future<List<Map<String, String>>> loadSongs() async {
  final models = await _audioQuery.querySongs(
    sortType: SongSortType.DATE_ADDED,
    orderType: OrderType.DESC_OR_GREATER,
    uriType: UriType.EXTERNAL,
    ignoreCase: true,
  );

  final edits = await _readJson('edits.json');
  final covers = await _readJson('covers.json');
  final groupCovers = await loadGroupCovers(); // album / artist pictures

  final songs = <Map<String, String>>[];
  for (final s in models) {
    // only mp3 files, and skip empty / broken ones
    if (s.fileExtension.toLowerCase() != 'mp3') continue;
    if ((s.duration ?? 0) <= 0) continue;

    var title = s.title.trim();
    if (title.isEmpty) {
      title = _fileName(
        s.data,
      ).replaceAll(RegExp(r'\.mp3$', caseSensitive: false), '');
    }

    final rawArtist = (s.artist ?? '').trim();
    final artist = (rawArtist.isEmpty || rawArtist == '<unknown>')
        ? 'Unknown Artist'
        : rawArtist;

    final rawAlbum = (s.album ?? '').trim();
    final album = (rawAlbum.isEmpty || rawAlbum == '<unknown>')
        ? 'Unknown Album'
        : rawAlbum;

    // the user's own edits win over the names inside the file
    final edit = edits[s.data];
    String pick(String key, String original) {
      if (edit is Map) {
        final value = edit[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return original;
    }

    // custom cover photo (only if the file still exists)
    var cover = '';
    final savedCover = covers[s.data];
    if (savedCover is String && savedCover.isNotEmpty) {
      if (File(savedCover).existsSync()) cover = savedCover;
    }

    final albumName = pick('album', album);
    songs.add({
      'id': s.id.toString(),
      'path': s.data,
      'title': pick('title', title),
      'artist': pick('artist', artist),
      'album': albumName,
      'albumId': (s.albumId ?? 0).toString(),
      'duration': (s.duration ?? 0).toString(),
      'added': ((s.dateAdded ?? 0) * 1000).toString(),
      'size': s.size.toString(),
      'cover': cover,
      // the album's own picture (used when the song has no picture of its own)
      'albumCover': groupCovers[groupCoverKey('album', albumName)] ?? '',
      'origTitle': title,
      'origArtist': artist,
      'origAlbum': album,
    });
  }
  return songs;
}

// Reads the phone again and tells every screen about the new list
Future<List<Map<String, String>>> refreshSongs() async {
  final songs = await loadSongs();
  songsNotifier.value = songs;
  return songs;
}

// path list -> song maps (songs that no longer exist are skipped)
List<Map<String, String>> songsOfPaths(List<String> paths) {
  final byPath = {for (final s in songsNotifier.value) s['path']!: s};
  final result = <Map<String, String>>[];
  for (final p in paths) {
    final song = byPath[p];
    if (song != null) result.add(song);
  }
  return result;
}

Map<String, String> _savedGroups = {};

Iterable<String> savedGroupNames(String field) => _savedGroups.entries
    .where((entry) => entry.key.startsWith('$field:'))
    .map((entry) => entry.value);

Future<Map<String, dynamic>> _readEdits() async {
  final folder = await getVaultFolder();
  final file = File('${folder.path}/edits.json');
  if (!await file.exists()) return {};
  return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
}

Future<void> _commitEdits(Map<String, dynamic> edits) async {
  final folder = await getVaultFolder();
  final path = '${folder.path}/edits.json';
  final temp = File('$path.tmp');
  await temp.writeAsString(jsonEncode(edits), flush: true);
  await temp.rename(path);
}

Future<void> saveLibraryGroup(
  String field,
  String name, {
  String? previous,
  bool delete = false,
  Set<String>? movePaths,
}) async {
  final edits = await _readEdits();
  final covers = Map<String, String>.of(groupCoversNotifier.value);
  final oldPhoto = previous == null ? '' : groupCoverOf(field, previous);
  final songs = songsNotifier.value;
  updateGroupData(
    edits: edits,
    covers: covers,
    songs: songs,
    field: field,
    name: name,
    previous: previous,
    delete: delete,
    movePaths: movePaths,
  );
  await _commitEdits(edits);
  _savedGroups = storedGroups(edits);
  groupCoversNotifier.value = covers;
  songsNotifier.value = [
    for (final song in songs)
      _applyGroupEdit(song, edits[song['path']], field, covers),
  ];
  if (delete) await _deleteCoverIfUnused(oldPhoto);
}

Map<String, String> _applyGroupEdit(
  Map<String, String> song,
  dynamic edit,
  String field,
  Map<String, String> covers,
) {
  if (edit is! Map || edit[field] is! String) return song;
  final value = edit[field] as String;
  return {
    ...song,
    field: value,
    if (field == 'album')
      'albumCover': covers[groupCoverKey('album', value)] ?? '',
  };
}

Future<void> _saveGroupCovers(Map<String, String> covers) async {
  final edits = await _readEdits();
  edits[groupArtKey] = covers;
  await _commitEdits(edits);
  groupCoversNotifier.value = covers;
}

// ===== UPDATE SONG INFO =====
// Saves a new title / artist / album for one song.
// Only the differences are kept, so "reset" just means saving the original.
// (The mp3 file itself is not changed, the edit lives inside Music Vault.)
Future<void> saveSongInfo(
  Map<String, String> song,
  String title,
  String artist,
  String album, {
  bool refresh = true,
}) async {
  final path = song['path']!;
  final edits = await _readEdits();

  final entry = <String, String>{};
  if (title.trim().isNotEmpty && title.trim() != song['origTitle']) {
    entry['title'] = title.trim();
  }
  if (artist.trim().isNotEmpty && artist.trim() != song['origArtist']) {
    entry['artist'] = artist.trim();
  }
  if (album.trim().isNotEmpty && album.trim() != song['origAlbum']) {
    entry['album'] = album.trim();
  }

  if (entry.isEmpty) {
    edits.remove(path);
  } else {
    edits[path] = entry;
  }
  await _commitEdits(edits);
  if (refresh) await refreshSongs();
}

// ===== COVER PHOTOS =====
Future<Directory> _coversFolder() async {
  final folder = await getVaultFolder();
  final dir = Directory('${folder.path}/covers');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

// Opens the gallery and returns the chosen picture (or null)
Future<File?> pickCoverImage() async {
  try {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 88,
    );
    if (picked == null) return null;
    return File(picked.path);
  } catch (e) {
    debugPrint('Could not pick image: $e');
    return null;
  }
}

// Copies the chosen picture into the app folder (a new file name each time,
// so the screen never shows an old cached picture)
Future<String> _storeCover(File picked) async {
  final dir = await _coversFolder();
  final name = 'cover_${DateTime.now().microsecondsSinceEpoch}.jpg';
  final saved = await picked.copy('${dir.path}/$name');
  return saved.path;
}

// Deletes a cover file when no song and no playlist uses it any more
Future<void> _deleteCoverIfUnused(String path) async {
  if (path.isEmpty) return;
  try {
    final covers = await _readJson('covers.json');
    final used =
        covers.values.contains(path) ||
        groupCoversNotifier.value.values.contains(path) ||
        playlistsNotifier.value.any((p) => p.cover == path);
    if (used) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
  } catch (e) {
    debugPrint('Could not delete cover: $e');
  }
}

// One picture for one or many songs (an album or artist uses many)
Future<void> setSongCovers(
  List<String> songPaths,
  File picked, {
  bool refresh = true,
}) async {
  final stored = await _storeCover(picked);
  final covers = await _readJson('covers.json');
  final old = <String>{};
  for (final p in songPaths) {
    final previous = covers[p];
    if (previous is String) old.add(previous);
    covers[p] = stored;
  }
  await _writeJson('covers.json', covers);
  for (final o in old) {
    await _deleteCoverIfUnused(o);
  }
  if (refresh) await refreshSongs();
}

Future<void> removeSongCovers(
  List<String> songPaths, {
  bool refresh = true,
}) async {
  final covers = await _readJson('covers.json');
  final old = <String>{};
  for (final p in songPaths) {
    final previous = covers.remove(p);
    if (previous is String) old.add(previous);
  }
  await _writeJson('covers.json', covers);
  for (final o in old) {
    await _deleteCoverIfUnused(o);
  }
  if (refresh) await refreshSongs();
}

// ===== ALBUM AND ARTIST COVER PHOTOS =====
// Read legacy groupcovers.json until the first group or cover edit.
// They are separate from the song pictures, for example:
//   {"album:the kill": "/path/cover_1.jpg", "artist:muse": "/path/cover_2.jpg"}
final ValueNotifier<Map<String, String>> groupCoversNotifier = ValueNotifier(
  <String, String>{},
);

// type = 'album' or 'artist'. Upper / lower case does not matter.
String groupCoverKey(String type, String name) =>
    '$type:${name.trim().toLowerCase()}';

// the picture file of an album / artist ('' = none)
String groupCoverOf(String type, String name) =>
    groupCoversNotifier.value[groupCoverKey(type, name)] ?? '';

Future<Map<String, String>> loadGroupCovers() async {
  final edits = await _readJson('edits.json');
  _savedGroups = storedGroups(edits);
  final raw = edits[groupArtKey] is Map
      ? Map<String, dynamic>.from(edits[groupArtKey])
      : await _readJson('groupcovers.json');
  final result = <String, String>{};
  raw.forEach((key, value) {
    if (value is String && value.isNotEmpty && File(value).existsSync()) {
      result[key] = value;
    }
  });
  groupCoversNotifier.value = result;
  return result;
}

// puts the album pictures on the songs (quick, no new scan of the phone)
void _applyAlbumCovers() {
  final covers = groupCoversNotifier.value;
  songsNotifier.value = [
    for (final s in songsNotifier.value)
      {
        ...s,
        'albumCover': covers[groupCoverKey('album', s['album'] ?? '')] ?? '',
      },
  ];
}

Future<void> setGroupCover(String type, String name, File picked) async {
  final stored = await _storeCover(picked);
  final covers = Map<String, String>.of(groupCoversNotifier.value);
  final key = groupCoverKey(type, name);
  final old = covers[key] ?? '';
  covers[key] = stored;
  await _saveGroupCovers(covers);
  if (type == 'album') _applyAlbumCovers();
  await _deleteCoverIfUnused(old);
}

Future<void> removeGroupCover(String type, String name) async {
  final covers = Map<String, String>.of(groupCoversNotifier.value);
  final old = covers.remove(groupCoverKey(type, name)) ?? '';
  await _saveGroupCovers(covers);
  if (type == 'album') _applyAlbumCovers();
  await _deleteCoverIfUnused(old);
}

// ===== PLAYLISTS =====
// Stored in MusicVault/playlists.json
class Playlist {
  final String id;
  String name;
  String cover; // custom cover file, '' = use the first song's picture
  List<String> songs; // song file paths, in order

  Playlist({
    required this.id,
    required this.name,
    this.cover = '',
    List<String>? songs,
  }) : songs = songs ?? <String>[];

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'cover': cover,
    'songs': songs,
  };

  factory Playlist.fromJson(Map<String, dynamic> json) {
    final raw = json['songs'];
    return Playlist(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Playlist').toString(),
      cover: (json['cover'] ?? '').toString(),
      songs: raw is List ? raw.whereType<String>().toList() : <String>[],
    );
  }
}

Future<void> loadPlaylists() async {
  final data = await _readJson('playlists.json');
  final raw = data['playlists'];
  if (raw is List) {
    final list = <Playlist>[];
    for (final item in raw) {
      if (item is Map) {
        list.add(Playlist.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    playlistsNotifier.value = list;
  }
}

Future<void> _savePlaylists() async {
  await _writeJson('playlists.json', {
    'playlists': playlistsNotifier.value.map((p) => p.toJson()).toList(),
  });
}

Future<Playlist> createPlaylist(
  String name, {
  List<String> songs = const [],
}) async {
  final playlist = Playlist(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    name: name.trim().isEmpty ? 'New playlist' : name.trim(),
    songs: List<String>.of(songs),
  );
  playlistsNotifier.value = [...playlistsNotifier.value, playlist];
  await _savePlaylists();
  return playlist;
}

Future<void> _updatePlaylist(
  String id,
  void Function(Playlist p) change,
) async {
  final list = playlistsNotifier.value;
  final index = list.indexWhere((p) => p.id == id);
  if (index == -1) return;
  change(list[index]);
  playlistsNotifier.value = List<Playlist>.of(list); // tells the screens
  await _savePlaylists();
}

Future<void> renamePlaylist(String id, String name) async {
  if (name.trim().isEmpty) return;
  await _updatePlaylist(id, (p) => p.name = name.trim());
}

Future<void> deletePlaylist(String id) async {
  final list = playlistsNotifier.value;
  final index = list.indexWhere((p) => p.id == id);
  if (index == -1) return;
  final cover = list[index].cover;
  playlistsNotifier.value = list.where((p) => p.id != id).toList();
  await _savePlaylists();
  await _deleteCoverIfUnused(cover);
}

Future<void> addToPlaylist(String id, List<String> paths) async {
  await _updatePlaylist(id, (p) {
    for (final path in paths) {
      if (!p.songs.contains(path)) p.songs.add(path);
    }
  });
}

Future<void> removeFromPlaylist(String id, String path) async {
  await _updatePlaylist(id, (p) => p.songs.remove(path));
}

Future<void> setPlaylistCover(String id, File picked) async {
  final stored = await _storeCover(picked);
  String old = '';
  await _updatePlaylist(id, (p) {
    old = p.cover;
    p.cover = stored;
  });
  await _deleteCoverIfUnused(old);
}

Future<void> removePlaylistCover(String id) async {
  String old = '';
  await _updatePlaylist(id, (p) {
    old = p.cover;
    p.cover = '';
  });
  await _deleteCoverIfUnused(old);
}

// ===== FAVORITES =====
// Stored in MusicVault/favorites.cfg (one song file path per line)
Future<void> loadFavorites() async {
  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/favorites.cfg');
    if (await file.exists()) {
      final content = await file.readAsString();
      favoritesNotifier.value = content
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet();
    }
  } catch (e) {
    debugPrint('Could not read favorites: $e');
  }
}

// Star / un-star a song
Future<void> toggleFavorite(String path) async {
  final names = Set<String>.of(favoritesNotifier.value);
  if (!names.remove(path)) {
    names.add(path);
  }
  favoritesNotifier.value = names; // updates every screen right away

  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/favorites.cfg');
    await file.writeAsString(names.join('\n'));
  } catch (e) {
    debugPrint('Could not save favorites: $e');
  }
}

// ===== THEME SETTING =====
// Stored in MusicVault/theme.cfg
Future<bool> loadIsDark() async {
  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/theme.cfg');
    if (await file.exists()) {
      return (await file.readAsString()).trim() == 'dark';
    }
  } catch (e) {
    debugPrint('Could not read theme: $e');
  }
  return true; // music apps look good in dark mode, so it is the default
}

Future<void> saveIsDark(bool isDark) async {
  try {
    final folder = await getVaultFolder();
    final file = File('${folder.path}/theme.cfg');
    await file.writeAsString(isDark ? 'dark' : 'light');
  } catch (e) {
    debugPrint('Could not save theme: $e');
  }
}

// Paths are absolute, so these reserved keys cannot collide with song entries.
const groupNamesKey = '_libraryGroups';
const groupArtKey = '_libraryCovers';

String groupKey(String name) => name.trim().toLowerCase();
String unknownGroup(String field) =>
    field == 'album' ? 'Unknown Album' : 'Unknown Artist';

Map<String, String> storedGroups(Map<String, dynamic> edits) =>
    Map<String, String>.from(edits[groupNamesKey] as Map? ?? {});

// A single metadata update keeps group names, artwork and song assignments together.
void updateGroupData({
  required Map<String, dynamic> edits,
  required Map<String, String> covers,
  required List<Map<String, String>> songs,
  required String field,
  required String name,
  String? previous,
  bool delete = false,
  Set<String>? movePaths,
}) {
  if (field != 'artist' && field != 'album') throw ArgumentError(field);
  final groups = storedGroups(edits);
  final label = name.trim();
  final key = '$field:${groupKey(label)}';
  final old = previous == null ? null : '$field:${groupKey(previous)}';
  final unknown = unknownGroup(field);
  final reserved = '$field:${groupKey(unknown)}';
  if (label.isEmpty || key == reserved || (delete && old == reserved)) {
    throw const FormatException('Choose a different name.');
  }
  if (movePaths == null &&
      !delete &&
      key != old &&
      (groups.containsKey(key) ||
          covers.containsKey(key) ||
          songs.any((s) => groupKey(s[field]!) == groupKey(label)))) {
    throw const FormatException('That name is already in use.');
  }
  if (old != null) {
    groups.remove(old);
    final picture = covers.remove(old);
    if (!delete && picture != null) covers[key] = picture;
  }
  if (!delete) groups[key] = label;
  for (final song in songs) {
    final path = song['path']!;
    final matches =
        movePaths?.contains(path) ??
        (old != null && old == '$field:${groupKey(song[field]!)}');
    if (!matches) continue;
    final entry = Map<String, dynamic>.from(edits[path] as Map? ?? {});
    entry[field] = delete ? unknown : label;
    edits[path] = entry;
  }
  edits[groupNamesKey] = groups;
  edits[groupArtKey] = covers;
}

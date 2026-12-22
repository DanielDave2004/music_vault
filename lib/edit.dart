import 'dart:io';
import 'package:flutter/material.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';

// =====================================================================
//  EDIT SONG
//  Change the song name, artist, album and the cover photo.
//  The edits are saved inside Music Vault (the MP3 file is not touched).
// =====================================================================
class EditSong extends StatefulWidget {
  final Map<String, String> song;

  const EditSong({super.key, required this.song});

  @override
  State<EditSong> createState() => _EditSongState();
}

class _EditSongState extends State<EditSong> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;

  late final String _initialTitle;
  late final String _initialArtist;
  late final String _initialAlbum;

  File? _newCover; // a picture chosen but not saved yet
  bool _removeCover = false; // the custom cover will be removed on save
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initialTitle = widget.song['title'] ?? '';
    _initialArtist = widget.song['artist'] ?? '';
    _initialAlbum = widget.song['album'] ?? '';

    _titleController = TextEditingController(text: _initialTitle);
    _artistController = TextEditingController(text: _initialArtist);
    _albumController = TextEditingController(text: _initialAlbum);

    _titleController.addListener(_onChanged);
    _artistController.addListener(_onChanged);
    _albumController.addListener(_onChanged);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    super.dispose();
  }

  void _onChanged() {
    final changed =
        _titleController.text != _initialTitle ||
        _artistController.text != _initialArtist ||
        _albumController.text != _initialAlbum ||
        _newCover != null ||
        _removeCover;
    if (changed != _dirty) {
      setState(() => _dirty = changed);
    }
  }

  // ===== COVER PHOTO =====
  Future<void> _changeCover() async {
    final hasCover =
        _newCover != null ||
        (!_removeCover && (widget.song['cover'] ?? '').isNotEmpty);

    final action = await showCoverSheet(context, hasCover: hasCover);
    if (action == null) return;

    if (action == CoverAction.choose) {
      final file = await pickCoverImage();
      if (file == null || !mounted) return;
      setState(() {
        _newCover = file;
        _removeCover = false;
      });
    } else {
      setState(() {
        _newCover = null;
        _removeCover = true;
      });
    }
    _onChanged();
  }

  // names back to what is written inside the mp3 file
  void _resetNames() {
    _titleController.text = widget.song['origTitle'] ?? _initialTitle;
    _artistController.text = widget.song['origArtist'] ?? _initialArtist;
    _albumController.text = widget.song['origAlbum'] ?? _initialAlbum;
  }

  // ===== SAVE =====
  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The song name cannot be empty')),
      );
      return;
    }

    if (!_dirty) {
      Navigator.pop(context, false);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final path = widget.song['path']!;
    setState(() => _saving = true);

    await saveSongInfo(
      widget.song,
      title,
      _artistController.text,
      _albumController.text,
      refresh: false,
    );
    if (_newCover != null) {
      await setSongCovers([path], _newCover!, refresh: false);
    } else if (_removeCover) {
      await removeSongCovers([path], refresh: false);
    }
    await refreshSongs(); // every screen shows the new info

    if (!mounted) return;
    Navigator.pop(context, true);
    messenger.showSnackBar(const SnackBar(content: Text('Song updated')));
  }

  // ===== CANCEL =====
  Future<void> _cancel() async {
    if (!_dirty) {
      Navigator.pop(context, false);
      return;
    }

    final discard = await showConfirmDialog(
      context,
      title: 'Discard changes?',
      message: 'Your edits will not be saved.',
      confirmText: 'Discard',
      cancelText: 'Keep editing',
      icon: Icons.delete_sweep_outlined,
    );

    if (discard && mounted) {
      Navigator.pop(context, false);
    }
  }

  Widget _preview() {
    const size = 180.0;

    if (_newCover != null) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Image.file(
            _newCover!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * 3).round(),
          ),
        ),
      );
    }

    final shown = _removeCover ? {...widget.song, 'cover': ''} : widget.song;
    return SongArtwork(song: shown, size: size, radius: 24);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);

    // PopScope also catches the phone's back button / back swipe
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _cancel();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Cancel',
            icon: const Icon(Icons.close),
            onPressed: _cancel,
          ),
          title: const Text('Edit song'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 12),
              child: ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check, size: 20),
                label: const Text('Save'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
            child: Column(
              children: [
                // cover photo (tap to change)
                Center(
                  child: GestureDetector(
                    onTap: _changeCover,
                    child: Stack(
                      children: [
                        _preview(),
                        Positioned(
                          right: 8,
                          bottom: 8,
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 20,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _changeCover,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Change cover photo'),
                ),
                const SizedBox(height: 16),

                // name / artist / album
                TextField(
                  controller: _titleController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Song name',
                    prefixIcon: Icon(Icons.music_note_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _artistController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Artist',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _albumController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Album',
                    prefixIcon: Icon(Icons.album_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _resetNames,
                    icon: const Icon(Icons.restore),
                    label: const Text('Reset names to original'),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Songs with the same album or artist name are grouped '
                  'together. Changes are saved inside Music Vault; the MP3 '
                  'file itself is not changed.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

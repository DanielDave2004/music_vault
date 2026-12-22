import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/library.dart';
import 'package:music_vault/settings.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  watchAppClose(); // paused + swiped away from recents = remove the card

  // lets the music keep playing with the screen off,
  // and adds the notification / lock screen controls
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.musicvault.app.channel.audio',
      androidNotificationChannelName: 'Music Vault playback',
      androidNotificationOngoing: true,
    );
  } catch (e) {
    // the app still opens; Settings > Playback diagnostics shows this error
    backgroundInitError = e.toString();
    debugPrint('Background audio could not start: $e');
  }

  // tells Android this app plays music (audio focus, media controls)
  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  } catch (e) {
    debugPrint('Audio session problem: $e');
  }

  // load the saved light/dark mode
  final isDark = await loadIsDark();
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;

  // load the starred songs and the playlists
  await loadFavorites();
  await loadPlaylists();
  await loadGroupCovers(); // album and artist pictures

  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Music Vault',
          scaffoldMessengerKey: messengerKey,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: mode,
          home: const myHomePage(),
        );
      },
    );
  }
}

enum SongSort { recent, title, artist }

// ignore: camel_case_types
class myHomePage extends StatefulWidget {
  const myHomePage({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _MainState createState() => _MainState();
}

class _MainState extends State<myHomePage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  String _query = '';
  bool _loading = true;
  bool _hasPermission = true;
  bool _askedNotifications = false;
  SongSort _sort = SongSort.recent;
  // 0 = Songs, 1 = Albums, 2 = Artists, 3 = Playlists, 4 = Settings
  // (kept in tabNotifier, so the album / artist pages can change it too)
  int _tab = tabNotifier.value;

  static const List<String> _searchHints = [
    'Search songs, artists, albums',
    'Search albums',
    'Search artists',
    'Search playlists',
  ];

  @override
  void initState() {
    super.initState();
    tabNotifier.addListener(_onTabChanged);
    _startUp();
  }

  @override
  void dispose() {
    tabNotifier.removeListener(_onTabChanged);
    _searchController.dispose();
    super.dispose();
  }

  // ask for permission, then look for the mp3 files
  Future<void> _startUp() async {
    final granted = await requestAudioPermission();
    if (!mounted) return;
    if (!granted) {
      setState(() {
        _hasPermission = false;
        _loading = false;
      });
      return;
    }
    _hasPermission = true;
    await _refresh();

    // ask once for the notification permission, so the playing song
    // shows in the notification (needed on Android 13 and newer)
    if (!_askedNotifications) {
      _askedNotifications = true;
      await requestNotificationPermission();
    }
  }

  // ===== READ (all songs) =====
  Future<void> _refresh() async {
    try {
      await refreshSongs();
    } catch (e) {
      debugPrint('Could not load songs: $e');
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _rescan() async {
    setState(() => _loading = true);
    await _startUp();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${songsNotifier.value.length} songs found')),
    );
  }

  int get _favoriteCount => songsNotifier.value
      .where((s) => favoritesNotifier.value.contains(s['path']))
      .length;

  // songs shown in the Songs tab (depends on search text and sorting)
  List<Map<String, String>> _visibleSongs(List<Map<String, String>> songs) {
    Iterable<Map<String, String>> list = songs;

    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list.where((s) {
        return (s['title'] ?? '').toLowerCase().contains(q) ||
            (s['artist'] ?? '').toLowerCase().contains(q) ||
            (s['album'] ?? '').toLowerCase().contains(q);
      });
    }

    final result = list.toList();
    switch (_sort) {
      case SongSort.recent:
        break; // already newest first
      case SongSort.title:
        result.sort(
          (a, b) => (a['title'] ?? '').toLowerCase().compareTo(
            (b['title'] ?? '').toLowerCase(),
          ),
        );
        break;
      case SongSort.artist:
        result.sort(
          (a, b) => (a['artist'] ?? '').toLowerCase().compareTo(
            (b['artist'] ?? '').toLowerCase(),
          ),
        );
        break;
    }
    return result;
  }

  void _goTo(int index) {
    tabNotifier.value = index;
  }

  // a tab was chosen (here, in the drawer, or on an album / artist page)
  void _onTabChanged() {
    if (!mounted || _tab == tabNotifier.value) return;
    _searchController.clear();
    setState(() {
      _tab = tabNotifier.value;
      _query = '';
    });
  }

  void _openDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: _buildDrawer(context),

      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Menu',
          icon: const Icon(Icons.menu),
          onPressed: _openDrawer,
        ),
        title: const Text(
          'Music Vault',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
        ),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'About Music Vault',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showInfoDialog(context),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: borderColorOf(context)),
        ),
      ),

      // mini player sits right above the navigation bar
      bottomNavigationBar: const VaultBottomBar(isHome: true),

      // ===== BODY: search bar + the tab =====
      body: Column(
        children: [
          if (_tab != 4) _buildSearch(context),
          Expanded(child: _buildBody(context)),
        ],
      ),
    );
  }

  // ===== SEARCH BAR (inside the body) =====
  Widget _buildSearch(BuildContext context) {
    OutlineInputBorder pill(Color color, double width) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(28),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 10, 16, _tab == 0 ? 0 : 8),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onChanged: (value) => setState(() => _query = value.trim()),
        decoration: InputDecoration(
          hintText: _searchHints[_tab],
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: pill(borderColorOf(context), 1),
          enabledBorder: pill(borderColorOf(context), 1),
          focusedBorder: pill(Theme.of(context).colorScheme.secondary, 2),
        ),
      ),
    );
  }

  // ===== WHICH TAB IS SHOWN =====
  Widget _buildBody(BuildContext context) {
    if (_tab == 4) return SettingsPage(onRescan: _rescan);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_hasPermission) {
      return EmptyState(
        icon: Icons.lock_outline,
        title: 'Allow access to your music',
        message:
            'Music Vault needs permission to find the MP3 files on your phone.',
        action: ElevatedButton.icon(
          onPressed: () async {
            setState(() => _loading = true);
            await _startUp();
          },
          icon: const Icon(Icons.check),
          label: const Text('Allow'),
        ),
      );
    }

    switch (_tab) {
      case 0:
        return _buildSongsTab(context);
      case 1:
        return GroupsTab(albums: true, query: _query, onRefresh: _refresh);
      case 2:
        return GroupsTab(albums: false, query: _query, onRefresh: _refresh);
      default:
        return PlaylistsTab(query: _query);
    }
  }

  // ===== SONGS TAB =====
  Widget _buildSongsTab(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, String>>>(
      valueListenable: songsNotifier,
      builder: (context, songs, _) {
        final visible = _visibleSongs(songs);

        Widget content;
        if (songs.isEmpty) {
          content = const EmptyState(
            icon: Icons.library_music_outlined,
            title: 'No MP3 files found',
            message:
                'Add some music to your phone, then pull down to scan again.',
          );
        } else if (visible.isEmpty) {
          content = const EmptyState(
            icon: Icons.search_off,
            title: 'No results',
            message: 'Try a different word.',
          );
        } else {
          content = ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              return SongCard(
                song: visible[index],
                onTap: () => playQueue(visible, index),
              );
            },
          );
        }

        return Column(
          children: [
            _audioHeader(context, visible.length),
            Expanded(
              child: RefreshIndicator(onRefresh: _refresh, child: content),
            ),
          ],
        );
      },
    );
  }

  Widget _audioHeader(BuildContext context, int count) {
    const labels = {
      SongSort.recent: 'Recently Added',
      SongSort.title: 'Title (A–Z)',
      SongSort.artist: 'Artist (A–Z)',
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 0, 12, 2),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'All Audio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            count == 1 ? '1 song' : '$count songs',
            style: TextStyle(fontSize: 13, color: mutedColorOf(context)),
          ),
          PopupMenuButton<SongSort>(
            tooltip: 'Sort Audio',
            icon: const Icon(Icons.sort),
            position: PopupMenuPosition.under,
            initialValue: _sort,
            onSelected: (value) => setState(() => _sort = value),
            itemBuilder: (_) => [
              for (final entry in labels.entries)
                CheckedPopupMenuItem<SongSort>(
                  checked: entry.key == _sort,
                  value: entry.key,
                  child: Text(entry.value),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===== DRAWER =====
  Widget _buildDrawer(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final scheme = Theme.of(context).colorScheme;

    return Drawer(
      // Builder: the counts are worked out only when the drawer is opened
      child: Builder(
        builder: (context) {
          final songs = songsNotifier.value;
          final albumCount = groupSongs(songs, 'album').length;
          final artistCount = groupSongs(songs, 'artist').length;

          return Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, top + 20, 16, 18),
                child: Row(
                  children: [
                    ImagePlaceholder(
                      width: 46,
                      height: 46,
                      radius: 13,
                      iconSize: 28,
                      background: scheme.primary,
                      iconColor: scheme.onPrimary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Music Vault',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${songs.length} songs  ·  $_favoriteCount favorites',
                            style: TextStyle(
                              color: mutedColorOf(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: borderColorOf(context)),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _drawerItem(
                      context,
                      const Icon(Icons.music_note_outlined),
                      'Songs',
                      0,
                      count: songs.length,
                    ),
                    _drawerItem(
                      context,
                      const Icon(Icons.album_outlined),
                      'Albums',
                      1,
                      count: albumCount,
                    ),
                    _drawerItem(
                      context,
                      const Icon(Icons.person_outline),
                      'Artists',
                      2,
                      count: artistCount,
                    ),
                    _drawerItem(
                      context,
                      const Icon(Icons.queue_music_outlined),
                      'Playlists',
                      3,
                      count: playlistsNotifier.value.length,
                    ),
                    // Favorites opens its own page
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: const Icon(Icons.star_outline),
                        title: const Text(
                          'Favorites',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing: Text(
                          '$_favoriteCount',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onTap: () {
                          Navigator.pop(context); // close the drawer
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const SongListPage(kind: ListKind.favorites),
                            ),
                          );
                        },
                      ),
                    ),
                    _drawerItem(
                      context,
                      const Icon(Icons.settings_outlined),
                      'Settings',
                      4,
                    ),
                    const Divider(height: 24),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: const Icon(Icons.refresh),
                      title: const Text(
                        'Rescan music',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () {
                        Navigator.pop(context); // close the drawer
                        _rescan();
                      },
                    ),
                    ValueListenableBuilder<ThemeMode>(
                      valueListenable: themeNotifier,
                      builder: (context, mode, _) {
                        return SwitchListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          secondary: const Icon(Icons.dark_mode_outlined),
                          title: const Text(
                            'Dark mode',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          value: mode == ThemeMode.dark,
                          onChanged: (_) => toggleTheme(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _drawerItem(
    BuildContext context,
    Widget icon,
    String label,
    int index, {
    int? count,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selected: _tab == index,
        selectedTileColor: selectedTintOf(context),
        selectedColor: selectedColorOf(context),
        leading: icon,
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: count == null
            ? null
            : Text(
                '$count',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
        onTap: () {
          Navigator.pop(context); // close the drawer
          _goTo(index);
        },
      ),
    );
  }
}

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/library.dart';
import 'package:music_vault/settings.dart';
import 'package:music_vault/messages.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  watchAppClose(); // paused + swiped away from recents = remove the card

  // lets the music keep playing with the screen off,
  // and adds the notification / lock screen controls
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.musicvault.data.channel.audio',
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
          navigatorObservers: [pageMessages],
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

class _MainState extends State<myHomePage> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  String _query = '';
  bool _loading = true;
  bool _hasPermission = false;
  bool _askedNotifications = false;
  bool _favoritesOnly = false;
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
    WidgetsBinding.instance.addObserver(this);
    tabNotifier.addListener(_onTabChanged);
    _startUp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tabNotifier.removeListener(_onTabChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasPermission && !_loading) {
      _startUp();
    }
  }

  // Only the Allow button should launch Android's audio permission dialog.
  Future<void> _startUp({bool request = false}) async {
    if (!_loading) setState(() => _loading = true);
    final granted = request
        ? await requestAudioPermission()
        : await hasAudioPermission();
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
    if (mounted && !_askedNotifications) {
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
    if (_loading) return;
    final page = pageMessages.page;
    await _startUp();
    if (!mounted || !_hasPermission) return;
    pageMessages.show(
      '${songsNotifier.value.length} ${songsNotifier.value.length == 1 ? "Song" : "Songs"} Found',
      fromPage: page,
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
    pageMessages.changePage();
    _searchController.clear();
    setState(() {
      _tab = tabNotifier.value;
      _favoritesOnly = false;
      _query = '';
    });
  }

  final _selectedDrawerRow = GlobalKey();

  void _revealDrawerSelection(bool open) {
    if (!open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scaffoldKey.currentState?.isDrawerOpen != true) return;
      final row = _selectedDrawerRow.currentContext;
      if (row == null) return;
      row.findRenderObject()?.showOnScreen(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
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
      onDrawerChanged: _revealDrawerSelection,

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
      padding: EdgeInsets.fromLTRB(16, 10, 16, _tab <= 3 ? 0 : 8),
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onChanged: (value) => setState(() => _query = value.trim()),
        decoration: InputDecoration(
          hintText: _favoritesOnly ? 'Search favorites' : _searchHints[_tab],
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
  void _clearGroupSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  Widget _buildBody(BuildContext context) {
    if (_tab == 4) return SettingsPage(onRescan: _rescan);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_hasPermission) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.library_music_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 14),
              const Text(
                'Allow audio access to browse and play music on this device.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (!_loading) _startUp(request: true);
                },
                child: const Text('Allow Audio Access'),
              ),
              TextButton(
                onPressed: openAppSettings,
                child: const Text('Open App Settings'),
              ),
            ],
          ),
        ),
      );
    }

    switch (_tab) {
      case 0:
        return _buildSongsTab(context);
      case 1:
        return GroupsTab(
          onChanged: _clearGroupSearch,
          albums: true,
          query: _query,
          onRefresh: _refresh,
        );
      case 2:
        return GroupsTab(
          onChanged: _clearGroupSearch,
          albums: false,
          query: _query,
          onRefresh: _refresh,
        );
      default:
        return PlaylistsTab(query: _query, onChanged: _clearGroupSearch);
    }
  }

  // ===== SONGS TAB =====
  Widget _buildSongsTab(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([songsNotifier, favoritesNotifier]),
      builder: (context, _) {
        final songs = songsNotifier.value;
        final favorites = favoritesNotifier.value;
        final source = _favoritesOnly
            ? songs.where((song) => favorites.contains(song['path'])).toList()
            : songs;
        final visible = _visibleSongs(source);

        Widget content;
        if (_favoritesOnly && source.isEmpty) {
          content = const EmptyState(
            icon: Icons.star_outline,
            title: 'No Favorites Yet',
            message:
                'Switch to All Audio and tap the star beside a song to save it here.',
          );
        } else if (songs.isEmpty) {
          content = const EmptyState(
            icon: Icons.library_music_outlined,
            title: 'No MP3 Files Found',
            message:
                'Add some music to your phone, then pull down to scan again.',
          );
        } else if (visible.isEmpty) {
          content = const EmptyState(
            icon: Icons.search_off,
            title: 'No Results',
            message: 'Try a different word.',
          );
        } else {
          content = ListView.builder(
            key: ValueKey(_favoritesOnly),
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
          Expanded(
            child: Text(
              _favoritesOnly ? 'Favorites' : 'All Audio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            count == 1 ? '1 song' : '$count songs',
            style: TextStyle(fontSize: 13, color: mutedColorOf(context)),
          ),
          PopupMenuButton<SongSort>(
            tooltip: 'Sort Audio',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (value) => setState(() => _sort = value),
            itemBuilder: (_) => [
              for (final entry in labels.entries)
                PopupMenuItem<SongSort>(
                  value: entry.key,
                  child: Text(entry.value),
                ),
            ],
          ),
          IconButton(
            tooltip: _favoritesOnly ? 'Show All Audio' : 'Show Favorites',
            isSelected: _favoritesOnly,
            icon: const Icon(Icons.star_outline),
            selectedIcon: Icon(
              Icons.star,
              color: Theme.of(context).colorScheme.secondary,
            ),
            onPressed: () {
              pageMessages.changePage();
              setState(() => _favoritesOnly = !_favoritesOnly);
            },
          ),
        ],
      ),
    );
  }

  // ===== DRAWER =====
  Widget _buildDrawer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = mutedColorOf(context);
    final border = borderColorOf(context);

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Text(
        title,
        style: TextStyle(
          color: muted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    Widget statistic(String label, int count) => Expanded(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: scheme.secondary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );

    return Drawer(
      width: MediaQuery.sizeOf(context).width.clamp(0.0, 300.0).toDouble(),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            songsNotifier,
            favoritesNotifier,
            playlistsNotifier,
          ]),
          builder: (context, _) {
            final songs = songsNotifier.value;
            final favorites = _favoriteCount;
            final playlists = playlistsNotifier.value.length;
            final albumCount = groupSongs(songs, 'album').length;
            final artistCount = groupSongs(songs, 'artist').length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                    clipBehavior: Clip.hardEdge,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,

                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Row(
                              children: [
                                const ImagePlaceholder(
                                  width: 48,
                                  height: 48,
                                  radius: 14,
                                  iconSize: 32,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Music Vault',
                                        style: TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'Your Music Library',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Close Menu',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => Navigator.pop(context),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            margin: const EdgeInsets.fromLTRB(4, 16, 4, 18),
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              border: Border.all(color: border),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                statistic('Songs', songs.length),
                                statistic('Favorites', favorites),
                                statistic('Playlists', playlists),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: border),
                          section('Library'),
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
                            count: playlists,
                          ),
                          _drawerItem(
                            context,
                            const Icon(Icons.star_outline),
                            'Favorites',
                            0,
                            count: favorites,
                            favoritesOnly: true,
                          ),
                          Divider(height: 16, color: border),
                          section('Management'),
                          ListTile(
                            leading: const Icon(Icons.refresh),
                            title: const Text('Rescan Music'),
                            onTap: () {
                              Navigator.pop(context);
                              _rescan();
                            },
                          ),
                          _drawerItem(
                            context,
                            const Icon(Icons.settings_outlined),
                            'Settings',
                            4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: border),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Music Vault · Version 1.0.0',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Designed for offline listening.',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _drawerItem(
    BuildContext context,
    Widget icon,
    String label,
    int index, {
    int? count,
    bool favoritesOnly = false,
  }) {
    final selected = _tab == index && _favoritesOnly == favoritesOnly;
    return Padding(
      key: selected ? _selectedDrawerRow : null,
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selected: selected,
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
          if (index == 0) {
            pageMessages.changePage();
            _searchController.clear();
            setState(() {
              _query = '';
              _favoritesOnly = favoritesOnly;
            });
          }
        },
      ),
    );
  }
}

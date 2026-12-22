import 'package:flutter/material.dart';
import 'package:music_vault/audio.dart';
import 'package:music_vault/storage.dart';
import 'package:music_vault/theme.dart';
import 'package:music_vault/widgets.dart';

class SettingsPage extends StatefulWidget {
  final Future<void> Function() onRescan;

  const SettingsPage({super.key, required this.onRescan});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _notificationsOn = true;

  @override
  void initState() {
    super.initState();
    _checkNotifications();
  }

  Future<void> _checkNotifications() async {
    final on = await hasNotificationPermission();
    if (mounted) setState(() => _notificationsOn = on);
  }

  // ask for the permission, or open the phone settings if it was refused
  Future<void> _allowNotifications() async {
    final granted = await requestNotificationPermission();
    if (!granted) await openSystemSettings();
    await _checkNotifications();
  }

  Widget _label(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: mutedColorOf(context),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, List<Widget> children) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColorOf(context)),
      ),
      child: Column(children: children),
    );
  }

  Widget _countTile(IconData icon, String title, int count) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Text(
        '$count',
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColorOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _label(context, 'Appearance'),
        _card(context, [
          // LIGHT / DARK
          ValueListenableBuilder<ThemeMode>(
            valueListenable: themeNotifier,
            builder: (context, mode, _) {
              return SwitchListTile(
                // Reserve the same thumb radius in both Material 3 switch states.
                thumbIcon: const WidgetStatePropertyAll(Icon(null)),
                thumbColor: const WidgetStatePropertyAll(Colors.white),
                trackOutlineColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                inactiveTrackColor: const Color(0xFF6486AB),
                activeTrackColor: Theme.of(context).colorScheme.primary,
                secondary: const Icon(Icons.dark_mode_outlined),
                title: const Text(
                  'Dark Mode',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  mode == ThemeMode.dark ? 'On' : 'Off',
                  style: TextStyle(color: muted),
                ),
                value: mode == ThemeMode.dark,
                onChanged: (_) => toggleTheme(),
              );
            },
          ),
        ]),
        _label(context, 'Playback'),
        _card(context, [
          ListTile(
            leading: Icon(
              _notificationsOn
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined,
            ),
            title: const Text(
              'Notification Controls',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              _notificationsOn
                  ? 'The playing song shows in the notification'
                  : 'Off. Tap to allow notifications',
              style: TextStyle(color: muted),
            ),
            trailing: _notificationsOn ? null : const Icon(Icons.chevron_right),
            onTap: _notificationsOn ? null : _allowNotifications,
          ),
        ]),
        _label(context, 'Library'),
        // the counts update by themselves; Rescan Music is part of this card
        ListenableBuilder(
          listenable: Listenable.merge([
            songsNotifier,
            favoritesNotifier,
            playlistsNotifier,
          ]),
          builder: (context, _) {
            final songs = songsNotifier.value;
            final favorites = songs
                .where((s) => favoritesNotifier.value.contains(s['path']))
                .length;
            return _card(context, [
              _countTile(
                Icons.library_music_outlined,
                'Songs Found',
                songs.length,
              ),
              Divider(height: 1, color: borderColorOf(context)),
              _countTile(
                Icons.queue_music,
                'Playlists',
                playlistsNotifier.value.length,
              ),
              Divider(height: 1, color: borderColorOf(context)),
              _countTile(Icons.star_outline, 'Favorites', favorites),
              Divider(height: 1, color: borderColorOf(context)),
              ListTile(
                leading: const Icon(Icons.refresh),
                title: const Text(
                  'Rescan Music',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Look for new MP3 files',
                  style: TextStyle(color: muted),
                ),
                onTap: widget.onRescan,
              ),
            ]);
          },
        ),
        _label(context, 'About'),
        _card(context, [
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text(
              'Music Vault 1.0.0',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Offline music player',
              style: TextStyle(color: muted),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showInfoDialog(context),
          ),
          Divider(height: 1, color: borderColorOf(context)),
          ListTile(
            leading: const Icon(Icons.code),
            title: const Text(
              'Developed by',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Daniel Dave M. Umali',
              style: TextStyle(color: muted),
            ),
          ),
        ]),
      ],
    );
  }
}

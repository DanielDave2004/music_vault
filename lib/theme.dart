import 'package:flutter/material.dart';
import 'package:music_vault/storage.dart';

const _blue = Color(0xFF1976D2);

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.dark);

Future<void> toggleTheme() async {
  final goingDark = themeNotifier.value != ThemeMode.dark;
  themeNotifier.value = goingDark ? ThemeMode.dark : ThemeMode.light;
  await saveIsDark(goingDark);
}

// All the colors made from the main color
class VaultColors {
  final Color background;
  final Color surface;
  final Color border;
  final Color muted; // artists, durations
  final Color text;
  final Color strong; // accent bars, stars, focus borders
  final Color soft; // text buttons, selected drawer item
  final Color selectedTint; // highlight behind the selected drawer item

  const VaultColors({
    required this.background,
    required this.surface,
    required this.border,
    required this.muted,
    required this.text,
    required this.strong,
    required this.soft,
    required this.selectedTint,
  });

  factory VaultColors.from(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const VaultColors(
        background: Color(0xFF141619),
        surface: Color(0xFF1E2126),
        border: Color(0xFF333941),
        muted: Color(0xFFABB4C0),
        text: Color(0xFFF3F5F8),
        strong: Color(0xFF80BCFF),
        soft: Color(0xFF95C8FF),
        selectedTint: Color(0xFF193453),
      );
    }

    return const VaultColors(
      background: Color(0xFFF8F9FB),
      surface: Colors.white,
      border: Color(0xFFDFE4EA),
      muted: Color(0xFF5E6876),
      text: Color(0xFF19212D),
      strong: Color(0xFF1266BB),
      soft: Color(0xFF125DAA),
      selectedTint: Color(0xFFE6F1FF),
    );
  }
}

VaultColors _colorsOf(BuildContext context) {
  final theme = Theme.of(context);
  return VaultColors.from(theme.brightness);
}

// Border color that matches the current theme
Color borderColorOf(BuildContext context) => _colorsOf(context).border;

// Softer text color (artists, durations)
Color mutedColorOf(BuildContext context) => _colorsOf(context).muted;

// Highlight color behind the selected drawer item
Color selectedTintOf(BuildContext context) => _colorsOf(context).selectedTint;

// Text / icon color of the selected drawer item
Color selectedColorOf(BuildContext context) => _colorsOf(context).soft;

// 215000 (milliseconds) -> "3:35"   /   3700000 -> "1:01:40"
String formatDuration(int ms) {
  final total = Duration(milliseconds: ms < 0 ? 0 : ms);
  final h = total.inHours;
  final m = total.inMinutes.remainder(60);
  final s = total.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
  return '$m:$s';
}

ThemeData buildTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  final VaultColors c = VaultColors.from(brightness);

  final ColorScheme scheme =
      ColorScheme.fromSeed(seedColor: _blue, brightness: brightness).copyWith(
        primary: _blue,
        onPrimary: Colors.white,
        secondary: c.strong,
        onSecondary: Colors.white,
        secondaryContainer: _blue,
        onSecondaryContainer: Colors.white,
        tertiary: c.soft,
        surface: c.surface,
        onSurface: c.text,
      );

  OutlineInputBorder fieldBorder(Color color, double width) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,

    // flat top bar that blends into the page
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: c.text,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),

    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.soft),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: _blue,
      foregroundColor: Colors.white,
      elevation: 3,
      extendedTextStyle: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 16,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.muted),
      border: fieldBorder(c.border, 1),
      enabledBorder: fieldBorder(c.border, 1),
      focusedBorder: fieldBorder(c.strong, 2),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: _blue,
      inactiveTrackColor: c.border,
      thumbColor: _blue,
      overlayColor: _blue.withValues(alpha: 0.15),
      trackHeight: 4,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.strong,
      selectionHandleColor: c.strong,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: _blue,
      elevation: 0,
      height: 68,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.fixed,
      backgroundColor: dark ? _blue : c.text,
      contentTextStyle: TextStyle(color: dark ? Colors.white : c.background),
    ),
  );
}

// Sun / moon button
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, child) {
        final isDark = mode == ThemeMode.dark;
        return IconButton(
          tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
          icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
          onPressed: toggleTheme,
        );
      },
    );
  }
}

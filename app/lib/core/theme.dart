import 'package:flutter/material.dart';

/// Identité WHITE-TEK : bleu nuit, blanc, gris clair, bleu technique.
class WtColors {
  static const navy = Color(0xFF0B1F3A);
  static const techBlue = Color(0xFF1A73E8);
  static const lightGrey = Color(0xFFF1F3F4);
  static const ok = Color(0xFF1E8E3E);
  static const warn = Color(0xFFE8710A);
  static const critical = Color(0xFFD93025);
}

ThemeData buildTheme(Brightness b, {Color seed = WtColors.navy, Color accent = WtColors.techBlue, Color? background}) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: b, primary: b == Brightness.light ? seed : null, secondary: accent);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, visualDensity: VisualDensity.standard);
  return base.copyWith(
    scaffoldBackgroundColor: b == Brightness.light ? (background ?? WtColors.lightGrey) : null,
    appBarTheme: AppBarTheme(
      backgroundColor: b == Brightness.light ? seed : scheme.surface,
      foregroundColor: b == Brightness.light ? Colors.white : scheme.onSurface,
      elevation: 0,
      centerTitle: false,
    ),
    // Onglets placés sous la barre d'application (fond bleu nuit en thème clair).
    tabBarTheme: TabBarThemeData(
      labelColor: b == Brightness.light ? Colors.white : scheme.primary,
      unselectedLabelColor: b == Brightness.light ? Colors.white70 : scheme.onSurfaceVariant,
      indicatorColor: b == Brightness.light ? Colors.white : scheme.primary,
      dividerColor: Colors.transparent,
      tabAlignment: TabAlignment.start,
    ),
    cardTheme: CardThemeData(elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: scheme.outlineVariant))),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
    // Cibles tactiles confortables (gants, terrain).
    materialTapTargetSize: MaterialTapTargetSize.padded,
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48))),
    listTileTheme: const ListTileThemeData(minVerticalPadding: 10),
  );
}

/// Palettes proposées pour l'interface (couleur principale, accent, fond clair).
const uiPrimaryPresets = [0xFF0B1F3A, 0xFF1A73E8, 0xFF0F766E, 0xFF15803D, 0xFF7C3AED, 0xFFB91C1C, 0xFFC2410C, 0xFF374151, 0xFF000000];
const uiAccentPresets = [0xFF1A73E8, 0xFF0EA5E9, 0xFF14B8A6, 0xFF22C55E, 0xFFF59E0B, 0xFFEF4444, 0xFFEC4899, 0xFF8B5CF6];
const uiBackgroundPresets = [0xFFF1F3F4, 0xFFFFFFFF, 0xFFF8FAFC, 0xFFF5F5F4, 0xFFEFF6FF, 0xFFF0FDF4];

/// Lit une couleur « #RRGGBB » ou « RRGGBB » ; null si invalide.
int? parseHexColor(String s) {
  final h = s.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(h)) return null;
  return 0xFF000000 | int.parse(h, radix: 16);
}

String hexOf(int c) => '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

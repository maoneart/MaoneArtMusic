import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppAccentTheme {
  final String id;
  final String name;
  final String subtitle;
  final Color primary;
  final Color secondary;

  const AppAccentTheme({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.primary,
    required this.secondary,
  });
}

const List<AppAccentTheme> kMaoneArtAccentThemes = [
  AppAccentTheme(
    id: 'apple_crimson',
    name: 'Apple Crimson',
    subtitle: 'Merah klasik khas MaoneArt',
    primary: Color(0xFFFA243C),
    secondary: Color(0xFFFB7185),
  ),
  AppAccentTheme(
    id: 'spotify_emerald',
    name: 'Spotify Emerald',
    subtitle: 'Hijau studio segar',
    primary: Color(0xFF1DB954),
    secondary: Color(0xFF1ED760),
  ),
  AppAccentTheme(
    id: 'nord_ocean',
    name: 'Nord Ocean',
    subtitle: 'Biru laut bersih',
    primary: Color(0xFF0EA5E9),
    secondary: Color(0xFF38BDF8),
  ),
  AppAccentTheme(
    id: 'amber_studio',
    name: 'Amber Studio',
    subtitle: 'Emas hangat analog',
    primary: Color(0xFFF59E0B),
    secondary: Color(0xFFFBBF24),
  ),
  AppAccentTheme(
    id: 'cupertino_blue',
    name: 'Cupertino Blue',
    subtitle: 'Biru sistem iOS 18',
    primary: Color(0xFF007AFF),
    secondary: Color(0xFF38BDF8),
  ),
  AppAccentTheme(
    id: 'matcha_forest',
    name: 'Matcha Forest',
    subtitle: 'Hijau zamrud tenang',
    primary: Color(0xFF10B981),
    secondary: Color(0xFF34D399),
  ),
  AppAccentTheme(
    id: 'rose_coral',
    name: 'Rose Coral',
    subtitle: 'Koral cerah modern',
    primary: Color(0xFFF43F5E),
    secondary: Color(0xFFFDA4AF),
  ),
  AppAccentTheme(
    id: 'royal_indigo',
    name: 'Royal Indigo',
    subtitle: 'Indigo malam elegan',
    primary: Color(0xFF4F46E5),
    secondary: Color(0xFF818CF8),
  ),
  AppAccentTheme(
    id: 'copper_sunset',
    name: 'Copper Sunset',
    subtitle: 'Oranye tembaga senja',
    primary: Color(0xFFEA580C),
    secondary: Color(0xFFFB923C),
  ),
  AppAccentTheme(
    id: 'teal_mint',
    name: 'Teal Mint',
    subtitle: 'Toska studio jernih',
    primary: Color(0xFF14B8A6),
    secondary: Color(0xFF2DD4BF),
  ),
  AppAccentTheme(
    id: 'burgundy_vinyl',
    name: 'Burgundy Vinyl',
    subtitle: 'Merah marun piringan hitam',
    primary: Color(0xFFBE123C),
    secondary: Color(0xFFE11D48),
  ),
  AppAccentTheme(
    id: 'slate_mono',
    name: 'Slate Mono',
    subtitle: 'Monokrom minimalis',
    primary: Color(0xFF64748B),
    secondary: Color(0xFF94A3B8),
  ),
];

class ThemeNotifier extends ChangeNotifier {
  static const String _prefKey = 'maoneart_is_dark_mode';
  static const String _accentPrefKey = 'maoneart_accent_theme_id';

  bool _isDarkMode = true;
  String _accentId = kMaoneArtAccentThemes.first.id;

  bool get isDarkMode => _isDarkMode;
  String get accentId => _accentId;

  AppAccentTheme get currentAccent => kMaoneArtAccentThemes.firstWhere(
        (t) => t.id == _accentId,
        orElse: () => kMaoneArtAccentThemes.first,
      );

  ThemeNotifier() {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      bool changed = false;
      if (prefs.containsKey(_prefKey)) {
        _isDarkMode = prefs.getBool(_prefKey) ?? true;
        changed = true;
      }
      final savedAccent = prefs.getString(_accentPrefKey);
      if (savedAccent != null && kMaoneArtAccentThemes.any((t) => t.id == savedAccent)) {
        _accentId = savedAccent;
        changed = true;
      }
      if (changed) notifyListeners();
    } catch (_) {}
  }

  Future<void> setDarkMode(bool value) async {
    if (_isDarkMode == value) return;
    _isDarkMode = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, value);
    } catch (_) {}
  }

  Future<void> setAccentTheme(String accentId) async {
    if (_accentId == accentId) return;
    if (!kMaoneArtAccentThemes.any((t) => t.id == accentId)) return;
    _accentId = accentId;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_accentPrefKey, accentId);
    } catch (_) {}
  }

  Future<void> toggleTheme() => setDarkMode(!_isDarkMode);
}

final themeProvider = ChangeNotifierProvider<ThemeNotifier>((ref) {
  return ThemeNotifier();
});

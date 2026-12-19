import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/theme_provider.dart';

class MaoneArtTheme {
  static const Color primaryCyan = Color(0xFF00F0FF);
  static const Color primaryPurple = Color(0xFF9D00FF);
  static const Color accentGreen = Color(0xFF00FF9D);
  static const Color spotifyGreen = Color(0xFF1DB954);
  static const Color spotifyGreenBright = Color(0xFF1ED760);
  static const Color iosBlue = Color(0xFF007AFF);
  static const Color iosPink = Color(0xFFFA243C);
  static const Color appleRed = Color(0xFFFA243C);

  static const Color bgDark = Color(0xFF000000);
  static const Color bgDarkGrouped = Color(0xFF1C1C1E);
  static const Color bgLight = Color(0xFFF2F2F7);
  static const Color bgLightCard = Color(0xFFFFFFFF);

  static const Color cardGlass = Color(0x1AFFFFFF);
  static const Color cardGlassBorder = Color(0x33FFFFFF);

  static bool isLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light;

  static Color textPrimary(BuildContext context) =>
      isLight(context) ? const Color(0xFF000000) : Colors.white;

  static Color textSecondary(BuildContext context) =>
      isLight(context) ? const Color(0xFF6C6C70) : Colors.white.withOpacity(0.62);

  static Color cardBg(BuildContext context) =>
      isLight(context) ? bgLightCard : bgDarkGrouped;

  static Color subtleFill(BuildContext context) =>
      isLight(context) ? const Color(0xFFE5E5EA) : Colors.white.withOpacity(0.08);

  static Color borderCol(BuildContext context) =>
      isLight(context) ? const Color(0xFFD1D1D6).withOpacity(0.7) : Colors.white.withOpacity(0.10);

  static Color accent(BuildContext context) =>
      Theme.of(context).colorScheme.primary;

  static Color accentSecondary(BuildContext context) =>
      Theme.of(context).colorScheme.secondary;

  static ThemeData buildDarkTheme(AppAccentTheme accentTheme) {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      primaryColor: accentTheme.primary,
      cardColor: bgDarkGrouped,
      dividerColor: Colors.white.withOpacity(0.10),
      colorScheme: ColorScheme.dark(
        primary: accentTheme.primary,
        secondary: accentTheme.secondary,
        surface: bgDarkGrouped,
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: Colors.white,
      ),
      useMaterial3: true,
    );
  }

  static ThemeData buildLightTheme(AppAccentTheme accentTheme) {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: bgLight,
      primaryColor: accentTheme.primary,
      cardColor: bgLightCard,
      dividerColor: const Color(0xFFC6C6C8).withOpacity(0.6),
      colorScheme: ColorScheme.light(
        primary: accentTheme.primary,
        secondary: accentTheme.secondary,
        surface: bgLightCard,
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        foregroundColor: Colors.black,
      ),
      useMaterial3: true,
    );
  }

  static final ThemeData darkTheme = buildDarkTheme(kMaoneArtAccentThemes.first);
  static final ThemeData lightTheme = buildLightTheme(kMaoneArtAccentThemes.first);
}

import 'package:flutter/material.dart';

import '../models/media.dart';

abstract final class AppTheme {
  static const Color _seed = Color(0xFF5B5BD6);

  /// The only typeface used in the app (bundled in assets/fonts/inter).
  static const String fontFamily = 'Inter';

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
    final radius = BorderRadius.circular(14);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Applies Inter to every Material text style (including buttons, tabs,
      // menus, dialogs, snack bars and text fields).
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: radius),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        border: OutlineInputBorder(borderRadius: radius),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      // No global minimum size here: a full-width default made dialog
      // buttons stretch. Primary actions opt in with [primaryButtonStyle].
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  /// Full-width, tall style for the main call to action of a screen.
  static final ButtonStyle primaryButtonStyle = FilledButton.styleFrom(
    minimumSize: const Size.fromHeight(52),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    // Button text styles are not merged with the theme, so the family must
    // be set explicitly here.
    textStyle: const TextStyle(
      fontFamily: fontFamily,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    ),
  );

  static const Color whatsappGreen = Color(0xFF25D366);

  static const List<Color> _instagramColors = [
    Color(0xFF4F5BD5),
    Color(0xFF962FBF),
    Color(0xFFD62976),
    Color(0xFFFA7E1E),
    Color(0xFFFEDA75),
  ];

  /// Instagram's logo gradient (purple top-right to yellow bottom-left).
  static const LinearGradient instagramGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: _instagramColors,
  );

  /// Placeholder gradient for tiles of each source.
  static List<Color> gradientFor(MediaSource source) => switch (source) {
        MediaSource.instagram => const [
            Color(0xFF962FBF),
            Color(0xFFD62976),
            Color(0xFFFA7E1E),
          ],
        MediaSource.whatsapp => const [Color(0xFF075E54), whatsappGreen],
      };
}

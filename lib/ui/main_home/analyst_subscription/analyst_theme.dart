import 'package:flutter/material.dart';

/// Colour and shape tokens for the analyst subscription step.
///
/// Every value here was sampled from the design mockup rather than guessed,
/// so the screens match it pixel for pixel. Regenerate with
/// `tools/build_coin_assets.py` if the mockup changes.
class AnalystTheme {
  const AnalystTheme._();

  static const String fontFamily = 'Roboto';

  /// Coin artwork lifted from the mockup; used at every size.
  static const String coinAsset = 'assets/ai_token_coin.png';

  // ------------------------------------------------------------------ brand

  /// Accent: gradient start, selected borders, icons, links.
  static const Color purple = Color(0xFF602EFA);

  /// Gradient end.
  static const Color violet = Color(0xFFB159F9);

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [purple, violet],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  // ------------------------------------------------------------------- text

  static const Color ink = Color(0xFF0F1024);
  static const Color body = Color(0xFF4B4D63);
  static const Color muted = Color(0xFF6B6D86);

  // --------------------------------------------------------------- surfaces

  static const Color border = Color(0xFFE2DFEC);

  /// Fee rows — barely tinted, with a hairline border.
  static const Color surface = Color(0xFFFBF9FE);

  /// Analyst summary card on the review screen.
  static const Color surfaceCard = Color(0xFFF4F1FD);

  /// Profile stat panel, and the hairlines that split it into three.
  static const Color surfaceStat = Color(0xFFF6F0FE);
  static const Color statDivider = Color(0xFFE6D9FB);

  /// Token balance, updated balance and validity tiles.
  static const Color surfaceStrong = Color(0xFFF4EBFC);

  /// Selected analyst card.
  static const Color selectedSurface = Color(0xFFFAF7FE);

  /// Selected AI Token pack.
  static const Color packSelectedSurface = Color(0xFFF7F1FD);

  /// Halo behind the profile portrait.
  static const Color halo = Color(0xFFF0E4FD);

  /// Intro price chip.
  static const Color chipSurface = Color(0xFFDAC0FC);
  static const Color chipText = Color(0xFF5A21C0);

  static const Color radioOutline = Color(0xFFCBC9D6);

  // ---------------------------------------------------------------- status

  static const Color success = Color(0xFF3BBE21);
  static const Color successSurface = Color(0xFFE0F7E9);
  static const Color successBorder = Color(0xFFBCE9C6);
  static const Color successText = Color(0xFF1E8E22);

  static const Color danger = Color(0xFFE23A3F);
  static const Color dangerSurface = Color(0xFFFDECEC);

  static const Color disabled = Color(0xFFB8B4C5);

  /// Confetti on the celebration screens.
  static const List<Color> confetti = [
    Color(0xFFF4C430),
    Color(0xFFFF7AC4),
    Color(0xFF4F8BF5),
    Color(0xFF4ED18A),
    Color(0xFFB159F9),
    Color(0xFFFF9B3F),
  ];

  // ----------------------------------------------------------------- shape

  static const double cardRadius = 12;
  static const double buttonRadius = 10;

  // ------------------------------------------------------------------ type

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 21,
    fontWeight: FontWeight.w600,
    color: ink,
    height: 1.2,
    letterSpacing: -0.4,
  );

  static const TextStyle screenSubtitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    height: 1.35,
    color: body,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: ink,
  );

  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    color: ink,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11.5,
    color: muted,
  );
}

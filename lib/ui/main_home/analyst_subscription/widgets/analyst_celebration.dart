import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// AI Token coin artwork, used inline in fee rows, balance tiles and pack
/// cards, and enlarged as the illustration on the top-up success screen.
class AiTokenCoin extends StatelessWidget {
  const AiTokenCoin({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AnalystTheme.coinAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Hero-sized coin stack for the "Tokens Added" screen.
class AiTokenStack extends StatelessWidget {
  const AiTokenStack({super.key, this.width = 136});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      AnalystTheme.coinAsset,
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );
  }
}

/// Round status badge (green tick) with a confetti burst behind it.
class AnalystCelebration extends StatelessWidget {
  const AnalystCelebration({
    super.key,
    this.icon = Icons.check_rounded,
    this.badgeColor = AnalystTheme.success,
    this.badgeSize = 84,
    this.illustration,
    this.badge,
  });

  final IconData icon;
  final Color badgeColor;
  final double badgeSize;
  final Widget? illustration;

  /// Replaces the green tick disc, for a screen whose subject is better shown
  /// than symbolised — the activation screen puts the analyst's portrait here.
  /// [icon], [badgeColor] and [badgeSize] are then unused.
  final Widget? badge;

  static const List<Offset> _confettiOffsets = [
    Offset(-96, -34),
    Offset(-72, 22),
    Offset(-52, -54),
    Offset(-28, 48),
    Offset(26, -56),
    Offset(48, 46),
    Offset(74, -36),
    Offset(96, 24),
    Offset(-108, 4),
    Offset(108, 2),
    Offset(60, 10),
    Offset(-62, -10),
  ];

  static const List<double> _confettiAngles = [
    0.4,
    -0.7,
    1.1,
    0.2,
    -0.4,
    0.9,
    -1.2,
    0.6,
    -0.2,
    1.3,
    -0.9,
    0.3,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: illustration == null ? 160 : 220,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ...List.generate(_confettiOffsets.length, (index) {
            return Transform.translate(
              offset: _confettiOffsets[index],
              child: Transform.rotate(
                angle: _confettiAngles[index],
                child: Container(
                  width: 7,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AnalystTheme
                        .confetti[index % AnalystTheme.confetti.length],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            );
          }),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (illustration != null) ...[
                illustration!,
                const SizedBox(height: 14),
              ],
              badge ??
                  Container(
                    width: badgeSize,
                    height: badgeSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: badgeColor,
                      boxShadow: [
                        BoxShadow(
                          color: badgeColor.withValues(alpha: 0.28),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Icon(
                      icon,
                      size: badgeSize * 0.56,
                      color: Colors.white,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

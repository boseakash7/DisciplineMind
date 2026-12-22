import 'package:flutter/material.dart';

import '../../../../common/indian_digits.dart';
import '../analyst_theme.dart';

/// Zeno AI identity row at the top of the subscriptions screen.
class ZenoAiHeader extends StatelessWidget {
  const ZenoAiHeader({super.key, this.onNotifications});

  /// Omitted when the screen has nowhere to send the user.
  final VoidCallback? onNotifications;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: AnalystTheme.primaryGradient,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(Icons.bolt_rounded, size: 23, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Zeno AI',
                style: AnalystTheme.screenTitle.copyWith(
                  fontSize: 18,
                  color: AnalystTheme.purple,
                ),
              ),
              Text(
                'Mind Control Trading (MCT)',
                style: AnalystTheme.caption.copyWith(fontSize: 11.5),
              ),
            ],
          ),
        ),
        if (onNotifications != null)
          IconButton(
            onPressed: onNotifications,
            icon: const Icon(
              Icons.notifications_none_rounded,
              size: 24,
              color: AnalystTheme.purple,
            ),
            tooltip: 'Alerts',
          ),
      ],
    );
  }
}

/// One of the two headline tiles — the MCT score and the trading mode.
class SubscriptionStatCard extends StatelessWidget {
  const SubscriptionStatCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.label,
    required this.value,
  });

  /// Score tile from the design, in its warm yellow.
  factory SubscriptionStatCard.score(num score) => SubscriptionStatCard(
    icon: Icons.star_rounded,
    iconColor: const Color(0xFFF5A623),
    iconBackground: const Color(0xFFFFF2D6),
    label: 'MCT Score',
    value: IndianDigits.of(score.round()),
  );

  factory SubscriptionStatCard.mode(String mode) => SubscriptionStatCard(
    icon: Icons.bar_chart_rounded,
    iconColor: AnalystTheme.purple,
    iconBackground: AnalystTheme.halo,
    label: 'Mode',
    value: mode,
  );

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AnalystTheme.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AnalystTheme.caption.copyWith(fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalystTheme.screenTitle.copyWith(fontSize: 16),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

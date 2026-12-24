import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// The analyst's one monthly fee, and that it does not renew by itself.
class AnalystPriceBlock extends StatelessWidget {
  const AnalystPriceBlock({
    super.key,
    required this.feeLabel,
    this.dense = false,
    this.showIcon = false,
  });

  /// e.g. "₹199 / Month".
  final String feeLabel;

  /// Tighter type and padding, for the analyst cards.
  final bool dense;

  /// Calendar icon in front of the fee, as on the profile.
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 10 : 12,
        vertical: dense ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(dense ? 8 : 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showIcon) ...[
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 18,
                  color: AnalystTheme.purple,
                ),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Text(
                  'Monthly Fee:',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AnalystTheme.fontFamily,
                    fontSize: dense ? 11.5 : 13,
                    fontWeight: FontWeight.w500,
                    color: AnalystTheme.ink,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                feeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AnalystTheme.fontFamily,
                  fontSize: dense ? 12.5 : 15,
                  fontWeight: FontWeight.w700,
                  color: AnalystTheme.purple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Pay once for 1 month. No auto-renewal.',
            style: AnalystTheme.caption.copyWith(fontSize: dense ? 11 : 12),
          ),
        ],
      ),
    );
  }
}

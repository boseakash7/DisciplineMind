import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';
import 'analyst_avatar.dart';

/// Selectable analyst row on the "Choose Your Analyst" screen.
class AnalystCard extends StatelessWidget {
  const AnalystCard({
    super.key,
    required this.analyst,
    required this.selected,
    required this.onTap,
    this.subscribed = false,
  });

  final Analyst analyst;
  final bool selected;
  final bool subscribed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: selected ? AnalystTheme.selectedSurface : Colors.white,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
              border: Border.all(
                color: selected ? AnalystTheme.purple : AnalystTheme.border,
                width: selected ? 1.4 : 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnalystAvatar.of(analyst),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        analyst.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnalystTheme.cardTitle.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (analyst.sebiRegistrationNo.isNotEmpty)
                        Text(
                          analyst.sebiRegistrationNo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AnalystTheme.caption.copyWith(fontSize: 12),
                        ),
                      Text(
                        analyst.specialization,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnalystTheme.caption.copyWith(fontSize: 12),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (analyst.startingRateLabel != null)
                            _Chip(
                              label: analyst.startingRateLabel!,
                              icon: Icons.calendar_month_rounded,
                              background: AnalystTheme.chipSurface,
                              foreground: AnalystTheme.chipText,
                            ),
                          if (subscribed)
                            const _Chip(
                              label: 'Active',
                              background: AnalystTheme.successSurface,
                              foreground: AnalystTheme.successText,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 22,
                  color: selected
                      ? AnalystTheme.purple
                      : AnalystTheme.radioOutline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Condensed analyst header used on the review and activation screens.
class AnalystSummaryCard extends StatelessWidget {
  const AnalystSummaryCard({super.key, required this.analyst});

  final Analyst analyst;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceCard,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: Row(
        children: [
          AnalystAvatar.of(analyst, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  analyst.name,
                  style: AnalystTheme.cardTitle.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  analyst.sebiBadge.isEmpty
                      ? 'SEBI Registered Research Analyst'
                      : analyst.sebiBadge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalystTheme.caption.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

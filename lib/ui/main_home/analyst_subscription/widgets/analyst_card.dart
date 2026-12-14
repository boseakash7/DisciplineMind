import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';
import 'analyst_avatar.dart';
import 'analyst_price_block.dart';

/// Analyst row on the "Choose Your Analyst" screen. Tapping it opens that
/// analyst's profile, where the subscription is taken.
class AnalystCard extends StatelessWidget {
  const AnalystCard({
    super.key,
    required this.analyst,
    required this.onTap,
    this.subscribed = false,
    this.paused = false,
    this.disabled = false,
  });

  final Analyst analyst;

  /// The user is subscribed to this analyst, so the row is highlighted.
  final bool subscribed;

  /// Subscribed, but delivery is unfollowed — called out on the row so the
  /// silence is never a mystery.
  final bool paused;

  /// No slot is left for this analyst, so the row is greyed and inert.
  final bool disabled;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
          boxShadow: [
            BoxShadow(
              color: AnalystTheme.purple.withValues(
                alpha: subscribed ? 0.14 : 0,
              ),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: subscribed
              ? AnalystTheme.selectedSurface
              : (disabled ? AnalystTheme.surface : Colors.white),
          borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
          child: InkWell(
            onTap: disabled ? null : onTap,
            borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
                border: Border.all(
                  color: subscribed ? AnalystTheme.purple : AnalystTheme.border,
                  width: subscribed ? 1.5 : 1,
                ),
              ),
              padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnalystAvatar.of(analyst, size: 52),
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
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (analyst.sebiRegistrationNo.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                analyst.sebiRegistrationNo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AnalystTheme.caption.copyWith(
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (analyst.sebiBadge.isNotEmpty)
                                  _Chip(
                                    label: analyst.sebiBadge,
                                    icon: Icons.verified_rounded,
                                    background: AnalystTheme.successSurface,
                                    foreground: AnalystTheme.successText,
                                  ),
                                if (subscribed)
                                  const _Chip(
                                    label: 'Active',
                                    background: AnalystTheme.chipSurface,
                                    foreground: AnalystTheme.chipText,
                                  ),
                                if (subscribed && paused)
                                  const _Chip(
                                    label: 'Signals Paused',
                                    icon: Icons.pause_circle_outline_rounded,
                                    background: AnalystTheme.dangerSurface,
                                    foreground: AnalystTheme.danger,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _OpenIndicator(
                        subscribed: subscribed,
                        disabled: disabled,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: AnalystTheme.border),
                  const SizedBox(height: 11),
                  Row(
                    children: [
                      Expanded(
                        child: _Fact(
                          icon: Icons.insights_rounded,
                          label: 'Segments',
                          value: analyst.specialization,
                        ),
                      ),
                      const _FactDivider(),
                      Expanded(
                        child: _Fact(
                          icon: Icons.workspace_premium_rounded,
                          label: 'Experience',
                          value: analyst.experienceLabel,
                        ),
                      ),
                    ],
                  ),
                  // Both prices, so the fee after the intro cycle is never a
                  // surprise.
                  if (analyst.introRateLabel case final intro?) ...[
                    const SizedBox(height: 11),
                    AnalystPriceBlock(
                      introLabel: intro,
                      renewalLabel: analyst.renewalRateLabel ?? intro,
                      dense: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // Greyed out rather than hidden: the analyst stays visible, it simply
    // cannot be opened while the slots are taken.
    if (!disabled) return card;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: 0.45,
      child: card,
    );
  }
}

/// The "open this analyst" chevron, in the brand purple — muted once the
/// row is locked because every slot is taken.
class _OpenIndicator extends StatelessWidget {
  const _OpenIndicator({required this.subscribed, required this.disabled});

  final bool subscribed;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: subscribed,
      enabled: !disabled,
      label: subscribed
          ? 'Subscribed analyst, open profile'
          : 'Open analyst profile',
      child: SizedBox(
        width: 24,
        height: 24,
        child: Center(
          child: Icon(
            Icons.chevron_right_rounded,
            size: 26,
            color: disabled ? AnalystTheme.disabled : AnalystTheme.purple,
          ),
        ),
      ),
    );
  }
}

/// One of the facts along the bottom of an analyst card.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: AnalystTheme.muted),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AnalystTheme.caption.copyWith(fontSize: 10.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AnalystTheme.label.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AnalystTheme.ink,
          ),
        ),
      ],
    );
  }
}

class _FactDivider extends StatelessWidget {
  const _FactDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 9),
      color: AnalystTheme.border,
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

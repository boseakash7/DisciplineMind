import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_avatar.dart';
import '../widgets/analyst_follow_button.dart';
import '../widgets/analyst_icons.dart';
import '../widgets/analyst_package_card.dart';
import '../widgets/analyst_price_block.dart';
import '../widgets/analyst_state_views.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.1 — full analyst profile with the subscribe call to action.
class AnalystProfileView extends StatelessWidget {
  const AnalystProfileView({
    super.key,
    required this.step,
    required this.analyst,
    required this.packages,
    required this.selectedPackage,
    required this.isLoading,
    required this.errorMessage,
    required this.alreadySubscribed,
    required this.onRetry,
    required this.onSelectPackage,
    required this.onSubscribe,
    required this.onBack,
    this.isFollowing = true,
    this.isFollowBusy = false,
    this.onToggleFollow,
  });

  final SetupFlowStep? step;
  final Analyst analyst;
  final List<AnalystPackage> packages;
  final AnalystPackage? selectedPackage;
  final bool isLoading;
  final String errorMessage;
  final bool alreadySubscribed;
  final VoidCallback onRetry;
  final ValueChanged<AnalystPackage> onSelectPackage;
  final VoidCallback onSubscribe;
  final VoidCallback onBack;

  /// Whether this analyst's signals are being delivered. Only read while
  /// [alreadySubscribed] — delivery starts with the subscription.
  final bool isFollowing;
  final bool isFollowBusy;

  /// Follows or unfollows this analyst. Null hides the delivery panel.
  final VoidCallback? onToggleFollow;

  @override
  Widget build(BuildContext context) {
    final canSubscribe = selectedPackage != null;

    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      title: 'Analyst Profile',
      footer: Row(
        children: [
          Expanded(
            child: AnalystSecondaryButton(label: 'Back', onTap: onBack),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnalystPrimaryButton(
              // Already paid for, so the only thing left is to move the
              // setup flow on to the next step.
              label: alreadySubscribed ? 'Next' : 'Subscribe',
              onTap: alreadySubscribed || canSubscribe ? onSubscribe : null,
            ),
          ),
        ],
      ),
      children: [
        Center(
          child: Column(
            children: [
              AnalystProfileAvatar(analyst: analyst),
              const SizedBox(height: 12),
              Text(
                analyst.name,
                textAlign: TextAlign.center,
                style: AnalystTheme.screenTitle.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (analyst.sebiBadge.isNotEmpty) ...[
                const SizedBox(height: 8),
                _SebiVerifiedBadge(label: analyst.sebiBadge),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        AnalystStatStrip(
          stats: [
            AnalystStat(
              icon: const GrowthChartIcon(size: 22),
              value: analyst.specialization,
              caption: 'Specialisation',
            ),
            AnalystStat(
              icon: const CrownIcon(size: 22),
              value: analyst.experienceLabel,
              caption: 'Experience',
            ),
            AnalystStat(
              icon: const TargetArrowIcon(size: 22),
              value: analyst.researchFocus,
              caption: 'Research Focus',
            ),
          ],
        ),
        // Once the subscription is settled, delivery is the only thing left
        // to decide — so it sits above the profile copy rather than buried
        // under the fee the user has already paid.
        if (alreadySubscribed && onToggleFollow != null) ...[
          const SizedBox(height: 18),
          AnalystFollowPanel(
            isFollowing: isFollowing,
            isBusy: isFollowBusy,
            onToggleFollow: onToggleFollow,
          ),
        ],
        const SizedBox(height: 20),
        if (isLoading)
          const AnalystLoadingView(message: 'Loading analyst profile…')
        else ...[
          if (analyst.about != null) ...[
            Text(
              'About the Analyst',
              style: AnalystTheme.screenTitle.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              analyst.about!,
              style: AnalystTheme.screenSubtitle.copyWith(height: 1.45),
            ),
            const SizedBox(height: 16),
          ],
          if (analyst.tradingStyle != null)
            AnalystDetailRow(
              icon: const TargetArrowIcon(),
              label: 'Trading Style',
              value: analyst.tradingStyle!,
            ),
          if (analyst.marketsCovered != null)
            AnalystDetailRow(
              icon: const GrowthChartIcon(),
              label: 'Markets Covered',
              value: analyst.marketsCovered!,
            ),
          if (analyst.sebiRegistrationNo.isNotEmpty)
            AnalystDetailRow(
              icon: const Icon(
                Icons.verified_user_outlined,
                size: 20,
                color: AnalystTheme.purple,
              ),
              label: 'SEBI Registration Number',
              value: analyst.sebiRegistrationNo,
            ),
          ..._packageSection(),
        ],
      ],
    );
  }

  /// A lone package reads as a fee line; several are selectable.
  List<Widget> _packageSection() {
    if (packages.isEmpty) {
      return [
        AnalystErrorView(
          message: errorMessage.isEmpty
              ? 'This analyst has no subscription package right now.'
              : errorMessage,
          onRetry: onRetry,
        ),
      ];
    }

    if (packages.length == 1) {
      final package = packages.first;
      return [
        Row(
          children: [
            const Icon(
              Icons.description_outlined,
              size: 20,
              color: AnalystTheme.purple,
            ),
            const SizedBox(width: 10),
            Text(
              'Subscription Fee',
              style: AnalystTheme.label.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        AnalystPriceBlock(
          introLabel: package.introRateLabel,
          renewalLabel: package.renewalRateLabel,
          showIcons: true,
        ),
        const SizedBox(height: 4),
      ];
    }

    return [
      const SizedBox(height: 4),
      Text(
        'Choose a Package',
        style: AnalystTheme.screenTitle.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 10),
      for (final package in packages)
        AnalystPackageCard(
          package: package,
          selected: selectedPackage?.id == package.id,
          onTap: () => onSelectPackage(package),
        ),
    ];
  }
}

class _SebiVerifiedBadge extends StatelessWidget {
  const _SebiVerifiedBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AnalystTheme.successSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AnalystTheme.successText,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(
            Icons.check_rounded,
            size: 16,
            color: AnalystTheme.success,
          ),
        ],
      ),
    );
  }
}

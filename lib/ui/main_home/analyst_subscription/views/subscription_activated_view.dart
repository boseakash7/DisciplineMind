import 'package:flutter/material.dart';

import '../../../../controller/analyst_subscription_controller.dart';
import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_celebration.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.6 — the subscription is live; the setup flow can continue.
class SubscriptionActivatedView extends StatelessWidget {
  const SubscriptionActivatedView({
    super.key,
    required this.step,
    required this.subscription,
    required this.analystName,
    required this.activeCount,
    required this.onContinue,
    required this.onAddAnother,
    required this.onBack,
    this.canAddLater = true,
  });

  final SetupFlowStep? step;
  final AnalystSubscription subscription;
  final String analystName;

  /// Active subscriptions the user now holds, out of the two allowed.
  final int activeCount;

  final VoidCallback onContinue;

  /// Null when this journey is done adding analysts — either the account
  /// limit is reached or the setup flow stops at one.
  final VoidCallback? onAddAnother;

  /// Whether the account still has room for another analyst, even though
  /// this journey will not add it.
  final bool canAddLater;

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      centerContent: true,
      footer: Column(
        children: [
          if (onAddAnother != null) ...[
            AnalystSecondaryButton(
              label: 'Add Another Analyst',
              leadingIcon: Icons.add_rounded,
              onTap: onAddAnother,
            ),
            const SizedBox(height: 10),
          ],
          AnalystPrimaryButton(label: 'Continue', onTap: onContinue),
        ],
      ),
      children: [
        const AnalystCelebration(),
        const Center(
          child: Text(
            'Subscription\nActivated!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AnalystTheme.fontFamily,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AnalystTheme.ink,
              height: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: AnalystTheme.screenSubtitle,
              children: [
                const TextSpan(text: 'You are now subscribed to\n'),
                TextSpan(
                  text: analystName,
                  style: AnalystTheme.screenSubtitle.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AnalystTheme.ink,
                  ),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        SubscriptionHighlightTile(
          icon: Icons.calendar_month_rounded,
          label: 'Valid Till',
          value: subscription.validTillLabel,
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(
            '$activeCount of '
            '${AnalystSubscriptionController.maxActiveSubscriptions} '
            'analysts selected',
            style: AnalystTheme.caption.copyWith(fontSize: 12.5),
          ),
        ),
        // Says where the unused slot lives, so the missing "Add Another
        // Analyst" button does not read as a dead end.
        if (onAddAnother == null && canAddLater) ...[
          const SizedBox(height: 8),
          Center(
            child: Text(
              'You can add another analyst any time from '
              'My Analyst Subscriptions.',
              textAlign: TextAlign.center,
              style: AnalystTheme.caption.copyWith(fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ],
    );
  }
}

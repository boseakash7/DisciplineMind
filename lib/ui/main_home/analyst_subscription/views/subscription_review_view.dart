import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_card.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.2 — the charge breakdown the user confirms before the
/// subscription is activated.
///
/// Reached from the analyst profile, which is where the package was chosen.
class SubscriptionReviewView extends StatelessWidget {
  const SubscriptionReviewView({
    super.key,
    required this.step,
    required this.analyst,
    required this.package,
    required this.tokenBalance,
    required this.hasEnoughTokens,
    required this.isProcessing,
    required this.onPurchaseTokens,
    required this.onConfirm,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final Analyst analyst;
  final AnalystPackage package;
  final int tokenBalance;
  final bool hasEnoughTokens;
  final bool isProcessing;
  final VoidCallback onPurchaseTokens;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final period = package.periodLabel;

    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      title: 'Review Subscription',
      subtitle: 'Confirm your subscription details',
      footer: AnalystPrimaryButton(
        label: hasEnoughTokens
            ? 'Confirm Subscription'
            : 'Pay Advisory Fee ${package.priceLabel}',
        icon: Icons.lock_rounded,
        isBusy: isProcessing,
        onTap: onConfirm,
      ),
      children: [
        AnalystSummaryCard(analyst: analyst),
        const SizedBox(height: 12),
        SubscriptionFeeTile(
          icon: Icons.description_outlined,
          title: 'Advisory Fee\n(Research Analyst)',
          note: period.isEmpty ? '(${package.name})' : '($period)',
          amount: package.priceLabel,
          // The intro rate is what is charged today; say what follows it.
          footnote:
              'Intro price for the first cycle · '
              'Next month onwards ${package.renewalRateLabel}',
        ),
        SubscriptionFeeTile(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Zeno AI Platform Fee',
          note: '(In AI Tokens)',
          amount: package.tokensLabel,
          amountSuffix: 'AI Tokens',
        ),
        const SizedBox(height: 2),
        TokenBalanceTile(balance: tokenBalance, sufficient: hasEnoughTokens),
        if (!hasEnoughTokens) ...[
          const SizedBox(height: 4),
          Center(
            child: AnalystLinkButton(
              label: 'Purchase AI Tokens',
              onTap: onPurchaseTokens,
            ),
          ),
        ],
      ],
    );
  }
}

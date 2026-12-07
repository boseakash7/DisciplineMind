import 'package:flutter/material.dart';

import '../../../../common/indian_digits.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_celebration.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.4 — confirmation that the purchased tokens reached the wallet.
class AiTokenCreditedView extends StatelessWidget {
  const AiTokenCreditedView({
    super.key,
    required this.step,
    required this.creditedTokens,
    required this.tokenBalance,
    required this.onContinue,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final int creditedTokens;
  final int tokenBalance;
  final VoidCallback onContinue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      centerContent: true,
      footer: AnalystPrimaryButton(
        label: 'Back to Subscription',
        onTap: onContinue,
      ),
      children: [
        const AnalystCelebration(illustration: AiTokenStack(), badgeSize: 64),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Tokens Added\nSuccessfully!',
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
        const SizedBox(height: 8),
        Center(
          child: Text(
            '${IndianDigits.of(creditedTokens)} AI Tokens were added to '
            'your wallet.',
            textAlign: TextAlign.center,
            style: AnalystTheme.screenSubtitle,
          ),
        ),
        const SizedBox(height: 20),
        SubscriptionHighlightTile(
          icon: Icons.account_balance_wallet_outlined,
          label: 'Updated Token Balance',
          value: '${IndianDigits.of(tokenBalance)} AI Tokens',
        ),
      ],
    );
  }
}

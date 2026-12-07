import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../widgets/ai_token_pack_card.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.3 — AI Token packs, opened when the wallet cannot cover the
/// Zeno AI platform fee.
class AiTokenStoreView extends StatelessWidget {
  const AiTokenStoreView({
    super.key,
    required this.step,
    required this.packs,
    required this.selectedPack,
    required this.tokenBalance,
    required this.isProcessing,
    required this.onSelect,
    required this.onPay,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final List<AiTokenPack> packs;
  final AiTokenPack? selectedPack;
  final int tokenBalance;
  final bool isProcessing;
  final ValueChanged<AiTokenPack> onSelect;
  final VoidCallback onPay;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final pack = selectedPack;

    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      title: 'Buy AI Tokens',
      subtitle: 'Add AI Tokens to your wallet for the Zeno AI Platform Fee.',
      footer: AnalystPrimaryButton(
        label: pack == null ? 'Select a Pack' : 'Pay ${pack.priceLabel}',
        isBusy: isProcessing,
        onTap: pack == null ? null : onPay,
      ),
      children: [
        for (final item in packs)
          AiTokenPackCard(
            pack: item,
            selected: selectedPack?.id == item.id,
            onTap: () => onSelect(item),
          ),
        const SizedBox(height: 6),
        TokenBalanceTile(balance: tokenBalance, title: 'Current Balance'),
      ],
    );
  }
}

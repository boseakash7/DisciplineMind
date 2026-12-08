import 'package:flutter/material.dart';

import '../../../../common/indian_digits.dart';
import '../analyst_theme.dart';
import 'analyst_action_buttons.dart';

/// Blocks the subscription when the wallet cannot cover the Zeno AI platform
/// fee, and offers the top-up as the way forward.
///
/// Resolves to true when the user chooses to purchase tokens.
class InsufficientTokensDialog extends StatelessWidget {
  const InsufficientTokensDialog({
    super.key,
    required this.balance,
    required this.requiredTokens,
  });

  final int balance;
  final int requiredTokens;

  static Future<bool> show(
    BuildContext context, {
    required int balance,
    required int requiredTokens,
  }) async {
    final purchase = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => InsufficientTokensDialog(
        balance: balance,
        requiredTokens: requiredTokens,
      ),
    );
    return purchase ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: () => Navigator.of(context).pop(false),
                borderRadius: BorderRadius.circular(20),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AnalystTheme.muted,
                  ),
                ),
              ),
            ),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                border: Border.all(color: AnalystTheme.danger, width: 2.4),
              ),
              child: const Icon(
                Icons.priority_high_rounded,
                size: 32,
                color: AnalystTheme.danger,
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Insufficient AI Tokens',
              style: TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AnalystTheme.ink,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              'You have only ${IndianDigits.of(balance)} AI Tokens, but '
              '${IndianDigits.of(requiredTokens)} AI Tokens are required as '
              'the Zeno AI Platform Fee.',
              textAlign: TextAlign.center,
              style: AnalystTheme.screenSubtitle.copyWith(height: 1.45),
            ),
            const SizedBox(height: 8),
            // The wallet is the AI Credits balance, so say where the top-up
            // lands before the checkout opens under that name.
            Text(
              'AI Tokens are your AI Credits — the next screen tops up the '
              'same wallet.',
              textAlign: TextAlign.center,
              style: AnalystTheme.caption.copyWith(height: 1.4),
            ),
            const SizedBox(height: 18),
            AnalystPrimaryButton(
              label: 'Purchase AI Tokens',
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 10),
            AnalystSecondaryButton(
              label: 'Cancel',
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../common/indian_digits.dart';
import '../analyst_theme.dart';
import 'analyst_celebration.dart';

/// One charge in the subscription breakdown: the advisory fee in rupees or
/// the Zeno AI platform fee in AI Tokens.
class SubscriptionFeeTile extends StatelessWidget {
  const SubscriptionFeeTile({
    super.key,
    required this.icon,
    required this.title,
    required this.amount,
    this.note,
    this.amountSuffix,
    this.footnote,
  });

  final IconData icon;
  final String title;
  final String? note;

  /// Primary amount, e.g. "₹199" or "500".
  final String amount;

  /// Unit printed under the amount, e.g. "AI Tokens".
  final String? amountSuffix;

  /// Line across the bottom of the tile, e.g. what the renewal costs.
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      decoration: BoxDecoration(
        color: AnalystTheme.surface,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
        border: Border.all(color: AnalystTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _body(),
          if (footnote != null) ...[
            const SizedBox(height: 9),
            Divider(height: 1, color: AnalystTheme.border),
            const SizedBox(height: 8),
            Text(
              footnote!,
              style: AnalystTheme.caption.copyWith(fontSize: 11.5, height: 1.3),
            ),
          ],
        ],
      ),
    );
  }

  Widget _body() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 26, color: AnalystTheme.purple),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AnalystTheme.label.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(
                  note!,
                  style: AnalystTheme.caption.copyWith(fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              amount,
              style: const TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AnalystTheme.ink,
              ),
            ),
            if (amountSuffix != null)
              Text(
                amountSuffix!,
                style: AnalystTheme.caption.copyWith(
                  fontSize: 11,
                  color: AnalystTheme.purple,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Wallet balance, badged once it covers the platform fee.
class TokenBalanceTile extends StatelessWidget {
  const TokenBalanceTile({
    super.key,
    required this.balance,
    this.title = 'Your Token Balance',
    this.sufficient = false,
  });

  final int balance;
  final String title;
  final bool sufficient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStrong,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: Row(
        children: [
          const AiTokenCoin(size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AnalystTheme.caption.copyWith(fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  '${IndianDigits.of(balance)} AI Tokens',
                  style: const TextStyle(
                    fontFamily: AnalystTheme.fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AnalystTheme.purple,
                  ),
                ),
              ],
            ),
          ),
          if (sufficient) const SufficientBadge(),
        ],
      ),
    );
  }
}

/// Green "Sufficient" badge shown once the wallet covers the platform fee.
class SufficientBadge extends StatelessWidget {
  const SufficientBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AnalystTheme.successSurface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 15,
            color: AnalystTheme.success,
          ),
          SizedBox(width: 5),
          Text(
            'Sufficient',
            style: TextStyle(
              fontFamily: AnalystTheme.fontFamily,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AnalystTheme.successText,
            ),
          ),
        ],
      ),
    );
  }
}

/// Highlighted fact tile, e.g. the updated balance or the validity date.
class SubscriptionHighlightTile extends StatelessWidget {
  const SubscriptionHighlightTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.leading,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStrong,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: Row(
        children: [
          leading ?? Icon(icon, size: 28, color: AnalystTheme.purple),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AnalystTheme.caption.copyWith(fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: AnalystTheme.fontFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AnalystTheme.purple,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + label + value row used in the analyst profile details.
class AnalystDetailRow extends StatelessWidget {
  const AnalystDetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final Widget icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 22, child: Center(child: icon)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AnalystTheme.label.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: AnalystTheme.caption.copyWith(
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One stat shown under the analyst's name.
class AnalystStat {
  const AnalystStat({
    required this.icon,
    required this.value,
    required this.caption,
  });

  final Widget icon;
  final String value;
  final String caption;
}

/// The analyst's headline stats, as one panel split by hairline dividers.
class AnalystStatStrip extends StatelessWidget {
  const AnalystStatStrip({super.key, required this.stats});

  final List<AnalystStat> stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final stat in stats) ...[
              if (stat != stats.first)
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  indent: 14,
                  endIndent: 14,
                  color: AnalystTheme.statDivider,
                ),
              Expanded(child: _StatCell(stat: stat)),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.stat});

  final AnalystStat stat;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
      child: Column(
        children: [
          stat.icon,
          const SizedBox(height: 8),
          Text(
            stat.value,
            textAlign: TextAlign.center,
            style: AnalystTheme.label.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            stat.caption,
            textAlign: TextAlign.center,
            style: AnalystTheme.caption.copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';
import 'analyst_celebration.dart';

/// Selectable AI Token bundle on the token store screen.
class AiTokenPackCard extends StatelessWidget {
  const AiTokenPackCard({
    super.key,
    required this.pack,
    required this.selected,
    required this.onTap,
  });

  final AiTokenPack pack;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bonus = pack.bonusLabel;

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: selected ? AnalystTheme.packSelectedSurface : Colors.white,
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
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
            child: Row(
              children: [
                const AiTokenCoin(size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pack.tokensLabel,
                        style: AnalystTheme.cardTitle.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (bonus != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          bonus,
                          style: AnalystTheme.caption.copyWith(fontSize: 12),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  pack.priceLabel,
                  style: TextStyle(
                    fontFamily: AnalystTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: selected ? AnalystTheme.purple : AnalystTheme.ink,
                  ),
                ),
                const SizedBox(width: 10),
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

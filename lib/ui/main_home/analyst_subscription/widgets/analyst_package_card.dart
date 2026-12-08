import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';

/// Selectable subscription package, shown when an analyst offers more
/// than one.
class AnalystPackageCard extends StatelessWidget {
  const AnalystPackageCard({
    super.key,
    required this.package,
    required this.selected,
    required this.onTap,
  });

  final AnalystPackage package;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 21,
                  color: selected
                      ? AnalystTheme.purple
                      : AnalystTheme.radioOutline,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        package.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnalystTheme.cardTitle,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${package.periodLabel} · '
                        '${package.tokensLabel} AI Tokens',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnalystTheme.caption.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      package.priceLabel,
                      style: TextStyle(
                        fontFamily: AnalystTheme.fontFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? AnalystTheme.purple
                            : AnalystTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // What the cycles after the intro one cost.
                    Text(
                      'then ${package.renewalPriceLabel}',
                      style: AnalystTheme.caption.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

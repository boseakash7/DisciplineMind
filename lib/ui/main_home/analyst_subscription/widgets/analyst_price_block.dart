import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// The two prices every analyst surface quotes: the introductory rate the
/// first cycle is billed at, and the rate from the next one on.
///
/// Both read the same until the API reports a separate renewal price, which
/// is deliberate — the rows are what the user is promised, so they are shown
/// even while the amounts match.
class AnalystPriceBlock extends StatelessWidget {
  const AnalystPriceBlock({
    super.key,
    required this.introLabel,
    required this.renewalLabel,
    this.dense = false,
    this.showIcons = false,
  });

  /// e.g. "₹199 / Month".
  final String introLabel;
  final String renewalLabel;

  /// Tighter type and padding, for the analyst cards.
  final bool dense;

  /// Calendar icons in front of each row, as on the profile.
  final bool showIcons;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 10 : 12,
        vertical: dense ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(dense ? 8 : 10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PriceRow(
            caption: 'Intro:',
            value: introLabel,
            dense: dense,
            showIcon: showIcons,
            emphasised: true,
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: dense ? 5 : 7),
            child: Divider(
              height: 1,
              thickness: 1,
              color: AnalystTheme.statDivider,
            ),
          ),
          _PriceRow(
            caption: 'Next Month Onwards:',
            value: renewalLabel,
            dense: dense,
            showIcon: showIcons,
            emphasised: false,
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.caption,
    required this.value,
    required this.dense,
    required this.showIcon,
    required this.emphasised,
  });

  final String caption;
  final String value;
  final bool dense;
  final bool showIcon;

  /// The intro rate is what the user pays today, so it carries the weight.
  final bool emphasised;

  @override
  Widget build(BuildContext context) {
    final captionSize = dense ? 11.5 : 13.0;
    final valueSize = dense ? 12.5 : 15.0;

    return Row(
      children: [
        if (showIcon) ...[
          Icon(
            Icons.calendar_month_rounded,
            size: dense ? 15 : 18,
            color: emphasised ? AnalystTheme.purple : AnalystTheme.muted,
          ),
          SizedBox(width: dense ? 7 : 10),
        ],
        Flexible(
          child: Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AnalystTheme.fontFamily,
              fontSize: captionSize,
              fontWeight: FontWeight.w500,
              color: emphasised ? AnalystTheme.ink : AnalystTheme.body,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AnalystTheme.fontFamily,
            fontSize: valueSize,
            fontWeight: FontWeight.w700,
            color: AnalystTheme.purple,
          ),
        ),
      ],
    );
  }
}

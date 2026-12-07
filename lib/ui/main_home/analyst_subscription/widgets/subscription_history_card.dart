import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';
import 'analyst_avatar.dart';

/// One subscription in the history: the analyst, how long it runs and
/// whether it is still the active one.
class SubscriptionHistoryCard extends StatelessWidget {
  const SubscriptionHistoryCard({
    super.key,
    required this.subscription,
    this.analyst,
  });

  final AnalystSubscription subscription;

  /// From the analyst directory, when it loaded — adds the portrait and the
  /// SEBI badge the history payload does not carry.
  final Analyst? analyst;

  String get _name =>
      analyst?.name ?? subscription.analystName ?? 'Your analyst';

  @override
  Widget build(BuildContext context) {
    final active = subscription.isActive;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: active ? AnalystTheme.surfaceCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active ? AnalystTheme.halo : AnalystTheme.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnalystAvatar(name: _name, imageUrl: analyst?.profileImage, size: 56),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalystTheme.screenTitle.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  _subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalystTheme.caption.copyWith(fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                Text(
                  'Valid Till: ${subscription.validTillLabel}',
                  style: AnalystTheme.label.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _StatusPill(active: active),
        ],
      ),
    );
  }

  /// SEBI line from the design, falling back to what the package was.
  String get _subtitle {
    final sebi = analyst?.sebiRegistrationNo ?? '';
    if (sebi.isNotEmpty) return sebi;
    return subscription.packageName ?? subscription.priceLabel;
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: active ? AnalystTheme.successSurface : AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        active ? 'Active' : 'Expired',
        style: TextStyle(
          fontFamily: AnalystTheme.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: active ? AnalystTheme.successText : AnalystTheme.muted,
        ),
      ),
    );
  }
}

/// Dashed call to action that starts another subscription.
class AddAnalystButton extends StatelessWidget {
  const AddAnalystButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: CustomPaint(
        // In front of the fill, so the dashes stay visible.
        foregroundPainter: const _DashedBorderPainter(
          color: AnalystTheme.purple,
          radius: 16,
        ),
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AnalystTheme.surfaceStat,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 20, color: AnalystTheme.purple),
              SizedBox(width: 8),
              Text(
                'Add Another Analyst',
                style: TextStyle(
                  fontFamily: AnalystTheme.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AnalystTheme.purple,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(0.75),
      );

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    const dash = 7.0;
    const gap = 5.0;
    for (final metric in outline.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        final end = (start + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(start, end), paint);
        start = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

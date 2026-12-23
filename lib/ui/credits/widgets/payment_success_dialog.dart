import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../common/credits_colors.dart';
import '../../../controller/credits_controller.dart';
import '../../widgets/app_motion.dart';

Future<void> showPaymentSuccessDialog({
  required BuildContext context,
  required PurchaseResult result,
}) {
  return showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x990F1024),
    builder: (_) => PaymentSuccessDialog(result: result),
  );
}

class PaymentSuccessDialog extends StatelessWidget {
  const PaymentSuccessDialog({super.key, required this.result});

  final PurchaseResult result;

  String get _paid {
    final paise = result.amountPaidPaise ?? result.amountPaid * 100;
    final rupees = CreditsController.formatCreditsPlain(paise ~/ 100);
    final fraction = paise % 100;
    return fraction == 0
        ? '\u20B9$rupees'
        : '\u20B9$rupees.${fraction.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final added = CreditsController.formatCreditsPlain(result.creditsAdded);
    final next = CreditsController.formatCreditsPlain(result.newBalance);
    final duration = AppMotion.duration(
      context,
      const Duration(milliseconds: 1350),
    );

    return Dialog(
      backgroundColor: Colors.white,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 390),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: SingleChildScrollView(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFDDF9F0), Colors.white],
              stops: [0, .46],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: duration,
                  builder: (_, progress, _) => CustomPaint(
                    size: const Size.fromHeight(134),
                    painter: _SuccessSeal(progress),
                  ),
                ),
                const Text(
                  'Payment successful',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFF047456),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: duration,
                  curve: const Interval(.14, .54, curve: Curves.easeOutCubic),
                  builder: (_, t, child) => Transform.translate(
                    offset: Offset(0, 10 * (1 - t)),
                    child: Opacity(opacity: t, child: child),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/ai_token_coin.png',
                          width: 40,
                          height: 36,
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 9),
                        Text(
                          '+$added AI Credits',
                          semanticsLabel: '$added AI Credits added',
                          style: const TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.8,
                            color: CreditsColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: CreditsColors.scaffoldBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _ReceiptLine('Amount paid', Text(_paid)),
                        const Divider(height: 28, color: CreditsColors.border),
                        _ReceiptLine(
                          'Balance',
                          TweenAnimationBuilder<int>(
                            tween: IntTween(
                              begin: result.previousBalance,
                              end: result.newBalance,
                            ),
                            duration: duration,
                            curve: const Interval(
                              .46,
                              .96,
                              curve: Curves.easeOutCubic,
                            ),
                            builder: (_, balance, _) => Text(
                              '${CreditsController.formatCreditsPlain(balance)} Credits',
                              semanticsLabel: '$next Credits',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    backgroundColor: CreditsColors.purple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine(this.label, this.value);
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xFF545769), fontSize: 14),
          ),
          DefaultTextStyle.merge(
            style: const TextStyle(
              color: CreditsColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
            child: value,
          ),
        ],
      ),
    );
  }
}

/// Draw the ring, fill it, then trace the check in one continuous stroke.
class _SuccessSeal extends CustomPainter {
  const _SuccessSeal(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.translate(center.dx, center.dy);
    final ring = const Interval(
      0,
      .32,
      curve: Curves.easeOutCubic,
    ).transform(progress);
    final fill = const Interval(
      .16,
      .42,
      curve: Curves.easeOutBack,
    ).transform(progress);
    final tick = const Interval(
      .25,
      .51,
      curve: Curves.easeInOut,
    ).transform(progress);
    final burst = const Interval(.41, 1).transform(progress);
    final paint = Paint()..color = const Color(0xFFD0F6E9);
    canvas.drawCircle(Offset.zero, 47, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = const Color(0xFF0CB882);
    const disc = Rect.fromLTWH(-38, -38, 76, 76);
    canvas.drawArc(disc, -math.pi / 2, math.pi * 2 * ring, false, paint);
    paint
      ..style = PaintingStyle.fill
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF18C995), Color(0xFF00865D)],
      ).createShader(disc);
    canvas.drawCircle(Offset.zero, 40 * fill, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..color = Colors.white
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 6;
    if (tick == 0) return;
    final path = Path()
      ..moveTo(-17, 0)
      ..lineTo(-5, 12)
      ..lineTo(18, -12);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, tick * metric.length), paint);

    if (burst == 0 || burst == 1) return;
    final spread = Curves.easeOutCubic.transform(burst);
    const colors = [Color(0xFF10B981), Color(0xFF9672FF), Color(0xFFF5AB24)];
    for (var i = 0; i < 12; i++) {
      final angle = (i + .5) * math.pi / 6;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final start = direction * 43;
      final end = Offset(
        direction.dx * math.min(112.0, center.dx - 6),
        direction.dy * 62,
      );
      final point = Offset.lerp(start, end, spread)!;
      paint
        ..color = colors[i % colors.length].withValues(alpha: 1 - burst * burst)
        ..strokeWidth = 3;
      canvas.drawLine(point, point + direction * (i.isEven ? 7 : 2), paint);
    }
  }

  @override
  bool shouldRepaint(_SuccessSeal oldDelegate) =>
      progress != oldDelegate.progress;
}

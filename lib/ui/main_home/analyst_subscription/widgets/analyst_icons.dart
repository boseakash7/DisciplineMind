import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// Glyphs from the analyst design that Material Icons has no match for.
/// All three are drawn on a 24x24 grid and scale with `size`.

/// Rising bars with a growth arrow — specialisation and markets covered.
class GrowthChartIcon extends StatelessWidget {
  const GrowthChartIcon({
    super.key,
    this.size = 20,
    this.color = AnalystTheme.purple,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, painter: _GrowthChartPainter(color));
}

/// Crown — years of experience.
class CrownIcon extends StatelessWidget {
  const CrownIcon({
    super.key,
    this.size = 20,
    this.color = AnalystTheme.purple,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, painter: _CrownPainter(color));
}

/// Arrow in a bullseye — research focus and trading style.
class TargetArrowIcon extends StatelessWidget {
  const TargetArrowIcon({
    super.key,
    this.size = 20,
    this.color = AnalystTheme.purple,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, painter: _TargetArrowPainter(color));
}

class _Glyph extends StatelessWidget {
  const _Glyph({required this.size, required this.painter});

  final double size;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: painter),
    );
  }
}

/// Scales the 24x24 design grid onto the painted box.
void _withGrid(Canvas canvas, Size size, void Function(Canvas) draw) {
  canvas.save();
  canvas.scale(size.width / 24, size.height / 24);
  draw(canvas);
  canvas.restore();
}

class _GrowthChartPainter extends CustomPainter {
  const _GrowthChartPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _withGrid(canvas, size, (canvas) {
      final bars = Paint()..color = color;
      const tops = [14.0, 10.0, 6.0];
      for (var i = 0; i < tops.length; i++) {
        final left = 2.5 + i * 5.8;
        canvas.drawRRect(
          RRect.fromLTRBR(
            left,
            tops[i],
            left + 4.2,
            21.5,
            const Radius.circular(1.2),
          ),
          bars,
        );
      }

      final arrow = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas
        ..drawLine(const Offset(2.8, 11.5), const Offset(20, 2.6), arrow)
        ..drawPath(
          Path()
            ..moveTo(14.8, 2.1)
            ..lineTo(20.6, 2.3)
            ..lineTo(20.2, 8.1),
          arrow,
        );
    });
  }

  @override
  bool shouldRepaint(_GrowthChartPainter old) => old.color != color;
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _withGrid(canvas, size, (canvas) {
      final path = Path()
        ..moveTo(2.2, 6.6)
        ..lineTo(7.6, 12.6)
        ..lineTo(12, 4.2)
        ..lineTo(16.4, 12.6)
        ..lineTo(21.8, 6.6)
        ..lineTo(19.8, 19.8)
        ..lineTo(4.2, 19.8)
        ..close();

      // Stroking the same path with round joins softens the points the way
      // the design does.
      canvas
        ..drawPath(path, Paint()..color = color)
        ..drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8
            ..strokeJoin = StrokeJoin.round,
        );
    });
  }

  @override
  bool shouldRepaint(_CrownPainter old) => old.color != color;
}

class _TargetArrowPainter extends CustomPainter {
  const _TargetArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _withGrid(canvas, size, (canvas) {
      const centre = Offset(10.6, 13.4);
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final arrow = Path()
        ..moveTo(21.4, 2.6)
        ..lineTo(centre.dx, centre.dy);

      // The rings open up where the arrow passes through them.
      canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
      canvas
        ..drawCircle(centre, 8.2, stroke)
        ..drawCircle(centre, 4, stroke)
        ..drawPath(
          arrow,
          Paint()
            ..blendMode = BlendMode.clear
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5.4,
        )
        ..drawPath(arrow, stroke)
        ..drawPath(
          Path()
            ..moveTo(16.6, 2.4)
            ..lineTo(21.6, 2.4)
            ..lineTo(21.6, 7.4),
          stroke,
        )
        ..drawCircle(centre, 1.5, Paint()..color = color)
        ..restore();
    });
  }

  @override
  bool shouldRepaint(_TargetArrowPainter old) => old.color != color;
}

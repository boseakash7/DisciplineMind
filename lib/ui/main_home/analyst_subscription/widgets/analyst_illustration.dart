import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// Decorative profile or document artwork, drawn with the app's own palette.
class AnalystIllustration extends StatelessWidget {
  const AnalystIllustration.search({super.key}) : search = true;
  const AnalystIllustration.terms({super.key}) : search = false;

  final bool search;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      child: SizedBox(
        width: 200,
        height: 132,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 128,
              height: 128,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0xFFE0D4FF), Color(0xFFF9F7FF)],
                ),
              ),
            ),
            const Positioned(
              top: 24,
              left: 27,
              child: Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFFAC91FF),
                size: 18,
              ),
            ),
            const Positioned(
              right: 28,
              bottom: 38,
              child: Icon(
                Icons.star_rounded,
                color: Color(0xFFC2ADFF),
                size: 12,
              ),
            ),
            const Positioned(
              top: 20,
              right: 45,
              child: Icon(Icons.circle, color: Color(0xFFD7BEFF), size: 6),
            ),
            const Positioned(
              bottom: 26,
              left: 42,
              child: Icon(Icons.circle, color: Color(0xFFBA9AFE), size: 6),
            ),
            Transform.rotate(
              angle: -.19,
              child: Container(
                width: search ? 92 : 69,
                height: search ? 66 : 85,
                decoration: BoxDecoration(
                  color: const Color(0xFFCAB7FF),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            Transform.rotate(
              angle: .09,
              child: Container(
                width: search ? 94 : 70,
                height: search ? 66 : 86,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFB599FF)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x215327BC),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    if (search) ...[
                      const CircleAvatar(
                        radius: 15,
                        backgroundColor: AnalystTheme.surfaceStat,
                        child: Icon(
                          Icons.person_rounded,
                          size: 24,
                          color: AnalystTheme.purple,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _line(.66, AnalystTheme.purple),
                          _line(1),
                          _line(.78),
                          if (!search) ...[_line(1), _line(.65)],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: search ? 40 : 48,
              bottom: 12,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFA975FF), Color(0xFF5023E6)],
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x32602EFA),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  search ? Icons.search_rounded : Icons.verified_user_outlined,
                  size: 26,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _line(double fraction, [Color color = const Color(0xFFE1D8FA)]) =>
      FractionallySizedBox(
        widthFactor: fraction,
        child: Container(
          height: 4,
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
}

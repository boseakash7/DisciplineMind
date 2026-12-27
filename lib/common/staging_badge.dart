import 'package:flutter/material.dart';

import '../services/api/api_config.dart';

/// Marks every screen of a build that talks to the staging API. It sits in the
/// status bar strip and ignores touches, so it never gets in the way.
class StagingBadge extends StatelessWidget {
  const StagingBadge({super.key, required this.child, this.visible});

  final Widget child;

  /// Overrides [ApiConfig.isStaging]; used by tests.
  final bool? visible;

  static const double _height = 16;

  @override
  Widget build(BuildContext context) {
    if (!(visible ?? ApiConfig.isStaging)) return child;

    final statusBar = MediaQuery.viewPaddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          top: statusBar > _height ? (statusBar - _height) / 2 : 2,
          left: 0,
          right: 0,
          child: ExcludeSemantics(
            child: IgnorePointer(
              // Right of the centre, clear of the camera, clock and icons.
              child: Align(
                alignment: const Alignment(0.38, 0),
                child: Container(
                  height: _height,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(maxWidth: 64),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3D6),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFF2C46D),
                      width: 0.8,
                    ),
                  ),
                  child: const Text(
                    'STAGING',
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: Color(0xFF9A5B00),
                      fontFamily: 'Roboto',
                      fontSize: 9,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

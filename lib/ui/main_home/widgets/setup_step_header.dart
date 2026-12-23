import 'package:flutter/material.dart';

/// Position inside the trading process setup flow.
///
/// A step may expand into sub-steps (4.1 … 4.6); those advance the progress
/// bar by a fraction of the parent step.
@immutable
class SetupFlowStep {
  const SetupFlowStep(
    this.index, {
    this.subStep = 0,
    this.subStepCount = 0,
    this.total = totalSteps,
  });

  /// Steps the full setup flow can show. The flow may hide some of them, so
  /// the count the user actually sees comes in through [total].
  static const int totalSteps = 8;

  final int index;
  final int subStep;
  final int subStepCount;

  /// Steps actually shown to the user, hidden ones excluded.
  final int total;

  String get label =>
      subStep == 0 ? 'Step $index of $total' : 'Step $index.$subStep of $total';

  double get progress {
    final fraction = subStep == 0 || subStepCount == 0
        ? 0.0
        : subStep / (subStepCount + 1);
    return ((index + fraction) / total).clamp(0.0, 1.0);
  }
}

/// Back arrow, "Step x of y" label and progress bar shared by every screen
/// of the setup flow.
class SetupStepHeader extends StatelessWidget {
  const SetupStepHeader({
    super.key,
    required this.step,
    required this.onBack,
    this.accent = const Color(0xFF4A22F4),
    this.fontFamily,
    this.titleStyle,
  });

  final SetupFlowStep step;
  final VoidCallback? onBack;
  final Color accent;
  final String? fontFamily;
  final TextStyle? titleStyle;

  static const Color _ink = Color(0xFF10122D);
  static const Color _track = Color(0xFFE4E2EB);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            SizedBox(
              width: 30,
              height: 30,
              child: onBack == null
                  ? null
                  : IconButton(
                      padding: EdgeInsets.zero,
                      onPressed: onBack,
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 17,
                        color: _ink,
                      ),
                    ),
            ),
            Expanded(
              child: Text(
                step.label,
                textAlign: TextAlign.center,
                style:
                    titleStyle ??
                    TextStyle(
                      fontFamily: fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
              ),
            ),
            const SizedBox(width: 30),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: step.progress,
            minHeight: 5,
            backgroundColor: _track,
            valueColor: AlwaysStoppedAnimation<Color>(accent),
          ),
        ),
      ],
    );
  }
}

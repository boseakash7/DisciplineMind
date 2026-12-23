import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/setup_step_header.dart';
import 'analyst_theme.dart';

/// Page layout shared by every screen of the analyst step: step header,
/// optional title block, scrollable content and a footer pinned to the
/// bottom of the viewport.
///
/// [step] is null when the journey runs on its own — from "Add Another
/// Analyst" rather than the setup flow — and the progress header is then
/// replaced by a plain back arrow.
class AnalystStepScaffold extends StatelessWidget {
  const AnalystStepScaffold({
    super.key,
    required this.step,
    required this.onBack,
    required this.children,
    required this.footer,
    this.title,
    this.subtitle,
    this.centerContent = false,
  });

  final SetupFlowStep? step;
  final VoidCallback? onBack;
  final String? title;
  final String? subtitle;
  final List<Widget> children;
  final Widget footer;
  final bool centerContent;

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: AnalystTheme.fontFamily,
        color: AnalystTheme.ink,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 22),
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnalystStepHeader(step: step, onBack: onBack),
                    if (title != null) ...[
                      const SizedBox(height: 24),
                      Text(title!, style: AnalystTheme.screenTitle),
                    ],
                    if (subtitle != null) ...[
                      const SizedBox(height: 7),
                      Text(subtitle!, style: AnalystTheme.screenSubtitle),
                    ],
                    SizedBox(height: title == null ? 18 : 20),
                    if (centerContent) ...[
                      const Spacer(),
                      ...children,
                      const Spacer(),
                    ] else ...[
                      ...children,
                      const Spacer(),
                    ],
                    const SizedBox(height: 16),
                    footer,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class AnalystStepHeader extends StatelessWidget {
  const AnalystStepHeader({
    super.key,
    required this.step,
    required this.onBack,
  });

  final SetupFlowStep? step;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    if (step case final flowStep?) {
      return SetupStepHeader(
        step: flowStep,
        onBack: onBack,
        accent: AnalystTheme.purple,
        fontFamily: AnalystTheme.fontFamily,
        titleStyle: const TextStyle(
          fontFamily: AnalystTheme.fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: AnalystTheme.ink,
        ),
      );
    }
    return onBack == null
        ? const SizedBox.shrink()
        : _PlainBackButton(onBack: onBack!);
  }
}

class _PlainBackButton extends StatelessWidget {
  const _PlainBackButton({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 30,
        height: 30,
        child: IconButton(
          padding: EdgeInsets.zero,
          onPressed: onBack,
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 17,
            color: AnalystTheme.ink,
          ),
        ),
      ),
    );
  }
}

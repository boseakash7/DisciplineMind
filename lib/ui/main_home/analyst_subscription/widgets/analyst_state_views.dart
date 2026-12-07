import 'package:flutter/material.dart';

import '../analyst_theme.dart';
import 'analyst_action_buttons.dart';

/// Spinner shown while an analyst endpoint is in flight.
class AnalystLoadingView extends StatelessWidget {
  const AnalystLoadingView({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    // The hosting column lays its children out from the start edge, so the
    // spinner needs the full width to sit in the middle.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.6,
              color: AnalystTheme.purple,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AnalystTheme.screenSubtitle,
          ),
        ],
      ),
    );
  }
}

/// Failed request, with the server's message and a retry.
class AnalystErrorView extends StatelessWidget {
  const AnalystErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      decoration: BoxDecoration(
        color: AnalystTheme.surface,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
        border: Border.all(color: AnalystTheme.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 30,
            color: AnalystTheme.muted,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AnalystTheme.screenSubtitle,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: 150,
              child: AnalystSecondaryButton(
                label: 'Try Again',
                height: 42,
                onTap: onRetry,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

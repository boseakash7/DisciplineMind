import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// Full-width gradient call to action used at the bottom of every screen in
/// the analyst step.
class AnalystPrimaryButton extends StatelessWidget {
  const AnalystPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.isBusy = false,
    this.height = 48,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool isBusy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !isBusy;

    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        gradient: enabled
            ? AnalystTheme.primaryGradient
            : const LinearGradient(
                colors: [AnalystTheme.disabled, AnalystTheme.disabled],
              ),
        borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
          onTap: enabled ? onTap : null,
          child: Center(
            child: isBusy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 17, color: Colors.white),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AnalystTheme.fontFamily,
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Outlined secondary action (Back, Cancel, View Analyst Profile).
class AnalystSecondaryButton extends StatelessWidget {
  const AnalystSecondaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.leadingIcon,
    this.trailingIcon,
    this.height = 48,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final color = enabled ? AnalystTheme.purple : AnalystTheme.disabled;

    return SizedBox(
      width: double.infinity,
      height: height,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
              border: Border.all(color: color.withValues(alpha: 0.55)),
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leadingIcon != null) ...[
                    Icon(leadingIcon, size: 18, color: color),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AnalystTheme.fontFamily,
                        color: color,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 8),
                    Icon(trailingIcon, size: 16, color: color),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inline text action, e.g. "Purchase AI Tokens →".
class AnalystLinkButton extends StatelessWidget {
  const AnalystLinkButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = Icons.arrow_forward_rounded,
  });

  final String label;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                color: AnalystTheme.purple,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Icon(icon, size: 15, color: AnalystTheme.purple),
          ],
        ),
      ),
    );
  }
}

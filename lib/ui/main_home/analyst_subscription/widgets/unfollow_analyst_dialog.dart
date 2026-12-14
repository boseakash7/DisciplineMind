import 'package:flutter/material.dart';

import '../analyst_theme.dart';
import 'analyst_action_buttons.dart';

/// Confirms an unfollow before it is sent.
///
/// Unfollowing is not reversible in the way users expect: the analyst's
/// pending flow is closed server side and the signals missed while
/// unfollowed are never replayed. Both of those are spelled out here, along
/// with the fact that the subscription — and its fee — carries on.
///
/// Resolves to true when the user confirms.
class UnfollowAnalystDialog extends StatelessWidget {
  const UnfollowAnalystDialog({super.key, required this.analystName});

  final String analystName;

  static Future<bool> show(
    BuildContext context, {
    required String analystName,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => UnfollowAnalystDialog(analystName: analystName),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          fontFamily: AnalystTheme.fontFamily,
          color: AnalystTheme.ink,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AnalystTheme.dangerSurface,
                ),
                child: const Icon(
                  Icons.notifications_off_outlined,
                  size: 28,
                  color: AnalystTheme.danger,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Unfollow $analystName?',
                textAlign: TextAlign.center,
                style: AnalystTheme.screenTitle.copyWith(fontSize: 18),
              ),
              const SizedBox(height: 9),
              Text(
                'Your subscription stays active and continues to be billed. '
                'Only the trade delivery stops.',
                textAlign: TextAlign.center,
                style: AnalystTheme.screenSubtitle.copyWith(height: 1.45),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AnalystTheme.surface,
                  borderRadius: BorderRadius.circular(
                    AnalystTheme.buttonRadius,
                  ),
                  border: Border.all(color: AnalystTheme.border),
                ),
                child: const Column(
                  children: [
                    _Consequence(
                      icon: Icons.pending_actions_outlined,
                      text: 'Trades waiting on your action are closed.',
                    ),
                    SizedBox(height: 9),
                    _Consequence(
                      icon: Icons.notifications_paused_outlined,
                      text: 'No new signals from this analyst.',
                    ),
                    SizedBox(height: 9),
                    _Consequence(
                      icon: Icons.history_toggle_off_rounded,
                      text:
                          'Following again delivers new signals only — the '
                          'ones missed are not restored.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: Material(
                  color: AnalystTheme.danger,
                  borderRadius: BorderRadius.circular(
                    AnalystTheme.buttonRadius,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      AnalystTheme.buttonRadius,
                    ),
                    onTap: () => Navigator.of(context).pop(true),
                    child: const Center(
                      child: Text(
                        'Yes, Unfollow',
                        style: TextStyle(
                          fontFamily: AnalystTheme.fontFamily,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              AnalystSecondaryButton(
                label: 'Keep Following',
                height: 46,
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line of what unfollowing costs.
class _Consequence extends StatelessWidget {
  const _Consequence({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AnalystTheme.purple),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: AnalystTheme.caption.copyWith(
              fontSize: 12,
              height: 1.35,
              color: AnalystTheme.body,
            ),
          ),
        ),
      ],
    );
  }
}

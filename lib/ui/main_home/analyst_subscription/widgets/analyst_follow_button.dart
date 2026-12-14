import 'package:flutter/material.dart';

import '../analyst_theme.dart';

/// Follow / Unfollow control for a subscribed analyst.
///
/// Following reads "Unfollow" as a quiet outlined action — it is a step
/// away from the signals the user paid for, so it never competes with the
/// screen's primary button. Paused reads "Follow Again" in the brand
/// gradient, because resuming delivery is the thing to do next.
class AnalystFollowButton extends StatelessWidget {
  const AnalystFollowButton({
    super.key,
    required this.isFollowing,
    required this.onTap,
    this.isBusy = false,
    this.compact = false,
  });

  /// Current state, as last confirmed by the server.
  final bool isFollowing;

  /// Null leaves the control visible but inert, e.g. for an expired
  /// subscription that can no longer deliver anything.
  final VoidCallback? onTap;

  final bool isBusy;

  /// Sized for a list row rather than a full-width footer.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !isBusy;
    final height = compact ? 36.0 : 46.0;
    final radius = BorderRadius.circular(AnalystTheme.buttonRadius);

    final foreground = isFollowing
        ? (enabled ? AnalystTheme.danger : AnalystTheme.disabled)
        : Colors.white;

    final label = Text(
      isFollowing ? 'Unfollow' : 'Follow Again',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: AnalystTheme.fontFamily,
        fontSize: compact ? 13 : 15,
        fontWeight: FontWeight.w600,
        color: foreground,
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: isFollowing
          ? 'Unfollow this analyst and stop trade delivery'
          : 'Follow this analyst again and resume trade delivery',
      child: SizedBox(
        height: height,
        width: compact ? null : double.infinity,
        child: Material(
          color: isFollowing
              ? Colors.white
              : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? onTap : null,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: isFollowing
                    ? null
                    : (enabled
                          ? AnalystTheme.primaryGradient
                          : const LinearGradient(
                              colors: [
                                AnalystTheme.disabled,
                                AnalystTheme.disabled,
                              ],
                            )),
                border: isFollowing
                    ? Border.all(color: foreground.withValues(alpha: 0.45))
                    : null,
              ),
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
              child: Center(
                child: isBusy
                    ? SizedBox(
                        width: compact ? 16 : 20,
                        height: compact ? 16 : 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: foreground,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isFollowing
                                ? Icons.notifications_off_outlined
                                : Icons.notifications_active_rounded,
                            size: compact ? 15 : 18,
                            color: foreground,
                          ),
                          SizedBox(width: compact ? 6 : 8),
                          // Compact sits beside other content and must
                          // shrink-wrap: a flex child would stretch the row
                          // across whatever width is free.
                          if (compact) label else Flexible(child: label),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Following" / "Signals Paused" pill, so the state is readable without
/// inferring it from the button's label.
class AnalystFollowChip extends StatelessWidget {
  const AnalystFollowChip({super.key, required this.isFollowing});

  final bool isFollowing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isFollowing
            ? AnalystTheme.chipSurface
            : AnalystTheme.dangerSurface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isFollowing
                ? Icons.podcasts_rounded
                : Icons.pause_circle_outline_rounded,
            size: 13,
            color: isFollowing ? AnalystTheme.chipText : AnalystTheme.danger,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              isFollowing ? 'Following' : 'Signals Paused',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AnalystTheme.fontFamily,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isFollowing ? AnalystTheme.chipText : AnalystTheme.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Trade-delivery panel for an analyst the user is already subscribed to:
/// the current state, why it matters, and the control to change it.
///
/// Used on the analyst profile, where the subscription itself is settled and
/// delivery is the only thing left to decide.
class AnalystFollowPanel extends StatelessWidget {
  const AnalystFollowPanel({
    super.key,
    required this.isFollowing,
    required this.onToggleFollow,
    this.isBusy = false,
  });

  final bool isFollowing;
  final VoidCallback? onToggleFollow;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
      decoration: BoxDecoration(
        color: AnalystTheme.surfaceCard,
        borderRadius: BorderRadius.circular(AnalystTheme.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Trade Delivery',
                  style: AnalystTheme.label.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              AnalystFollowChip(isFollowing: isFollowing),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            isFollowing
                ? 'You are receiving this analyst’s trade signals. '
                      'Unfollowing stops delivery without cancelling the '
                      'subscription.'
                : 'Follow again to start receiving new trade signals. '
                      'Signals sent while paused are not restored.',
            style: AnalystTheme.screenSubtitle.copyWith(
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          AnalystFollowButton(
            isFollowing: isFollowing,
            isBusy: isBusy,
            onTap: onToggleFollow,
          ),
        ],
      ),
    );
  }
}

/// Explains why nothing is arriving from an analyst the user still pays for,
/// with the way back. Shown on a paused analyst's card and profile.
class AnalystPausedNotice extends StatelessWidget {
  const AnalystPausedNotice({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: AnalystTheme.dangerSurface,
        borderRadius: BorderRadius.circular(AnalystTheme.buttonRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AnalystTheme.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your subscription is active, but this analyst’s trade '
              'signals are not being delivered.',
              style: AnalystTheme.caption.copyWith(
                fontSize: 11.5,
                height: 1.35,
                color: AnalystTheme.body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

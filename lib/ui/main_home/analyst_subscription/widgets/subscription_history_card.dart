import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';
import 'analyst_avatar.dart';
import 'analyst_follow_button.dart';

/// One subscription in the history: the analyst, how long it runs, whether
/// it is still the active one and — while it is — whether this analyst's
/// signals are being delivered.
class SubscriptionHistoryCard extends StatelessWidget {
  const SubscriptionHistoryCard({
    super.key,
    required this.subscription,
    this.analyst,
    this.onToggleFollow,
    this.isFollowBusy = false,
    this.onRenew,
  });

  final AnalystSubscription subscription;

  /// From the analyst directory, when it loaded — adds the portrait and the
  /// SEBI badge the history payload does not carry.
  final Analyst? analyst;

  /// Follows or unfollows this analyst. Null hides the control, which is
  /// what an expired or replaced row gets: the backend only accepts follow
  /// changes while the subscription is active.
  final VoidCallback? onToggleFollow;

  final bool isFollowBusy;

  /// Buys another month. Null hides the button.
  final VoidCallback? onRenew;

  String get _name =>
      analyst?.name ?? subscription.analystName ?? 'Your analyst';

  @override
  Widget build(BuildContext context) {
    final active = subscription.isActive;
    final following = subscription.isFollowing;
    final showFollowControl = active && onToggleFollow != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: active ? AnalystTheme.surfaceCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active ? AnalystTheme.halo : AnalystTheme.border,
        ),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnalystAvatar(
                name: _name,
                imageUrl: analyst?.profileImage,
                size: 56,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalystTheme.screenTitle.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalystTheme.caption.copyWith(fontSize: 12.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Valid Till: ${subscription.validTillLabel}',
                      style: AnalystTheme.label.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(active: active),
            ],
          ),
          if (onRenew != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: onRenew,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AnalystTheme.purple,
                  side: const BorderSide(color: AnalystTheme.purple),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Renew for 1 Month',
                  style: TextStyle(
                    fontFamily: AnalystTheme.fontFamily,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (showFollowControl) ...[
            if (!following) ...[
              const SizedBox(height: 12),
              const AnalystPausedNotice(),
            ],
            const SizedBox(height: 12),
            Divider(height: 1, color: AnalystTheme.halo),
            const SizedBox(height: 11),
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AnalystFollowChip(isFollowing: following),
                  ),
                ),
                const SizedBox(width: 10),
                AnalystFollowButton(
                  isFollowing: following,
                  isBusy: isFollowBusy,
                  onTap: onToggleFollow,
                  compact: true,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// SEBI line from the design, falling back to what the package was.
  String get _subtitle {
    final sebi = analyst?.sebiRegistrationNo ?? '';
    if (sebi.isNotEmpty) return sebi;
    return subscription.packageName ?? subscription.priceLabel;
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: active ? AnalystTheme.successSurface : AnalystTheme.surfaceStat,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        active ? 'Active' : 'Expired',
        style: TextStyle(
          fontFamily: AnalystTheme.fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: active ? AnalystTheme.successText : AnalystTheme.muted,
        ),
      ),
    );
  }
}

/// Solid call to action that starts a subscription. The label changes with
/// the state: the first analyst reads "Add Analyst", later ones
/// "Add Another Analyst".
class AddAnalystButton extends StatelessWidget {
  const AddAnalystButton({
    super.key,
    required this.onTap,
    this.label = 'Add Another Analyst',
  });

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      decoration: BoxDecoration(
        gradient: AnalystTheme.primaryGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AnalystTheme.purple.withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AnalystTheme.fontFamily,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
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

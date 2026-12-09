import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_avatar.dart';
import '../widgets/analyst_celebration.dart';
import '../widgets/subscription_tiles.dart';

/// Step 4.6 — the subscription is live; the setup flow can continue.
///
/// The subject of this screen is the analyst the user just took on, so their
/// portrait is the hero and their name, credential and plan carry the layout.
/// How many of the allowed slots are now filled is account admin rather than
/// confirmation, and belongs on My Analyst Subscriptions, not here.
class SubscriptionActivatedView extends StatelessWidget {
  const SubscriptionActivatedView({
    super.key,
    required this.step,
    required this.subscription,
    required this.analystName,
    required this.onContinue,
    required this.onAddAnother,
    required this.onBack,
    this.analyst,
    this.package,
    this.canAddLater = true,
  });

  final SetupFlowStep? step;
  final AnalystSubscription subscription;

  /// The analyst just subscribed to, when the activation response or the local
  /// selection carried the full record. [analystName] always names them.
  final Analyst? analyst;
  final String analystName;

  /// The package that was activated. Falls back to the name on [subscription].
  final AnalystPackage? package;

  final VoidCallback onContinue;

  /// Null when this journey is done adding analysts — either the account
  /// limit is reached or the setup flow stops at one.
  final VoidCallback? onAddAnother;

  /// Whether the account still has room for another analyst, even though
  /// this journey will not add it.
  final bool canAddLater;

  final VoidCallback onBack;

  /// First name that is actually printable.
  ///
  /// `??` alone is not enough here: the analyst record can carry an empty
  /// `name`, which is non-null and would render the hero line blank.
  String get _displayName {
    for (final candidate in [
      analyst?.name,
      subscription.analystName,
      analystName,
    ]) {
      final name = candidate?.trim() ?? '';
      if (name.isNotEmpty) return name;
    }
    return 'Your Analyst';
  }

  /// SEBI credential line, since that is what the user is really buying.
  String get _credentialLine {
    final badge = analyst?.sebiBadge.trim() ?? '';
    if (badge.isNotEmpty) return badge;
    final registration = analyst?.sebiRegistrationNo.trim() ?? '';
    if (registration.isNotEmpty) {
      return 'SEBI Reg. No. $registration';
    }
    return 'SEBI Registered Research Analyst';
  }

  String get _planLabel {
    final name = package?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    final fromSubscription = subscription.packageName?.trim() ?? '';
    if (fromSubscription.isNotEmpty) return fromSubscription;
    final period = package?.periodLabel ?? '';
    return period.isEmpty ? '—' : period;
  }

  @override
  Widget build(BuildContext context) {
    return AnalystStepScaffold(
      step: step,
      onBack: onBack,
      centerContent: true,
      footer: Column(
        children: [
          if (onAddAnother != null) ...[
            AnalystSecondaryButton(
              label: 'Add Another Analyst',
              leadingIcon: Icons.add_rounded,
              onTap: onAddAnother,
            ),
            const SizedBox(height: 10),
          ],
          AnalystPrimaryButton(label: 'Continue', onTap: onContinue),
        ],
      ),
      children: [
        AnalystCelebration(
          badge: _AnalystHero(analyst: analyst, name: _displayName),
        ),
        // The event, stated once. The analyst below is the subject of the
        // screen and carries the larger type.
        const _ActivatedLine(),
        const SizedBox(height: 8),
        _AnalystIdentity(name: _displayName, credential: _credentialLine),
        const SizedBox(height: 18),
        AnalystStatStrip(
          stats: [
            AnalystStat(
              icon: const Icon(
                Icons.workspace_premium_rounded,
                size: 22,
                color: AnalystTheme.purple,
              ),
              value: _planLabel,
              caption: 'Plan',
            ),
            AnalystStat(
              icon: const Icon(
                Icons.event_available_rounded,
                size: 22,
                color: AnalystTheme.purple,
              ),
              value: subscription.validTillLabel,
              caption: 'Valid Till',
            ),
            AnalystStat(
              icon: const Icon(
                Icons.receipt_long_rounded,
                size: 22,
                color: AnalystTheme.purple,
              ),
              value: subscription.priceLabel,
              caption: 'Advisory Fee',
            ),
          ],
        ),
        // Says where the unused slot lives, so the missing "Add Another
        // Analyst" button does not read as a dead end.
        if (onAddAnother == null && canAddLater) ...[
          const SizedBox(height: 14),
          Center(
            child: Text(
              'You can add another analyst any time from '
              'My Analyst Subscriptions.',
              textAlign: TextAlign.center,
              style: AnalystTheme.caption.copyWith(fontSize: 12, height: 1.35),
            ),
          ),
        ],
      ],
    );
  }
}

/// The analyst's portrait, ringed in white with a success tick, standing in
/// for the generic green badge inside the confetti burst.
class _AnalystHero extends StatelessWidget {
  const _AnalystHero({required this.analyst, required this.name});

  final Analyst? analyst;
  final String name;

  static const double _avatarSize = 88;

  @override
  Widget build(BuildContext context) {
    final record = analyst;

    return SizedBox(
      // Room for the tick, which sits half outside the portrait.
      width: _avatarSize + 14,
      height: _avatarSize + 14,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: AnalystTheme.purple.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: record == null
                  ? AnalystAvatar(name: name, size: _avatarSize)
                  : AnalystAvatar.of(record, size: _avatarSize),
            ),
          ),
          const Positioned(right: 0, bottom: 2, child: _SuccessTick()),
        ],
      ),
    );
  }
}

class _SuccessTick extends StatelessWidget {
  const _SuccessTick();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AnalystTheme.success,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AnalystTheme.success.withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
    );
  }
}

/// The one statement that the subscription is now live.
///
/// Kept small and said once: the green tick on the portrait above already
/// signals success, and repeating "active" next to "activated" was noise.
class _ActivatedLine extends StatelessWidget {
  const _ActivatedLine();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.check_circle_rounded, size: 16, color: AnalystTheme.success),
        SizedBox(width: 6),
        Text(
          'Subscription Activated',
          style: TextStyle(
            fontFamily: AnalystTheme.fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AnalystTheme.successText,
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }
}

/// Name and credential — the "who did I just subscribe to" answer.
///
/// The name carries the largest type on the screen, since that is what the
/// user came here to confirm. Full width so the centring actually applies:
/// the scaffold's column is [CrossAxisAlignment.start], which would otherwise
/// shrink-wrap this block against the left edge.
class _AnalystIdentity extends StatelessWidget {
  const _AnalystIdentity({required this.name, required this.credential});

  final String name;
  final String credential;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: AnalystTheme.fontFamily,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: AnalystTheme.ink,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.verified_rounded,
                size: 14,
                color: AnalystTheme.purple,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  credential,
                  textAlign: TextAlign.center,
                  style: AnalystTheme.caption.copyWith(fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

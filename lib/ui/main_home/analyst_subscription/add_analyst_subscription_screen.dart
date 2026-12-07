import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controller/analyst_subscription_controller.dart';
import '../../../services/analyst_service.dart';
import 'analyst_subscription_step.dart';

/// Hosts the analyst subscription journey outside the setup flow, so a user
/// can subscribe to another analyst from their subscriptions screen.
///
/// Pops `true` once a subscription is active, which tells the caller to
/// reload the history.
class AddAnalystSubscriptionScreen extends StatefulWidget {
  const AddAnalystSubscriptionScreen({
    super.key,
    required this.userId,
    this.service,
  });

  final String userId;

  /// Overridden in tests; the live endpoints are used otherwise.
  final AnalystService? service;

  @override
  State<AddAnalystSubscriptionScreen> createState() =>
      _AddAnalystSubscriptionScreenState();
}

class _AddAnalystSubscriptionScreenState
    extends State<AddAnalystSubscriptionScreen> {
  late final String _tag = 'add_analyst_${widget.userId}';

  late final AnalystSubscriptionController _controller = Get.put(
    AnalystSubscriptionController(
      userId: widget.userId,
      service: widget.service,
    ),
    tag: _tag,
  );

  /// Only a subscription added here is worth reloading the history for.
  late final int _subscriptionsOnEntry = _controller.activeSubscriptions.length;

  bool get _addedSubscription =>
      _controller.activeSubscriptions.length > _subscriptionsOnEntry;

  @override
  void dispose() {
    Get.delete<AnalystSubscriptionController>(tag: _tag, force: true);
    super.dispose();
  }

  /// One back action walks the sub-steps first, then leaves the screen.
  void _onBack() {
    if (_controller.stepBack()) return;
    Navigator.of(context).pop(_addedSubscription);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: AnalystSubscriptionStep(
            controller: _controller,
            stepIndex: null,
            onBack: _onBack,
            onCompleted: () => Navigator.of(context).pop(true),
          ),
        ),
      ),
    );
  }
}

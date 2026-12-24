import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controller/analyst_subscription_controller.dart';
import '../../../controller/trading_process_controller.dart';
import '../../../model/process_instrument_model.dart';
import '../../../services/analyst_service.dart';
import '../../widgets/app_toast.dart';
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
    this.selection,
    this.renewAnalystId,
  });

  final String userId;

  /// What the analysts must cover; the saved process's choices when null.
  final AnalystSelection? selection;

  /// Opens straight on this analyst, whose month has ended.
  final int? renewAnalystId;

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
      // The second analyst has to cover the same process as the first.
      selection:
          widget.selection ??
          (Get.isRegistered<TradingProcessController>()
              ? AnalystSelection.fromProcess(
                  Get.find<TradingProcessController>().currentProcess.value,
                )
              : null),
    ),
    tag: _tag,
  );

  /// Only a subscription added here is worth reloading the history for.
  late final int _subscriptionsOnEntry = _controller.activeSubscriptions.length;

  bool get _addedSubscription =>
      _controller.activeSubscriptions.length > _subscriptionsOnEntry;

  @override
  void initState() {
    super.initState();
    final analystId = widget.renewAnalystId;
    if (analystId != null) _startRenewal(analystId);
  }

  Future<void> _startRenewal(int analystId) async {
    final error = await _controller.startRenewal(analystId);
    if (mounted && error != null) AppToast.showToast(error);
  }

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

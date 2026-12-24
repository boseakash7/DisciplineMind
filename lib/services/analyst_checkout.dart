import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../common/common.dart';
import '../model/analyst_models.dart';

/// How the payment sheet closed. A success still has to be verified by the
/// backend.
@immutable
class AnalystCheckoutResult {
  const AnalystCheckoutResult.paid({
    required this.paymentId,
    required this.signature,
  }) : error = null;

  const AnalystCheckoutResult.failed(this.error)
    : paymentId = '',
      signature = '';

  final String paymentId;
  final String signature;
  final String? error;
}

/// Opens Razorpay for one single payment into the analyst's own account. It
/// carries no subscription or saved mandate, so nothing is charged later.
class AnalystCheckout {
  Future<AnalystCheckoutResult> pay(AnalystOrder order) async {
    final completer = Completer<AnalystCheckoutResult>();
    void finish(AnalystCheckoutResult result) {
      if (!completer.isCompleted) completer.complete(result);
    }

    Razorpay? razorpay;
    try {
      razorpay = Razorpay()
        ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse response) {
          finish(
            AnalystCheckoutResult.paid(
              paymentId: response.paymentId ?? '',
              signature: response.signature ?? '',
            ),
          );
        })
        ..on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse response) {
          debugPrint('[AnalystCheckout] error code=${response.code}');
          finish(
            AnalystCheckoutResult.failed(
              response.code == Razorpay.PAYMENT_CANCELLED
                  ? 'Payment cancelled'
                  : 'Payment failed. Please try again.',
            ),
          );
        })
        ..on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) {
          finish(
            const AnalystCheckoutResult.failed(
              'This wallet is not supported. Please choose another method.',
            ),
          );
        });

      final user = Common.userData.value?.payload;
      razorpay.open({
        'key': order.razorpayKeyId,
        'order_id': order.razorpayOrderId,
        'amount': order.amountPaise,
        'currency': order.currency,
        'name': order.name,
        'description': order.description,
        'prefill': {
          if ((user?.phone ?? '').isNotEmpty) 'contact': user!.phone,
          if ((user?.email ?? '').isNotEmpty) 'email': user!.email,
        },
      });
      return await completer.future;
    } catch (e) {
      debugPrint('[AnalystCheckout] could not open: $e');
      return const AnalystCheckoutResult.failed(
        'Could not open the payment screen.',
      );
    } finally {
      razorpay?.clear();
    }
  }
}

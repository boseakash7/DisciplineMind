import 'package:get/get.dart';

import '../model/analyst_models.dart';
import '../ui/main_home/analyst_subscription/mitc_signing_screen.dart';

/// Shows Digio's signing page. Closing says nothing about the signature: the
/// backend asks Digio afterwards.
class MitcSigner {
  Future<void> open(MitcSigning signing) async {
    await Get.to<void>(() => MitcSigningScreen(signing: signing));
  }
}

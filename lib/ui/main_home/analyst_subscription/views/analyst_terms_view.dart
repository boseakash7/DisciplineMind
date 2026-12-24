import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../model/analyst_models.dart';
import '../../widgets/setup_step_header.dart';
import '../analyst_step_scaffold.dart';
import '../analyst_theme.dart';
import '../widgets/analyst_action_buttons.dart';
import '../widgets/analyst_illustration.dart';

class AnalystTermsView extends StatefulWidget {
  const AnalystTermsView({
    super.key,
    required this.step,
    required this.onBack,
    required this.analyst,
    required this.pdfUrl,
    required this.busy,
    this.paymentComplete = false,
    this.signRequired = false,
    required this.onAccept,
  });
  final SetupFlowStep? step;
  final VoidCallback onBack, onAccept;
  final Analyst analyst;
  final String? pdfUrl;
  final bool busy;
  final bool paymentComplete;

  /// The MITC is signed on Digio with an Aadhaar OTP.
  final bool signRequired;

  @override
  State<AnalystTermsView> createState() => _AnalystTermsViewState();
}

class _AnalystTermsViewState extends State<AnalystTermsView> {
  bool accepted = false;
  // Temporary sample until the analyst endpoint supplies the MITC.
  static const samplePdf =
      'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf';

  Future<void> openPdf() async {
    final uri = Uri.tryParse(widget.pdfUrl ?? samplePdf);
    try {
      if (uri != null &&
          uri.isScheme('https') &&
          uri.host.isNotEmpty &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // No browser or external PDF viewer is available.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to open the PDF. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final analyst = widget.analyst;
    return AnalystStepScaffold(
      step: widget.step,
      onBack: widget.paymentComplete ? null : widget.onBack,
      footer: AnalystPrimaryButton(
        label: widget.signRequired ? 'Sign with Aadhaar' : 'Accept & Continue',
        onTap: accepted ? widget.onAccept : null,
        isBusy: widget.busy,
      ),
      children: [
        const AnalystIllustration.terms(),
        const SizedBox(height: 14),
        const Center(child: Text('MITC', style: AnalystTheme.screenTitle)),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Most Important Terms\n& Conditions (MITC)',
            style: AnalystTheme.cardTitle,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            '${widget.paymentComplete ? 'Payment successful. ' : ''}'
            'Please read and ${widget.signRequired ? 'sign' : 'accept'} the MITC '
            '${widget.paymentComplete ? 'to continue.' : 'of the selected Research Analyst to proceed.'}'
            '${widget.signRequired ? ' You will get an OTP on the mobile number linked to your Aadhaar.' : ''}',
            textAlign: TextAlign.center,
            style: AnalystTheme.screenSubtitle,
          ),
        ),
        const SizedBox(height: 18),
        Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AnalystTheme.border),
          ),
          child: Column(
            children: [
              Ink(
                color: AnalystTheme.surface,
                child: InkWell(
                  onTap: widget.busy ? null : openPdf,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 18,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AnalystTheme.dangerSurface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 23,
                            color: AnalystTheme.danger,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MITC \u2013 ${analyst.name}',
                                style: AnalystTheme.cardTitle,
                              ),
                              Text(
                                '(${analyst.sebiRegistrationNo})',
                                style: AnalystTheme.screenSubtitle,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'View',
                          semanticsLabel: 'View PDF',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AnalystTheme.purple,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.open_in_new_rounded,
                          size: 15,
                          color: AnalystTheme.purple,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: AnalystTheme.border),
              CheckboxListTile(
                checkboxShape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                side: const BorderSide(color: AnalystTheme.muted, width: 1.4),
                value: accepted,
                activeColor: AnalystTheme.purple,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: const EdgeInsets.fromLTRB(6, 10, 14, 10),
                onChanged: widget.busy
                    ? null
                    : (value) => setState(() => accepted = value == true),
                title: const Text(
                  'I have read, understood and agree to the MITC of the Research Analyst.',
                  style: AnalystTheme.label,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

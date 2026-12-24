import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../model/analyst_models.dart';
import 'analyst_theme.dart';
import 'widgets/analyst_action_buttons.dart';

/// Digio's own page, where the user signs the MITC with an Aadhaar OTP. The
/// Aadhaar number and OTP are typed there and never reach the app. Closes when
/// Digio returns to [MitcSigning.returnUrl], signed or not.
class MitcSigningScreen extends StatefulWidget {
  const MitcSigningScreen({super.key, required this.signing});

  final MitcSigning signing;

  @override
  State<MitcSigningScreen> createState() => _MitcSigningScreenState();
}

class _MitcSigningScreenState extends State<MitcSigningScreen> {
  late final WebViewController _web;
  int _progress = 0;
  bool _failed = false;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onNavigationRequest: (request) {
            if (_isReturn(request.url)) {
              _close();
              return NavigationDecision.prevent;
            }
            final scheme = Uri.tryParse(request.url)?.scheme;
            return const {'https', 'http', 'about', 'blob'}.contains(scheme)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          // A redirect that Android does not announce above still ends here.
          onPageStarted: (url) {
            if (_isReturn(url)) _close();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true || _closed || !mounted) return;
            setState(() => _failed = true);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.signing.signUrl!));
  }

  bool _isReturn(String url) => url.startsWith(widget.signing.returnUrl);

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  void _retry() {
    setState(() => _failed = false);
    _web.loadRequest(Uri.parse(widget.signing.signUrl!));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: _close,
        ),
        title: const Text('Sign MITC', style: AnalystTheme.cardTitle),
        bottom: _progress < 100 && !_failed
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 2,
                  color: AnalystTheme.purple,
                  backgroundColor: AnalystTheme.border,
                ),
              )
            : null,
      ),
      body: SafeArea(
        child: _failed
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'The signing page did not load. Please check your '
                      'internet connection.',
                      textAlign: TextAlign.center,
                      style: AnalystTheme.screenSubtitle,
                    ),
                    const SizedBox(height: 18),
                    AnalystPrimaryButton(label: 'Try Again', onTap: _retry),
                  ],
                ),
              )
            : WebViewWidget(controller: _web),
      ),
    );
  }
}

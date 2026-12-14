import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import 'common.dart';

/// Lecture d'un QR code / code-barres avec la caméra (iPhone / iPad).
/// Sur PC, saisie manuelle (douchette USB = clavier).
Future<String?> scanCode(BuildContext context, {String? title}) async {
  if (!isMobilePlatform) {
    return promptText(context, title ?? tr('Saisir ou scanner le code (douchette)', 'Type or scan the code (scanner)'));
  }
  return Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => _ScanPage(title: title ?? tr('Scanner un code', 'Scan a code'))));
}

class _ScanPage extends StatefulWidget {
  final String title;
  const _ScanPage({required this.title});
  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: MobileScanner(
          onDetect: (BarcodeCapture c) {
            if (_done) return;
            final v = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
            if (v == null) return;
            _done = true;
            Navigator.pop(context, v);
          },
        ),
      );
}

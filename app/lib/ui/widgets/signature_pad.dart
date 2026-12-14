import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/i18n.dart';

/// Signature manuscrite numérisée. Elle ne constitue PAS une signature
/// électronique qualifiée (règlement eIDAS) : la mention figure dans le rapport.
Future<Uint8List?> captureSignature(BuildContext context, String who) => showDialog<Uint8List>(context: context, builder: (c) => _SignatureDialog(who: who));

class _SignatureDialog extends StatefulWidget {
  final String who;
  const _SignatureDialog({required this.who});
  @override
  State<_SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends State<_SignatureDialog> {
  final _strokes = <List<Offset>>[];
  static const _size = Size(520, 200);

  Future<Uint8List?> _export() async {
    if (_strokes.isEmpty) return null;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    _SigPainter(_strokes).paint(canvas, _size);
    final img = await rec.endRecording().toImage(_size.width.toInt(), _size.height.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('${tr('Signature', 'Signature')} — ${widget.who}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: _size.width,
            height: _size.height,
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.grey)),
            child: GestureDetector(
              onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
              onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
              child: CustomPaint(painter: _SigPainter(_strokes), size: _size),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: _size.width,
            child: Text(
              tr('Signature manuscrite numérisée : ce n\'est pas une signature électronique qualifiée au sens du règlement eIDAS.', 'Digitised handwritten signature: this is not a qualified electronic signature under eIDAS.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => setState(_strokes.clear), child: Text(tr('Effacer', 'Clear'))),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Sans signature', 'No signature'))),
          FilledButton(onPressed: () async {
            final png = await _export();
            if (context.mounted) Navigator.pop(context, png);
          }, child: Text(tr('Valider', 'Confirm'))),
        ],
      );
}

class _SigPainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SigPainter(this.strokes);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF0B1F3A)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      final path = Path();
      for (var i = 0; i < s.length; i++) {
        i == 0 ? path.moveTo(s[i].dx, s[i].dy) : path.lineTo(s[i].dx, s[i].dy);
      }
      if (s.length == 1) path.lineTo(s[0].dx + 0.1, s[0].dy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_SigPainter old) => true;
}

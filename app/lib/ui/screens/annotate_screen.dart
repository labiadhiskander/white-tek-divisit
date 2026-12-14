import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../widgets/common.dart';

enum ATool { arrow, rect, circle, text, number, highlight, blur, crop }

class Shape {
  ATool tool;
  Offset a; // coordonnées normalisées (0..1) dans l'image tournée
  Offset b;
  int color;
  double width;
  String text;
  Shape(this.tool, this.a, this.b, {this.color = 0xFFD93025, this.width = 4, this.text = ''});
  Map<String, dynamic> toJson() => {'t': tool.name, 'a': [a.dx, a.dy], 'b': [b.dx, b.dy], 'c': color, 'w': width, 'x': text};
  static Shape fromJson(Map<String, dynamic> m) => Shape(ATool.values.byName(m['t'] as String), Offset((m['a'][0] as num).toDouble(), (m['a'][1] as num).toDouble()),
      Offset((m['b'][0] as num).toDouble(), (m['b'][1] as num).toDouble()),
      color: m['c'] as int, width: (m['w'] as num).toDouble(), text: (m['x'] ?? '') as String);
}

/// Éditeur d'annotations : flèches, cadres, cercles, texte, numéros, surlignage,
/// floutage, rotation, recadrage. L'original n'est jamais modifié ; la version
/// annotée est un nouveau fichier et les annotations restent éditables.
class AnnotateScreen extends StatefulWidget {
  final Entity photo;
  const AnnotateScreen({super.key, required this.photo});
  @override
  State<AnnotateScreen> createState() => _AnnotateScreenState();
}

class _AnnotateScreenState extends State<AnnotateScreen> {
  ui.Image? _src;
  int _turns = 0;
  Rect _crop = const Rect.fromLTRB(0, 0, 1, 1);
  final _shapes = <Shape>[];
  ATool _tool = ATool.arrow;
  int _color = 0xFFD93025;
  double _width = 4;
  Shape? _drawing;
  int _nextNumber = 1;

  static const _palette = [0xFFD93025, 0xFFE8710A, 0xFFF9AB00, 0xFF1E8E3E, 0xFF1A73E8, 0xFFFFFFFF, 0xFF000000];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    final bytes = await s.media.bytes(widget.photo.s('sha'));
    if (bytes == null) return;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: null);
    final frame = await codec.getNextFrame();
    final a = widget.photo.data['annotations'];
    if (a is Map) {
      _turns = (a['turns'] ?? 0) as int;
      final c = a['crop'];
      if (c is List && c.length == 4) _crop = Rect.fromLTRB((c[0] as num).toDouble(), (c[1] as num).toDouble(), (c[2] as num).toDouble(), (c[3] as num).toDouble());
      for (final sh in (a['shapes'] as List? ?? const [])) {
        _shapes.add(Shape.fromJson(Map<String, dynamic>.from(sh as Map)));
      }
      _nextNumber = _shapes.where((e) => e.tool == ATool.number).length + 1;
    }
    setState(() => _src = frame.image);
  }

  Size get _rotSize {
    final w = _src!.width.toDouble(), h = _src!.height.toDouble();
    return _turns.isOdd ? Size(h, w) : Size(w, h);
  }

  Offset _norm(Offset local, Size box) => Offset((local.dx / box.width).clamp(0, 1), (local.dy / box.height).clamp(0, 1));

  Future<void> _save() async {
    final s = AppServices.of(context);
    final png = await _render();
    final jpg = await compute(_toJpeg, png);
    final sha = await s.media.put(jpg, '${widget.photo.ref}_annotee.jpg');
    await s.repo.update(widget.photo.id, set: {
      'annotatedSha': sha,
      'annotations': {'turns': _turns, 'crop': [_crop.left, _crop.top, _crop.right, _crop.bottom], 'shapes': _shapes.map((e) => e.toJson()).toList()},
    });
    if (mounted) Navigator.pop(context, true);
  }

  /// Rendu pleine résolution (image tournée + recadrée + annotations).
  Future<Uint8List> _render() async {
    final full = _rotSize;
    final cropPx = Rect.fromLTRB(_crop.left * full.width, _crop.top * full.height, _crop.right * full.width, _crop.bottom * full.height);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.translate(-cropPx.left, -cropPx.top);
    _paintAll(canvas, full, exportMode: true);
    final pic = rec.endRecording();
    final im = await pic.toImage(cropPx.width.round(), cropPx.height.round());
    final data = await im.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  void _paintRotated(Canvas canvas, Size full, {Paint? paint}) {
    final src = _src!;
    canvas.save();
    canvas.translate(full.width / 2, full.height / 2);
    canvas.rotate(_turns * math.pi / 2);
    canvas.translate(-src.width / 2, -src.height / 2);
    canvas.drawImage(src, Offset.zero, paint ?? Paint());
    canvas.restore();
  }

  void _paintAll(Canvas canvas, Size full, {bool exportMode = false}) {
    _paintRotated(canvas, full, paint: Paint()..filterQuality = FilterQuality.medium);
    final scale = full.shortestSide / 600;
    for (final sh in [..._shapes, if (_drawing != null) _drawing!]) {
      final a = Offset(sh.a.dx * full.width, sh.a.dy * full.height);
      final b = Offset(sh.b.dx * full.width, sh.b.dy * full.height);
      final r = Rect.fromPoints(a, b);
      final stroke = Paint()
        ..color = Color(sh.color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = sh.width * scale
        ..strokeCap = StrokeCap.round;
      switch (sh.tool) {
        case ATool.blur:
          canvas.save();
          canvas.clipRect(r);
          canvas.saveLayer(r, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 18 * scale, sigmaY: 18 * scale));
          _paintRotated(canvas, full);
          canvas.restore();
          canvas.restore();
          if (!exportMode) canvas.drawRect(r, Paint()..color = Colors.white54..style = PaintingStyle.stroke..strokeWidth = 1.5 * scale);
        case ATool.highlight:
          canvas.drawRect(r, Paint()..color = Color(sh.color).withValues(alpha: 0.35));
        case ATool.rect:
          canvas.drawRect(r, stroke);
        case ATool.circle:
          canvas.drawOval(r, stroke);
        case ATool.arrow:
          canvas.drawLine(a, b, stroke);
          final ang = math.atan2(b.dy - a.dy, b.dx - a.dx);
          final len = 18.0 * scale + sh.width * scale * 2;
          final path = Path()
            ..moveTo(b.dx, b.dy)
            ..lineTo(b.dx - len * math.cos(ang - 0.45), b.dy - len * math.sin(ang - 0.45))
            ..lineTo(b.dx - len * math.cos(ang + 0.45), b.dy - len * math.sin(ang + 0.45))
            ..close();
          canvas.drawPath(path, Paint()..color = Color(sh.color));
        case ATool.text:
          _label(canvas, a, sh.text, Color(sh.color), 22 * scale, boxed: true);
        case ATool.number:
          final rad = 16 * scale;
          canvas.drawCircle(a, rad, Paint()..color = Color(sh.color));
          canvas.drawCircle(a, rad, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2 * scale);
          _label(canvas, a, sh.text, Colors.white, 18 * scale, center: true);
        case ATool.crop:
          break;
      }
    }
  }

  void _label(Canvas canvas, Offset at, String text, Color color, double size, {bool boxed = false, bool center = false}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout();
    var o = center ? at - Offset(tp.width / 2, tp.height / 2) : at;
    if (boxed) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx - 4, o.dy - 2, tp.width + 8, tp.height + 4), const Radius.circular(4)),
          Paint()..color = (color.computeLuminance() > 0.5 ? Colors.black : Colors.white).withValues(alpha: 0.75));
    }
    tp.paint(canvas, o);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${tr('Annoter', 'Annotate')} ${widget.photo.ref}'),
        actions: [
          IconButton(tooltip: tr('Annuler la dernière', 'Undo'), icon: const Icon(Icons.undo), onPressed: _shapes.isEmpty ? null : () => setState(() => _shapes.removeLast())),
          IconButton(tooltip: tr('Rotation 90°', 'Rotate 90°'), icon: const Icon(Icons.rotate_right), onPressed: () => setState(() {
                _turns = (_turns + 1) % 4;
                _shapes.clear();
                _crop = const Rect.fromLTRB(0, 0, 1, 1);
              })),
          IconButton(tooltip: tr('Réinitialiser le recadrage', 'Reset crop'), icon: const Icon(Icons.crop_free), onPressed: () => setState(() => _crop = const Rect.fromLTRB(0, 0, 1, 1))),
          TextButton.icon(onPressed: _src == null ? null : () => runBusy(context, tr('Enregistrement…', 'Saving…'), _save), icon: const Icon(Icons.check, color: Colors.white), label: Text(tr('Enregistrer', 'Save'), style: const TextStyle(color: Colors.white))),
        ],
      ),
      body: _src == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              _toolbar(),
              Expanded(
                child: Container(
                  color: Colors.black87,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(8),
                  child: AspectRatio(
                    aspectRatio: _rotSize.width / _rotSize.height,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      return GestureDetector(
                        onTapUp: (d) => _tap(_norm(d.localPosition, size)),
                        onPanStart: (d) {
                          final p = _norm(d.localPosition, size);
                          if (_tool == ATool.text || _tool == ATool.number) return;
                          setState(() => _drawing = Shape(_tool, p, p, color: _tool == ATool.highlight ? 0xFFF9AB00 : _color, width: _width));
                        },
                        onPanUpdate: (d) {
                          if (_drawing == null) return;
                          setState(() => _drawing!.b = _norm(d.localPosition, size));
                        },
                        onPanEnd: (_) {
                          final d = _drawing;
                          if (d == null) return;
                          setState(() {
                            if (d.tool == ATool.crop) {
                              final r = Rect.fromPoints(d.a, d.b);
                              if (r.width > 0.05 && r.height > 0.05) _crop = r;
                            } else if ((d.a - d.b).distance > 0.01) {
                              _shapes.add(d);
                            }
                            _drawing = null;
                          });
                        },
                        child: CustomPaint(
                          size: size,
                          painter: _Painter(this, size),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ]),
    );
  }

  Future<void> _tap(Offset p) async {
    if (_tool == ATool.number) {
      setState(() => _shapes.add(Shape(ATool.number, p, p, color: _color, text: '${_nextNumber++}')));
    } else if (_tool == ATool.text) {
      final t = await promptText(context, tr('Texte', 'Text'));
      if (t != null && t.isNotEmpty) setState(() => _shapes.add(Shape(ATool.text, p, p, color: _color, text: t)));
    }
  }

  Widget _toolbar() {
    final tools = <(ATool, IconData, String)>[
      (ATool.arrow, Icons.north_east, tr('Flèche', 'Arrow')),
      (ATool.rect, Icons.crop_square, tr('Cadre', 'Box')),
      (ATool.circle, Icons.circle_outlined, tr('Cercle', 'Circle')),
      (ATool.text, Icons.title, tr('Texte', 'Text')),
      (ATool.number, Icons.looks_one_outlined, tr('Numéro', 'Number')),
      (ATool.highlight, Icons.highlight, tr('Surligner', 'Highlight')),
      (ATool.blur, Icons.blur_on, tr('Flouter', 'Blur')),
      (ATool.crop, Icons.crop, tr('Recadrer', 'Crop')),
    ];
    return Material(
      elevation: 2,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(children: [
          for (final t in tools)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ChoiceChip(avatar: Icon(t.$2, size: 18), label: Text(t.$3), selected: _tool == t.$1, onSelected: (_) => setState(() => _tool = t.$1)),
            ),
          const VerticalDivider(),
          for (final c in _palette)
            GestureDetector(
              onTap: () => setState(() => _color = c),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(width: _color == c ? 3 : 1, color: _color == c ? Theme.of(context).colorScheme.primary : Colors.grey)),
              ),
            ),
          const SizedBox(width: 8),
          SizedBox(width: 140, child: Slider(min: 2, max: 12, value: _width, onChanged: (v) => setState(() => _width = v))),
        ]),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  final _AnnotateScreenState st;
  final Size box;
  _Painter(this.st, this.box);
  @override
  void paint(Canvas canvas, Size size) {
    final full = st._rotSize;
    canvas.save();
    canvas.scale(size.width / full.width, size.height / full.height);
    st._paintAll(canvas, full);
    canvas.restore();
    // Zone de recadrage
    final c = st._drawing?.tool == ATool.crop ? Rect.fromPoints(st._drawing!.a, st._drawing!.b) : st._crop;
    final r = Rect.fromLTRB(c.left * size.width, c.top * size.height, c.right * size.width, c.bottom * size.height);
    final shade = Paint()..color = Colors.black54;
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()..addRect(r);
    canvas.drawPath(Path.combine(PathOperation.difference, outer, inner), shade);
    canvas.drawRect(r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

Uint8List _toJpeg(Uint8List png) {
  final d = img.decodePng(png)!;
  return Uint8List.fromList(img.encodeJpg(d, quality: 90));
}

String annotationsSummary(Entity p) {
  final a = p.data['annotations'];
  if (a is! Map) return '';
  return jsonEncode({'shapes': (a['shapes'] as List?)?.length ?? 0});
}

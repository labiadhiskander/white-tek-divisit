import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../domain/options.dart';
import '../../data/entity.dart';
import '../../services/security/security_service.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';

bool _pdfInit = false;

/// Document : métadonnées, visualisation PDF / image, repères positionnés sur plan.
class DocumentScreen extends StatefulWidget {
  final String documentId;
  const DocumentScreen({super.key, required this.documentId});
  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  PdfDocument? _pdf;
  int _page = 0;
  ui.Image? _image;
  String? _err;
  bool _loading = true;
  bool _placing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading && _image == null && _err == null) _load();
  }

  Future<void> _load() async {
    final s = AppServices.of(context);
    final d = await s.repo.get(widget.documentId);
    if (d == null) return;
    final name = d.s('fileName').toLowerCase();
    try {
      final data = await s.media.bytes(d.s('sha'));
      if (data == null) throw StateError(tr('Fichier absent de cet appareil (synchronisation en attente ?)', 'File missing on this device (sync pending?)'));
      if (name.endsWith('.pdf')) {
        if (!_pdfInit) {
          await pdfrxFlutterInitialize();
          _pdfInit = true;
        }
        _pdf = await PdfDocument.openData(data, sourceName: d.s('sha'));
        await _render();
      } else if (RegExp(r'\.(jpe?g|png)$').hasMatch(name)) {
        final codec = await ui.instantiateImageCodec(data);
        _image = (await codec.getNextFrame()).image;
      }
    } catch (e) {
      _err = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _render() async {
    final page = _pdf!.pages[_page];
    const target = 2400.0;
    final scale = target / (page.width > page.height ? page.width : page.height);
    final w = page.width * scale, h = page.height * scale;
    final img = await page.render(fullWidth: w, fullHeight: h, width: w.round(), height: h.round(), backgroundColor: 0xFFFFFFFF);
    if (img == null) return;
    final ui.Image out = await img.createImage();
    img.dispose();
    _image?.dispose();
    _image = out;
    if (mounted) setState(() {});
  }

  Future<void> _goto(int p) async {
    setState(() => _page = p);
    await _render();
  }

  @override
  void dispose() {
    _pdf?.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _addPin(Entity doc, Offset rel) async {
    final s = AppServices.of(context);
    final label = await promptText(context, tr('Libellé du repère', 'Pin label'));
    if (label == null) return;
    final n = await s.repo.nextNumber('plan_pin', 'R', projectId: doc.projectId, width: 2);
    await s.repo.create('plan_pin', {'number': n, 'label': label, 'page': _page, 'x': rel.dx, 'y': rel.dy}, parentId: doc.id, projectId: doc.projectId, visitId: doc.visitId);
    setState(() => _placing = false);
  }

  Future<void> _editPin(Entity pin) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => Padding(
          padding: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.viewInsetsOf(c).bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            EntityForm(entity: pin, readOnly: !AppServices.of(context).security.can(Perm.edit)),
            Row(children: [
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  await AppServices.of(context).repo.softDelete(pin.id);
                  if (c.mounted) Navigator.pop(c);
                },
                icon: const Icon(Icons.delete_outline),
                label: Text(tr('Supprimer le repère', 'Delete pin')),
              ),
            ]),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(widget.documentId),
      builder: (context, snap) {
        final d = snap.data;
        if (d == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final canEdit = s.security.can(Perm.edit);
        Widget viewer;
        if (_loading) {
          viewer = const Center(child: CircularProgressIndicator());
        } else if (_image == null) {
          viewer = EmptyState(Icons.insert_drive_file_outlined, _err ?? tr('Aperçu non disponible pour ce format (DWG, IFC, DOCX…). Utilisez « Ouvrir / partager ».', 'No preview for this format (DWG, IFC, DOCX…). Use "Open / share".'));
        } else {
          final img = _image!;
          viewer = StreamBuilder<List<Entity>>(
            stream: s.repo.watchList(type: 'plan_pin', parentId: d.id),
            builder: (c, ps) {
              final pins = (ps.data ?? const <Entity>[]).where((p) => ((p.data['page'] as num?)?.toInt() ?? 0) == _page).toList();
              return InteractiveViewer(
                maxScale: 8,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: img.width / img.height,
                    child: LayoutBuilder(
                      builder: (c, box) => GestureDetector(
                        onTapUp: _placing && canEdit ? (e) => _addPin(d, Offset(e.localPosition.dx / box.maxWidth, e.localPosition.dy / box.maxHeight)) : null,
                        child: Stack(children: [
                          Positioned.fill(child: RawImage(image: img, fit: BoxFit.fill)),
                          for (final p in pins)
                            Positioned(
                              left: ((p.data['x'] as num?)?.toDouble() ?? 0) * box.maxWidth - 14,
                              top: ((p.data['y'] as num?)?.toDouble() ?? 0) * box.maxHeight - 28,
                              child: Tooltip(
                                message: '${p.ref} ${p.s('label')}',
                                child: InkWell(
                                  onTap: () => _editPin(p),
                                  child: Column(children: [
                                    const Icon(Icons.location_on, color: kRed, size: 28),
                                    Container(color: Colors.white70, padding: const EdgeInsets.symmetric(horizontal: 2), child: Text(p.ref, style: const TextStyle(fontSize: 10, color: Colors.black))),
                                  ]),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        }
        final pages = _pdf?.pages.length ?? 0;
        return Scaffold(
          appBar: AppBar(
            title: Text(d.title, overflow: TextOverflow.ellipsis),
            actions: [
              if (_image != null && canEdit)
                IconButton(
                  isSelected: _placing,
                  tooltip: tr('Placer un repère (touchez le plan)', 'Place a pin (tap the drawing)'),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  onPressed: () => setState(() => _placing = !_placing),
                ),
              IconButton(
                tooltip: tr('Ouvrir / partager', 'Open / share'),
                icon: const Icon(Icons.ios_share),
                onPressed: () async {
                  final b = await s.media.bytes(d.s('sha'));
                  if (b != null && context.mounted) await saveOrShare(context, d.s('fileName'), b);
                },
              ),
              IconButton(
                tooltip: tr('Propriétés', 'Properties'),
                icon: const Icon(Icons.info_outline),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  showDragHandle: true,
                  builder: (c) => Padding(padding: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.viewInsetsOf(c).bottom + 16), child: SingleChildScrollView(child: EntityForm(entity: d, readOnly: !canEdit))),
                ),
              ),
              EntityMenu(d, allowDuplicate: false, onDeleted: () => Navigator.of(context).maybePop()),
            ],
          ),
          body: Column(children: [
            if (_placing) MaterialBanner(content: Text(tr('Touchez le plan pour positionner le repère.', 'Tap the drawing to place the pin.')), actions: [TextButton(onPressed: () => setState(() => _placing = false), child: Text(tr('Annuler', 'Cancel')))]),
            Expanded(child: viewer),
            if (pages > 1)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(onPressed: _page > 0 ? () => _goto(_page - 1) : null, icon: const Icon(Icons.chevron_left)),
                Text('${_page + 1} / $pages'),
                IconButton(onPressed: _page < pages - 1 ? () => _goto(_page + 1) : null, icon: const Icon(Icons.chevron_right)),
              ]),
          ]),
        );
      },
    );
  }
}

import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../widgets/files.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/security/security_service.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import 'annotate_screen.dart';

class PhotoViewer extends StatefulWidget {
  final String photoId;
  const PhotoViewer({super.key, required this.photoId});
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  bool _showOriginal = false;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(widget.photoId),
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final annotated = p.s('annotatedSha').isNotEmpty;
        final sha = annotated && !_showOriginal ? p.s('annotatedSha') : p.s('sha');
        final image = FutureBuilder<Uint8List?>(
          future: s.media.bytes(sha),
          builder: (c, f) => f.data == null
              ? const Center(child: Icon(Icons.image_not_supported_outlined, size: 64, color: Colors.white54))
              : InteractiveViewer(maxScale: 8, child: Center(child: Image.memory(f.data!, fit: BoxFit.contain, gaplessPlayback: true))),
        );
        final meta = ListView(padding: const EdgeInsets.all(16), children: [
          Text('${p.ref} — ${p.s('takenAt').replaceAll('T', ' ')}', style: Theme.of(context).textTheme.titleMedium),
          if (p.s('device').isNotEmpty) Text('${tr('Appareil', 'Device')} : ${p.s('device')}', style: Theme.of(context).textTheme.bodySmall),
          if (p.data['gps'] is Map) Text('GPS : ${(p.data['gps']['lat'] as num).toStringAsFixed(5)}, ${(p.data['gps']['lon'] as num).toStringAsFixed(5)}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          EntityForm(entity: p, columns: 1),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              icon: const Icon(Icons.draw_outlined),
              label: Text(tr('Annoter', 'Annotate')),
              onPressed: s.security.can(Perm.edit) ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => AnnotateScreen(photo: p))) : null,
            ),
            if (annotated)
              OutlinedButton.icon(
                icon: Icon(_showOriginal ? Icons.layers : Icons.layers_clear),
                label: Text(_showOriginal ? tr('Voir l\'annotée', 'Show annotated') : tr('Voir l\'originale', 'Show original')),
                onPressed: () => setState(() => _showOriginal = !_showOriginal),
              ),
            if (p.visitId != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.report_problem_outlined),
                label: Text(tr('Créer une anomalie', 'Create issue')),
                onPressed: () async {
                  final visit = await s.repo.get(p.visitId!);
                  if (visit == null) return;
                  final a = await s.visits.createAnomaly(visit, {'description': p.s('observation').isNotEmpty ? p.s('observation') : p.s('caption'), 'beforePhotos': [p.id]}, roomId: p.roomId, lotCode: p.lotCode);
                  await s.repo.update(p.id, set: {'anomalyId': a.id});
                  if (context.mounted) toast(context, '${tr('Anomalie créée', 'Issue created')} ${a.ref}');
                },
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.share_outlined),
              label: Text(tr('Partager', 'Share')),
              onPressed: () async {
                final data = await s.media.bytes(sha);
                final info = await s.media.info(sha);
                if (data != null && context.mounted) await saveOrShare(context, info?.fileName ?? '$sha.jpg', data, mime: info?.mime ?? 'image/jpeg');
              },
            ),
            if (s.security.can(Perm.delete))
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: kRed),
                icon: const Icon(Icons.delete_outline),
                label: Text(tr('Supprimer', 'Delete')),
                onPressed: () async {
                  if (await confirm(context, tr('Supprimer la photographie ?', 'Delete photo?'), tr('Elle sera placée dans la corbeille (restauration possible).', 'It will be moved to the trash (can be restored).'), danger: true)) {
                    await s.repo.softDelete(p.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
          ]),
        ]);
        final viewer = Container(color: Colors.black, child: image);
        return Scaffold(
          appBar: AppBar(title: Text('${tr('Photographie', 'Photo')} ${p.ref}')),
          body: isWide(context)
              ? Row(children: [Expanded(flex: 3, child: viewer), SizedBox(width: 400, child: meta)])
              : Column(children: [SizedBox(height: MediaQuery.sizeOf(context).height * 0.42, child: viewer), Expanded(child: meta)]),
        );
      },
    );
  }
}

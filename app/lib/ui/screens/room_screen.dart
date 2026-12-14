import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/photos.dart';
import '../widgets/scanner.dart';
import 'project_screen.dart';

/// Fiche d'un local : caractéristiques, équipements, photos, documents, historique des contrôles.
class RoomScreen extends StatelessWidget {
  final String roomId;
  const RoomScreen({super.key, required this.roomId});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(roomId),
      builder: (context, snap) {
        final r = snap.data;
        if (r == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final canEdit = s.security.can(Perm.edit);
        final l = double.tryParse(r.s('length').replaceAll(',', '.'));
        final w = double.tryParse(r.s('width').replaceAll(',', '.'));
        final h = double.tryParse(r.s('height').replaceAll(',', '.'));
        return Scaffold(
          appBar: AppBar(title: Text(r.title), actions: [EntityMenu(r, onDeleted: () => Navigator.of(context).maybePop())]),
          floatingActionButton: canEdit
              ? FloatingActionButton.extended(
                  onPressed: () async {
                    final e = await createEntityDialog(context, 'equipment', parentId: r.id, projectId: r.projectId, roomId: r.id);
                    if (e != null && context.mounted) await openEntity(context, e);
                  },
                  icon: const Icon(Icons.precision_manufacturing_outlined),
                  label: Text(tr('Équipement', 'Equipment')),
                )
              : null,
          body: ListView(padding: const EdgeInsets.all(12), children: [
            SectionCard(
              title: tr('Caractéristiques', 'Characteristics'),
              icon: Icons.meeting_room_outlined,
              actions: [
                if (canEdit && l != null && w != null)
                  TextButton(
                    onPressed: () => s.repo.update(r.id, set: {
                      'area': (l * w).toStringAsFixed(2),
                      if (h != null) 'volume': (l * w * h).toStringAsFixed(2),
                    }),
                    child: Text(tr('Calculer S / V', 'Compute A / V')),
                  ),
              ],
              child: EntityForm(entity: r, readOnly: !canEdit),
            ),
            SectionCard(title: tr('Photographies', 'Photos'), icon: Icons.photo_library_outlined, child: PhotoStrip(PhotoTarget(parentId: r.id, projectId: r.projectId, roomId: r.id, defaultCaption: r.title))),
            SectionCard(
              title: tr('Équipements', 'Equipment'),
              icon: Icons.precision_manufacturing_outlined,
              actions: [
                IconButton(
                  tooltip: tr('Retrouver par QR / code-barres', 'Find by QR / barcode'),
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final code = await scanCode(context);
                    if (code == null || !context.mounted) return;
                    final all = await s.repo.list(type: 'equipment', projectId: r.projectId);
                    final hit = all.where((e) => e.s('barcode') == code || e.s('tag') == code || e.s('serial') == code).toList();
                    if (!context.mounted) return;
                    if (hit.isEmpty) return toast(context, tr('Aucun équipement avec ce code.', 'No equipment with this code.'));
                    await openEntity(context, hit.first);
                  },
                ),
              ],
              child: LiveEntityList(
                stream: s.repo.watchList(type: 'equipment', parentId: r.id),
                filter: false,
                shrink: true,
                emptyText: tr('Aucun équipement inventorié.', 'No equipment recorded.'),
                itemBuilder: (c, e) => EntityTile(e, subtitle: [e.s('manufacturer'), e.s('model'), optLabel(conditionStates, e.s('condition'))].where((x) => x.isNotEmpty).join(' · '), onTap: () => openEntity(c, e)),
              ),
            ),
            SectionCard(
              title: tr('Documents', 'Documents'),
              icon: Icons.attach_file,
              actions: [if (canEdit) IconButton(icon: const Icon(Icons.add), onPressed: () => addDocuments(context, parentId: r.id, projectId: r.projectId, roomId: r.id))],
              child: LiveEntityList(
                stream: s.repo.watchList(type: 'document', parentId: r.id),
                filter: false,
                shrink: true,
                emptyText: tr('Aucun document.', 'No document.'),
                itemBuilder: (c, d) => EntityTile(d, onTap: () => openEntity(c, d)),
              ),
            ),
            SectionCard(
              title: tr('Réserves du local', 'Room punch items'),
              icon: Icons.report_problem_outlined,
              child: LiveEntityList(
                stream: s.repo.watchList(type: 'anomaly', roomId: r.id),
                filter: false,
                shrink: true,
                emptyText: tr('Aucune réserve.', 'No punch item.'),
                itemBuilder: (c, a) => EntityTile(a, onTap: () => openEntity(c, a)),
              ),
            ),
          ]),
        );
      },
    );
  }
}

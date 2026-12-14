import 'dart:convert';

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/ai/ai_service.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/ai_assist.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/photos.dart';
import '../widgets/scanner.dart';
import 'projects_screen.dart';

/// Enfants affichés sous la fiche pour chaque type de la hiérarchie.
const _children = <String, String>{
  'client': 'project',
  'site': 'building',
  'building': 'level',
  'level': 'room',
};

/// Fiche générique : formulaire piloté par le schéma + éléments enfants + photos.
class EntityDetailScreen extends StatelessWidget {
  final String entityId;
  const EntityDetailScreen({super.key, required this.entityId});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(entityId),
      builder: (context, snap) {
        final e = snap.data;
        if (e == null) {
          return Scaffold(appBar: AppBar(), body: snap.connectionState == ConnectionState.waiting ? const Center(child: CircularProgressIndicator()) : EmptyState(Icons.delete_outline, tr('Élément supprimé ou introuvable.', 'Item deleted or not found.')));
        }
        final def = typeDef(e.type);
        final childType = _children[e.type];
        final readOnly = !s.security.can(e.type == 'standard' || e.type == 'phrase' || e.type == 'lot_def' || e.type == 'room_type' || e.type == 'checklist' || e.type == 'visit_template' || e.type == 'instrument' ? Perm.manageLibrary : Perm.edit);
        return Scaffold(
          appBar: AppBar(
            title: Text('${def.label} — ${e.title.isEmpty ? e.ref : e.title}', overflow: TextOverflow.ellipsis),
            actions: [
              if (e.type == 'equipment' && !readOnly) ...[
                IconButton(tooltip: tr('Scanner QR / code-barres', 'Scan QR / barcode'), icon: const Icon(Icons.qr_code_scanner), onPressed: () => _scan(context, e)),
                IconButton(tooltip: tr('Lire la plaque signalétique (IA, validation manuelle)', 'Read nameplate (AI, manual validation)'), icon: const Icon(Icons.document_scanner_outlined), onPressed: () => _nameplate(context, e)),
              ],
              EntityMenu(e, onDeleted: () => Navigator.of(context).maybePop()),
            ],
          ),
          floatingActionButton: childType == null || readOnly
              ? null
              : FloatingActionButton.extended(
                  onPressed: () async {
                    if (childType == 'project') {
                      await newProjectFlow(context, client: e);
                      return;
                    }
                    final c = await createEntityDialog(context, childType, parentId: e.id, projectId: e.projectId);
                    if (c != null && context.mounted) await openEntity(context, c);
                  },
                  icon: const Icon(Icons.add),
                  label: Text(typeDef(childType).label),
                ),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            if (e.b('demo')) Card(color: kOrange.withValues(alpha: 0.12), child: ListTile(leading: const Icon(Icons.info_outline), title: Text(tr('Données de démonstration fictives', 'Fictitious demonstration data')))),
            SectionCard(title: tr('Fiche', 'Details'), icon: Icons.edit_note, child: EntityForm(entity: e, readOnly: readOnly)),
            if (e.type == 'equipment' || e.type == 'anomaly' || e.type == 'site' || e.type == 'building')
              SectionCard(
                title: tr('Photographies', 'Photos'),
                icon: Icons.photo_library_outlined,
                child: PhotoStrip(PhotoTarget(parentId: e.id, projectId: e.projectId, visitId: e.visitId, roomId: e.roomId, lotCode: e.lotCode, defaultCaption: e.title)),
              ),
            if (e.type == 'anomaly') _BeforeAfter(e),
            if (childType != null)
              SectionCard(
                title: typeDef(childType).plural,
                icon: Icons.account_tree_outlined,
                child: LiveEntityList(
                  stream: s.repo.watchList(type: childType, parentId: e.id),
                  filter: false,
                  shrink: true,
                  emptyText: tr('Aucun élément.', 'No item.'),
                  itemBuilder: (c, x) => EntityTile(x, onTap: () => openEntity(c, x)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('${tr('Version', 'Version')} ${e.version} · ${tr('modifié le', 'updated')} ${fmtDateTime(e.updatedAt)} · ${e.syncState}', style: Theme.of(context).textTheme.bodySmall),
            ),
          ]),
        );
      },
    );
  }

  Future<void> _scan(BuildContext context, Entity e) async {
    final v = await scanCode(context);
    if (v == null || v.isEmpty || !context.mounted) return;
    await AppServices.of(context).repo.update(e.id, set: {'barcode': v});
    if (context.mounted) toast(context, '${tr('Code enregistré', 'Code saved')} : $v');
  }

  /// Lecture assistée de plaque signalétique : photo → IA (si activée et consentie) → validation champ par champ.
  Future<void> _nameplate(BuildContext context, Entity e) async {
    final s = AppServices.of(context);
    Entity? photo;
    await capturePhotos(context, PhotoTarget(parentId: e.id, projectId: e.projectId, roomId: e.roomId, defaultCaption: tr('Plaque signalétique', 'Nameplate'), onSaved: (p) async => photo = p));
    if (photo == null || !context.mounted) return;
    final img = await s.media.reportImage(photo!.s('sha'), maxSide: 1600, quality: 85);
    if (!context.mounted) return;
    final raw = await aiAssist(context, AiTask.nameplate, tr('Plaque signalétique de l\'équipement', 'Equipment nameplate'), image: img);
    if (raw == null || !context.mounted) {
      if (context.mounted) toast(context, tr('Photo enregistrée. Saisissez les données de la plaque manuellement.', 'Photo saved. Enter nameplate data manually.'));
      return;
    }
    Map<String, dynamic> m;
    try {
      final start = raw.indexOf('{');
      final end = raw.lastIndexOf('}');
      m = jsonDecode(raw.substring(start, end + 1)) as Map<String, dynamic>;
    } catch (_) {
      toast(context, tr('Réponse illisible : saisie manuelle requise.', 'Unreadable answer: manual entry required.'), error: true);
      return;
    }
    const keys = ['manufacturer', 'model', 'serial', 'year', 'power', 'capacity'];
    final accept = {for (final k in keys) if (m[k] != null && '${m[k]}'.isNotEmpty) k: true};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text(tr('Valider les valeurs lues', 'Validate read values')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Cochez uniquement les valeurs vérifiées sur la plaque.', 'Tick only values checked against the plate.'), style: const TextStyle(fontStyle: FontStyle.italic)),
            for (final k in accept.keys)
              CheckboxListTile(
                value: accept[k],
                onChanged: (v) => setSt(() => accept[k] = v ?? false),
                title: Text('${typeDef('equipment').field(k)?.label ?? k} : ${m[k]}'),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Appliquer', 'Apply'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final set = <String, dynamic>{for (final k in accept.keys) if (accept[k] == true) k: k == 'year' ? int.tryParse('${m[k]}') ?? '${m[k]}' : '${m[k]}'};
    set['nameplateReadBy'] = 'ia_validee';
    await s.repo.update(e.id, set: set);
  }
}

class _BeforeAfter extends StatelessWidget {
  final Entity a;
  const _BeforeAfter(this.a);
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    Widget col(String key, String label) {
      final ids = a.strings(key);
      return Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final id in ids)
              FutureBuilder<Entity?>(
                future: s.repo.get(id),
                builder: (c, snap) => snap.data == null
                    ? const SizedBox.shrink()
                    : InkWell(onTap: () => openEntity(c, snap.data!), child: PhotoThumb(snap.data!.s('annotatedSha').isEmpty ? snap.data!.s('sha') : snap.data!.s('annotatedSha'), size: 96)),
              ),
            IconButton.outlined(
              tooltip: label,
              icon: const Icon(Icons.add_a_photo_outlined),
              onPressed: () => capturePhotos(
                context,
                PhotoTarget(
                  parentId: a.id,
                  projectId: a.projectId,
                  visitId: a.visitId,
                  roomId: a.roomId,
                  lotCode: a.lotCode,
                  defaultCaption: '${a.ref} — $label',
                  onSaved: (p) async {
                    final cur = await s.repo.get(a.id);
                    await s.repo.update(a.id, set: {key: [...?cur?.strings(key), p.id]});
                  },
                ),
              ),
            ),
          ]),
        ]),
      );
    }

    return SectionCard(
      title: tr('Suivi avant / après', 'Before / after follow-up'),
      icon: Icons.compare,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [col('beforePhotos', tr('Avant', 'Before')), const SizedBox(width: 12), col('afterPhotos', tr('Après (levée)', 'After (cleared)'))]),
    );
  }
}

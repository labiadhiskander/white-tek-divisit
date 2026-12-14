import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/security/security_service.dart';
import '../../services/visit_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/photos.dart';

/// Fiche complète d'un point de contrôle (feuille modale).
Future<void> showCheckpointSheet(BuildContext context, Entity visit, Entity cp) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => FractionallySizedBox(heightFactor: 0.92, child: _CheckpointSheet(visit: visit, cpId: cp.id)),
    );

class _CheckpointSheet extends StatelessWidget {
  final Entity visit;
  final String cpId;
  const _CheckpointSheet({required this.visit, required this.cpId});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(cpId),
      builder: (context, snap) {
        final cp = snap.data;
        if (cp == null) return const Center(child: CircularProgressIndicator());
        final measured = double.tryParse(cp.s('measuredValue').replaceAll(',', '.'));
        final sug = ThresholdEval.evaluate(measured, cp.s('expected'));
        return Padding(
          padding: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ListView(children: [
            Row(children: [
              Expanded(child: Text('${cp.ref} — ${cp.s('description')}', style: Theme.of(context).textTheme.titleMedium)),
              CameraButton(PhotoTarget(parentId: cp.id, visitId: visit.id, projectId: visit.projectId, roomId: cp.roomId, lotCode: cp.lotCode, links: {'checkpointId': cp.id}, defaultCaption: cp.s('description'))),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in checkResults)
                ChoiceChip(
                  label: Text(o.label),
                  selected: cp.status == o.code,
                  selectedColor: o.color?.withValues(alpha: 0.25),
                  onSelected: canEdit ? (_) => s.repo.update(cp.id, set: {'result': o.code}) : null,
                ),
            ]),
            if (sug != ThresholdSuggestion.none)
              Card(
                color: (sug == ThresholdSuggestion.within ? kGreen : kOrange).withValues(alpha: 0.12),
                child: ListTile(
                  leading: Icon(sug == ThresholdSuggestion.within ? Icons.info_outline : Icons.warning_amber, color: sug == ThresholdSuggestion.within ? kGreen : kOrange),
                  title: Text(suggestionLabel(sug)),
                  subtitle: Text(tr('Proposition uniquement : le résultat reste à confirmer par l\'intervenant.', 'Suggestion only: the result must be confirmed by the inspector.')),
                ),
              ),
            const SizedBox(height: 8),
            PhotoStrip(PhotoTarget(parentId: cp.id, visitId: visit.id, projectId: visit.projectId, roomId: cp.roomId, lotCode: cp.lotCode, links: {'checkpointId': cp.id}, defaultCaption: cp.s('description'))),
            const SizedBox(height: 8),
            EntityForm(entity: cp, readOnly: !canEdit, exclude: const {'result'}),
            const SizedBox(height: 8),
            if (canEdit)
              Wrap(spacing: 8, children: [
                FutureBuilder<List<Entity>>(
                  future: s.repo.list(type: 'anomaly', visitId: visit.id),
                  builder: (c, an) {
                    final linked = (an.data ?? const <Entity>[]).where((a) => a.s('checkpointId') == cp.id).toList();
                    if (linked.isNotEmpty) {
                      return OutlinedButton.icon(onPressed: () => openEntity(context, linked.first), icon: const Icon(Icons.report_problem_outlined), label: Text('${tr('Réserve', 'Punch item')} ${linked.first.ref}'));
                    }
                    return FilledButton.tonalIcon(
                      onPressed: () async {
                        final a = await s.visits.anomalyFromCheckpoint(visit, cp);
                        // Les photos du point de contrôle deviennent les photos « avant ».
                        final photos = await s.repo.list(type: 'photo', parentId: cp.id);
                        if (photos.isNotEmpty) await s.repo.update(a.id, set: {'beforePhotos': [for (final p in photos) p.id]});
                        if (context.mounted) toast(context, '${tr('Réserve créée', 'Punch item created')} : ${a.ref}');
                      },
                      icon: const Icon(Icons.add_alert_outlined),
                      label: Text(tr('Créer une réserve', 'Create punch item')),
                    );
                  },
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final m = await s.visits.createMeasurement(visit, {
                      'label': cp.s('description'),
                      'value': measured,
                      'unit': cp.s('unit'),
                      'expected': cp.s('expected'),
                      'checkpointId': cp.id,
                    }, roomId: cp.roomId, lotCode: cp.lotCode);
                    if (context.mounted) toast(context, '${tr('Relevé créé', 'Measurement created')} : ${m.ref}');
                  },
                  icon: const Icon(Icons.straighten),
                  label: Text(tr('Enregistrer comme relevé', 'Save as measurement')),
                ),
              ]),
            const SizedBox(height: 24),
          ]),
        );
      },
    );
  }
}

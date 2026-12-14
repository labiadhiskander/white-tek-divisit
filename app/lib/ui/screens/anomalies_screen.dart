import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../domain/options.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';

/// Registre global des réserves / anomalies (tous projets).
class AnomaliesScreen extends StatelessWidget {
  const AnomaliesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Registre des réserves', 'Punch list register'))),
        body: const AnomaliesView(),
      );
}

/// Liste filtrable des réserves (projet, visite ou global).
class AnomaliesView extends StatefulWidget {
  final String? projectId;
  final String? visitId;
  const AnomaliesView({super.key, this.projectId, this.visitId});
  @override
  State<AnomaliesView> createState() => _AnomaliesViewState();
}

class _AnomaliesViewState extends State<AnomaliesView> {
  bool _openOnly = true;
  String? _crit;

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    return Scaffold(
      floatingActionButton: widget.visitId != null && canEdit
          ? FloatingActionButton.extended(
              heroTag: 'anomaly',
              onPressed: () async {
                final v = await s.repo.get(widget.visitId!);
                if (v == null || !context.mounted) return;
                final d = await promptText(context, tr('Description de la réserve', 'Punch item description'), multiline: true);
                if (d == null || d.trim().isEmpty) return;
                final a = await s.visits.createAnomaly(v, {'description': d.trim()});
                if (context.mounted) await openEntity(context, a);
              },
              icon: const Icon(Icons.add_alert_outlined),
              label: Text(tr('Réserve', 'Punch item')),
            )
          : null,
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            FilterChip(label: Text(tr('Non levées uniquement', 'Open only')), selected: _openOnly, onSelected: (v) => setState(() => _openOnly = v)),
            const SizedBox(width: 6),
            for (final c in criticalities)
              Padding(padding: const EdgeInsets.only(right: 6), child: FilterChip(label: Text(c.label), selected: _crit == c.code, onSelected: (v) => setState(() => _crit = v ? c.code : null))),
            if (widget.projectId != null)
              TextButton.icon(
                onPressed: () async {
                  final b = await runBusy(context, 'Excel…', () async => (await s.exporter()).reservesXlsx(widget.projectId!));
                  if (b != null && context.mounted) await saveOrShare(context, 'registre_reserves.xlsx', b, mime: mimeTypes['xlsx']!);
                },
                icon: const Icon(Icons.table_view_outlined),
                label: const Text('Excel'),
              ),
          ]),
        ),
        Expanded(
          child: LiveEntityList(
            stream: s.repo.watchList(type: 'anomaly', projectId: widget.projectId, visitId: widget.visitId),
            where: (a) => (!_openOnly || openAnomalyStatuses.contains(a.status)) && (_crit == null || a.criticality == _crit),
            sort: (a, b) {
              final c = criticalityRank(a.criticality).compareTo(criticalityRank(b.criticality));
              return c != 0 ? c : a.ref.compareTo(b.ref);
            },
            emptyIcon: Icons.verified_outlined,
            emptyText: tr('Aucune réserve.', 'No punch item.'),
            itemBuilder: (c, a) => EntityTile(
              a,
              leading: Icon(Icons.report_problem_outlined, color: optColor(criticalities, a.criticality)),
              subtitle: [if (a.lotCode != null) a.lotCode!, if (a.s('responsible').isNotEmpty) a.s('responsible'), if (a.s('dueDate').isNotEmpty) '${tr('échéance', 'due')} ${fmtIsoDate(a.s('dueDate'))}'].join(' · '),
              onTap: () => openEntity(c, a),
            ),
          ),
        ),
      ]),
    );
  }
}

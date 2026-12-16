import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/report/export_service.dart';
import '../../services/security/security_service.dart';
import '../app.dart';
import '../nav.dart';
import '../widgets/common.dart';
import 'projects_screen.dart';
import 'visits_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<_Dash> _f;
  bool _init = false;
  StreamSubscription<void>? _changes;
  Timer? _debounce;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_init) {
      _init = true;
      _f = _load();
      // Rafraîchit le tableau de bord quand des données arrivent (synchronisation, autre écran).
      final repo = AppServices.of(context).repo;
      _rev = repo.revision..addListener(_schedule);
      _changes = repo.db.tableUpdates(TableUpdateQuery.onTable(repo.db.entities)).listen((_) => _schedule());
    }
  }

  ValueNotifier<int>? _rev;

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _f = _load());
    });
  }

  @override
  void dispose() {
    _rev?.removeListener(_schedule);
    _changes?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  Future<_Dash> _load() async {
    final s = AppServices.of(context);
    final stats = await dashboardStats(s.repo);
    final recent = await s.repo.recent(limit: 14);
    final storage = await s.media.totalSize();
    final peers = await s.repo.db.select(s.repo.db.syncPeers).get();
    final upcoming = (await s.repo.list(type: 'visit')).where((v) => v.status != 'terminee').toList()
      ..sort((a, b) => a.s('date').compareTo(b.s('date')));
    final demo = (await s.repo.list(type: 'project')).any((p) => p.b('demo'));
    return _Dash(stats, recent, storage, peers.isEmpty ? 0 : peers.map((p) => p.lastSyncAt).reduce((a, b) => a > b ? a : b), upcoming.take(6).toList(), demo);
  }

  Future<void> _refresh() async {
    setState(() => _f = _load());
    await _f;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Tableau de bord', 'Dashboard')),
        actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: tr('Actualiser', 'Refresh'))],
      ),
      body: FutureBuilder<_Dash>(
        future: _f,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          final st = d.stats;
          final cols = MediaQuery.sizeOf(context).width >= 1200 ? 4 : (isMedium(context) ? 3 : 2);
          void goTab(int i) => HomeShell.selected.value = i;
          final kpis = <Widget>[
            KpiTile(tr('Clients', 'Clients'), st['clients']!, Icons.business, onTap: () => goTab(1)),
            KpiTile(tr('Projets', 'Projects'), st['projects']!, Icons.folder_outlined, onTap: () => goTab(1)),
            KpiTile(tr('Visites en cours', 'Visits in progress'), st['visitsInProgress']!, Icons.directions_walk, color: kOrange, onTap: () => goTab(2)),
            KpiTile(tr('Visites terminées', 'Completed visits'), st['visitsDone']!, Icons.task_alt, color: kGreen, onTap: () => goTab(2)),
            KpiTile(tr('Rapports à valider', 'Reports to validate'), st['reportsPending']!, Icons.pending_actions, color: kPurple),
            KpiTile(tr('Rapports validés', 'Validated reports'), st['reportsValidated']!, Icons.verified_outlined, color: kGreen),
            KpiTile(tr('Réserves ouvertes', 'Open punch items'), st['reservesOpen']!, Icons.report_problem_outlined, color: kOrange, onTap: () => goTab(3)),
            KpiTile(tr('Points critiques', 'Critical items'), st['critical']!, Icons.warning_amber, color: kRed, onTap: () => goTab(3)),
            KpiTile(tr('Photographies', 'Photos'), st['photos']!, Icons.photo_library_outlined),
            KpiTile(tr('Éléments à synchroniser', 'Items to sync'), st['pendingSync']!, Icons.sync_problem, color: kBlue, onTap: s.security.can(Perm.sync) ? () => goTab(5) : null),
          ];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (d.demo)
                Card(
                  color: kOrange.withValues(alpha: 0.12),
                  child: ListTile(
                    leading: const Icon(Icons.info_outline, color: kOrange),
                    title: Text(tr('Des données de démonstration FICTIVES sont présentes.', 'FICTITIOUS demonstration data is present.')),
                    subtitle: Text(tr('Elles sont signalées comme telles et peuvent être supprimées (Paramètres › Données de démonstration).', 'They are labelled as such and can be deleted (Settings › Demo data).')),
                  ),
                ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => newProjectFlow(context), icon: const Icon(Icons.create_new_folder_outlined), label: Text(tr('Nouveau projet', 'New project'))),
                FilledButton.tonalIcon(onPressed: () => newVisitFlow(context), icon: const Icon(Icons.add_task), label: Text(tr('Nouvelle visite', 'New visit'))),
                OutlinedButton.icon(onPressed: () => newClientFlow(context), icon: const Icon(Icons.business), label: Text(tr('Nouveau client', 'New client'))),
              ]),
              const SizedBox(height: 12),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisExtent: 104, mainAxisSpacing: 4, crossAxisSpacing: 4),
                children: kpis,
              ),
              const SizedBox(height: 8),
              Flex(
                direction: isWide(context) ? Axis.horizontal : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _wrap(
                    context,
                    SectionCard(
                      title: tr('Visites à venir / en cours', 'Upcoming / ongoing visits'),
                      icon: Icons.event_note,
                      child: d.upcoming.isEmpty
                          ? Text(tr('Aucune visite planifiée.', 'No planned visit.'))
                          : Column(children: [
                              for (final v in d.upcoming)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.assignment_outlined),
                                  title: Text('${v.ref} — ${v.title}'),
                                  subtitle: Text(fmtIsoDate(v.s('date'))),
                                  trailing: StatusChip(visitStatuses, v.status),
                                  onTap: () => openEntity(context, v),
                                ),
                            ]),
                    ),
                  ),
                  const SizedBox(width: 8, height: 8),
                  _wrap(
                    context,
                    SectionCard(
                      title: tr('Dernières modifications', 'Latest changes'),
                      icon: Icons.history,
                      child: Column(children: [
                        for (final e in d.recent)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(_typeIcon(e.type), size: 20),
                            title: Text(e.title.isEmpty ? e.ref : e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${typeDef(e.type).label} · ${fmtDateTime(e.updatedAt)}'),
                            trailing: e.syncState == 'pending' ? const Icon(Icons.cloud_upload_outlined, size: 18) : (e.syncState == 'conflict' ? const Icon(Icons.call_split, size: 18, color: kRed) : null),
                            onTap: () => openEntity(context, e),
                          ),
                      ]),
                    ),
                  ),
                ],
              ),
              SectionCard(
                title: tr('État de l\'appareil', 'Device status'),
                icon: Icons.devices,
                child: Wrap(spacing: 24, runSpacing: 8, children: [
                  Text('${tr('Appareil', 'Device')} : ${s.deviceName}'),
                  Text('${tr('Dernière synchronisation', 'Last sync')} : ${d.lastSync == 0 ? tr('jamais', 'never') : fmtDateTime(d.lastSync)}'),
                  Text('${tr('Stockage des fichiers', 'File storage')} : ${fmtBytes(d.storage)}'),
                  Text('${tr('Utilisateur', 'User')} : ${s.security.current.value?.name ?? ''} (${optLabel(roles, s.security.current.value?.role)})'),
                ]),
              ),
            ]),
          );
        },
      ),
    );
  }

  Widget _wrap(BuildContext context, Widget w) => isWide(context) ? Expanded(child: w) : w;
}

IconData _typeIcon(String t) => switch (t) {
      'client' => Icons.business,
      'project' => Icons.folder_outlined,
      'visit' => Icons.assignment_outlined,
      'room' => Icons.meeting_room_outlined,
      'checkpoint' => Icons.checklist,
      'anomaly' => Icons.report_problem_outlined,
      'photo' => Icons.photo_outlined,
      'measurement' => Icons.straighten,
      'report' => Icons.description_outlined,
      'equipment' => Icons.precision_manufacturing_outlined,
      'document' => Icons.attach_file,
      _ => Icons.circle_outlined,
    };

IconData typeIcon(String t) => _typeIcon(t);

class _Dash {
  final Map<String, int> stats;
  final List<Entity> recent;
  final int storage;
  final int lastSync;
  final List<Entity> upcoming;
  final bool demo;
  _Dash(this.stats, this.recent, this.storage, this.lastSync, this.upcoming, this.demo);
}

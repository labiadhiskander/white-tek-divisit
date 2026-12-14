import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/report/export_service.dart';
import '../../services/security/security_service.dart';
import '../../services/visit_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';
import '../widgets/photos.dart';
import 'anomalies_screen.dart';
import 'checkpoint_sheet.dart';
import 'companion_camera.dart';
import 'measurements.dart';
import 'project_screen.dart';
import 'report_screen.dart';

/// Espace de travail d'une visite : fiche, locaux & contrôles, observations,
/// relevés, photographies, réserves, documents, rapports.
class VisitScreen extends StatefulWidget {
  final String visitId;
  final String? initialRoomId;
  const VisitScreen({super.key, required this.visitId, this.initialRoomId});
  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> {
  String? _room;

  @override
  void initState() {
    super.initState();
    _room = widget.initialRoomId;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(widget.visitId),
      builder: (context, snap) {
        final v = snap.data;
        if (v == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final canEdit = s.security.can(Perm.edit);
        return DefaultTabController(
          length: 8,
          initialIndex: widget.initialRoomId != null ? 1 : 0,
          child: Scaffold(
            appBar: AppBar(
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.ref, style: const TextStyle(fontSize: 13)),
                Text(v.title, overflow: TextOverflow.ellipsis),
              ]),
              actions: [
                if (isMedium(context)) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: StatusChip(visitStatuses, v.status, dense: false)),
                if (canEdit && v.status == 'planifiee')
                  isMedium(context)
                      ? TextButton.icon(onPressed: () => _start(context, v), icon: const Icon(Icons.play_arrow), label: Text(tr('Démarrer', 'Start')))
                      : IconButton(tooltip: tr('Démarrer', 'Start'), onPressed: () => _start(context, v), icon: const Icon(Icons.play_arrow)),
                if (canEdit && v.status == 'en_cours')
                  isMedium(context)
                      ? TextButton.icon(onPressed: () => _finish(context, v), icon: const Icon(Icons.flag_outlined), label: Text(tr('Terminer', 'Finish')))
                      : IconButton(tooltip: tr('Terminer', 'Finish'), onPressed: () => _finish(context, v), icon: const Icon(Icons.flag_outlined)),
                PopupMenuButton<String>(
                  tooltip: tr('Exporter', 'Export'),
                  icon: const Icon(Icons.file_download_outlined),
                  onSelected: (k) => _export(context, v, k),
                  itemBuilder: (c) => [
                    PopupMenuItem(value: 'zip', child: Text(tr('Dossier complet (ZIP)', 'Full package (ZIP)'))),
                    PopupMenuItem(value: 'xlsx', child: Text(tr('Tableaux Excel (constats, relevés, réserves…)', 'Excel tables'))),
                    for (final sh in const ['Constats', 'Relevés', 'Réserves', 'Équipements', 'Photographies']) PopupMenuItem(value: 'csv:$sh', child: Text('CSV — $sh')),
                    PopupMenuItem(value: 'photos', child: Text(tr('Photographies (originales + annotées)', 'Photos (original + annotated)'))),
                  ],
                ),
                EntityMenu(v, onDeleted: () => Navigator.of(context).maybePop()),
              ],
              bottom: TabBar(isScrollable: true, tabs: [
                Tab(text: tr('Fiche', 'Details')),
                Tab(text: tr('Locaux & contrôles', 'Rooms & checks')),
                Tab(text: tr('Observations', 'Notes')),
                Tab(text: tr('Relevés', 'Measurements')),
                Tab(text: tr('Photos', 'Photos')),
                Tab(text: tr('Réserves', 'Punch list')),
                Tab(text: tr('Documents', 'Documents')),
                Tab(text: tr('Rapports', 'Reports')),
              ]),
            ),
            body: TabBarView(children: [
              _VisitSheet(visit: v, readOnly: !canEdit),
              _RoomsTab(visit: v, room: _room, onRoom: (r) => setState(() => _room = r)),
              _ObservationsTab(visit: v),
              MeasurementsTab(visit: v),
              _PhotosTab(visit: v),
              AnomaliesView(projectId: v.projectId!, visitId: v.id),
              _DocumentsTab(visit: v),
              _ReportsTab(visit: v),
            ]),
          ),
        );
      },
    );
  }

  Future<void> _start(BuildContext context, Entity v) =>
      AppServices.of(context).repo.update(v.id, set: {'status': 'en_cours', 'startTime': TimeOfDay.now().format(context)});

  Future<void> _finish(BuildContext context, Entity v) async {
    final s = AppServices.of(context);
    final p = await s.visits.progress(v.id);
    if (!context.mounted) return;
    final ok = await confirm(
      context,
      tr('Terminer la visite', 'Finish visit'),
      tr('${p.done}/${p.total} points de contrôle renseignés, ${p.nonCompliant} non conforme(s).\nLes points non renseignés resteront « Non contrôlé ».', '${p.done}/${p.total} checks filled, ${p.nonCompliant} non-compliant.\nUnfilled checks will stay "Not checked".'),
    );
    if (ok && context.mounted) await s.repo.update(v.id, set: {'status': 'terminee', 'endTime': TimeOfDay.now().format(context)});
  }

  Future<void> _export(BuildContext context, Entity v, String k) async {
    final s = AppServices.of(context);
    final ex = await s.exporter();
    if (!context.mounted) return;
    final base = safeFileName(v.ref);
    if (k == 'zip') {
      final b = await runBusy(context, tr('Préparation du dossier…', 'Preparing package…'), () => ex.visitZip(v, null));
      if (b != null && context.mounted) await saveOrShare(context, '${base}_dossier.zip', b, mime: mimeTypes['zip']!);
    } else if (k == 'xlsx') {
      final b = await runBusy(context, tr('Génération Excel…', 'Generating Excel…'), () => ex.xlsx(v));
      if (b != null && context.mounted) await saveOrShare(context, '${base}_tableaux.xlsx', b, mime: mimeTypes['xlsx']!);
    } else if (k.startsWith('csv:')) {
      final sheet = k.substring(4);
      final b = await runBusy(context, 'CSV…', () => ex.csv(v, sheet));
      if (b != null && context.mounted) await saveOrShare(context, '${base}_$sheet.csv', b, mime: mimeTypes['csv']!);
    } else if (k == 'photos') {
      final b = await runBusy(context, tr('Préparation des photos…', 'Preparing photos…'), () async {
        final files = await ex.photoFiles(v);
        return zipFiles(files);
      });
      if (b != null && context.mounted) await saveOrShare(context, '${base}_photos.zip', b, mime: mimeTypes['zip']!);
    }
  }
}

class _VisitSheet extends StatelessWidget {
  final Entity visit;
  final bool readOnly;
  const _VisitSheet({required this.visit, required this.readOnly});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return ListView(padding: const EdgeInsets.all(12), children: [
      FutureBuilder<VisitProgress>(
        future: s.visits.progress(visit.id),
        builder: (c, p) => p.data == null
            ? const SizedBox.shrink()
            : Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tr('Avancement', 'Progress')} : ${p.data!.done}/${p.data!.total} · ${p.data!.nonCompliant} ${tr('non conforme(s)', 'non-compliant')}'),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: p.data!.ratio, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                  ]),
                ),
              ),
      ),
      if (visit.s('previousVisitId').isNotEmpty)
        Card(child: ListTile(leading: const Icon(Icons.history), title: Text(tr('Visite de suivi d\'une visite précédente', 'Follow-up of a previous visit')), onTap: () => openEntityById(context, visit.s('previousVisitId')))),
      SectionCard(title: tr('Identification', 'Identification'), icon: Icons.badge_outlined, child: EntityForm(entity: visit, section: 'id', readOnly: readOnly)),
      SectionCard(title: tr('Contexte & périmètre', 'Context & scope'), icon: Icons.info_outline, child: EntityForm(entity: visit, section: 'context', readOnly: readOnly)),
      SectionCard(title: tr('Synthèse & conclusion', 'Summary & conclusion'), icon: Icons.summarize_outlined, child: EntityForm(entity: visit, section: 'conclusion', readOnly: readOnly)),
    ]);
  }
}

// --------------------------------------------------------------------- locaux
class _RoomsTab extends StatelessWidget {
  final Entity visit;
  final String? room;
  final ValueChanged<String?> onRoom;
  const _RoomsTab({required this.visit, required this.room, required this.onRoom});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final roomLots = Map<String, dynamic>.from(visit.data['roomLots'] ?? {});
    return StreamBuilder<List<Entity>>(
      stream: s.repo.watchList(type: 'room', projectId: visit.projectId),
      builder: (context, snap) {
        final rooms = (snap.data ?? const <Entity>[]).where((r) => roomLots.containsKey(r.id)).toList();
        final list = _RoomList(visit: visit, rooms: rooms, selected: room, onSelect: (r) {
          if (isWide(context)) {
            onRoom(r);
          } else {
            push(context, Scaffold(appBar: AppBar(title: Text(rooms.firstWhere((x) => x.id == r).title)), body: RoomControls(visit: visit, roomId: r)));
          }
        });
        if (!isWide(context)) return list;
        final sel = rooms.any((r) => r.id == room) ? room : (rooms.isEmpty ? null : rooms.first.id);
        return Row(children: [
          SizedBox(width: 320, child: list),
          const VerticalDivider(width: 1),
          Expanded(child: sel == null ? EmptyState(Icons.meeting_room_outlined, tr('Ajoutez un local à la visite.', 'Add a room to the visit.')) : RoomControls(key: ValueKey(sel), visit: visit, roomId: sel)),
        ]);
      },
    );
  }
}

class _RoomList extends StatelessWidget {
  final Entity visit;
  final List<Entity> rooms;
  final String? selected;
  final ValueChanged<String> onSelect;
  const _RoomList({required this.visit, required this.rooms, required this.selected, required this.onSelect});

  Future<void> _addRoom(BuildContext context) async {
    final s = AppServices.of(context);
    final project = await s.repo.get(visit.projectId!);
    if (project == null || !context.mounted) return;
    final existing = (await s.repo.list(type: 'room', projectId: project.id)).where((r) => !Map<String, dynamic>.from(visit.data['roomLots'] ?? {}).containsKey(r.id)).toList();
    if (!context.mounted) return;
    final choice = await showDialog<Object>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(tr('Ajouter un local', 'Add a room')), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(c, 'new'), child: ListTile(leading: const Icon(Icons.add), title: Text(tr('Nouveau local…', 'New room…')))),
        for (final r in existing) SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: ListTile(leading: const Icon(Icons.meeting_room_outlined), title: Text(r.title), subtitle: Text(r.s('roomType')))),
      ]),
    );
    if (choice == null || !context.mounted) return;
    Entity? room = choice is Entity ? choice : null;
    if (choice == 'new') {
      final level = await s.visits.ensureDefaultLevel(project);
      if (!context.mounted) return;
      room = await createEntityDialog(context, 'room', parentId: level.id, projectId: project.id, defaults: {'condition': 'inconnu'});
    }
    if (room == null || !context.mounted) return;
    final lots = await s.visits.lots();
    final defaults = await s.visits.defaultLotsForRoom(room);
    final chosen = <String>{...defaults};
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text('${tr('Lots applicables', 'Applicable trades')} — ${room!.title}'),
          content: SizedBox(
            width: 460,
            child: ListView(shrinkWrap: true, children: [
              for (final l in lots)
                CheckboxListTile(
                  dense: true,
                  value: chosen.contains(l.s('code')),
                  onChanged: (x) => setSt(() => x == true ? chosen.add(l.s('code')) : chosen.remove(l.s('code'))),
                  title: Text('${l.s('code')} — ${l.s('name')}'),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Ajouter', 'Add'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final sortedLots = lots.map((l) => l.s('code')).where(chosen.contains).toList();
    await runBusy(context, tr('Génération des points de contrôle…', 'Generating checkpoints…'), () => s.visits.addRoomToVisit(visit, room!, sortedLots));
    onSelect(room.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Expanded(child: Text('${rooms.length} ${tr('local(aux)', 'room(s)')}', style: Theme.of(context).textTheme.titleSmall)),
          if (s.security.can(Perm.edit)) FilledButton.tonalIcon(onPressed: () => _addRoom(context), icon: const Icon(Icons.add), label: Text(tr('Local', 'Room'))),
        ]),
      ),
      Expanded(
        child: rooms.isEmpty
            ? EmptyState(Icons.meeting_room_outlined, tr('Aucun local dans cette visite.', 'No room in this visit.'))
            : ListView(children: [
                for (final r in rooms)
                  FutureBuilder<VisitProgress>(
                    future: s.visits.progress(visit.id, roomId: r.id),
                    builder: (c, p) => ListTile(
                      selected: r.id == selected,
                      leading: const Icon(Icons.meeting_room_outlined),
                      title: Text(r.title),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r.s('roomType'), maxLines: 1, overflow: TextOverflow.ellipsis),
                        if (p.data != null) ...[
                          const SizedBox(height: 4),
                          LinearProgressIndicator(value: p.data!.ratio, minHeight: 4),
                          Text('${p.data!.done}/${p.data!.total}${p.data!.nonCompliant > 0 ? ' · ${p.data!.nonCompliant} NC' : ''}', style: TextStyle(fontSize: 11, color: p.data!.nonCompliant > 0 ? kRed : null)),
                        ],
                      ]),
                      onTap: () => onSelect(r.id),
                    ),
                  ),
              ]),
      ),
    ]);
  }
}

/// Contrôles d'un local : navigation rapide par lot, résultats en un geste.
class RoomControls extends StatefulWidget {
  final Entity visit;
  final String roomId;
  const RoomControls({super.key, required this.visit, required this.roomId});
  @override
  State<RoomControls> createState() => _RoomControlsState();
}

class _RoomControlsState extends State<RoomControls> {
  String? _lot;
  String? _result;
  List<Entity> _lots = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppServices.of(context).visits.lots().then((l) {
      if (mounted) setState(() => _lots = l);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(widget.visit.id),
      builder: (context, vs) {
        final visit = vs.data ?? widget.visit;
        final lots = List<String>.from((Map<String, dynamic>.from(visit.data['roomLots'] ?? {})[widget.roomId] ?? const []) as List);
        return StreamBuilder<List<Entity>>(
          stream: s.repo.watchList(type: 'checkpoint', visitId: visit.id, roomId: widget.roomId),
          builder: (context, snap) {
            final all = snap.data ?? const <Entity>[];
            final cps = all.where((c) => (_lot == null || c.lotCode == _lot) && (_result == null || c.status == _result)).toList()
              ..sort((a, b) {
                final l = (a.lotCode ?? '').compareTo(b.lotCode ?? '');
                return l != 0 ? l : a.sortOrder.compareTo(b.sortOrder);
              });
            return Column(children: [
              FutureBuilder<Entity?>(
                future: s.repo.get(widget.roomId),
                builder: (c, r) => ListTile(
                  title: Text(r.data?.title ?? '', style: Theme.of(context).textTheme.titleMedium),
                  subtitle: Text(r.data?.s('roomType') ?? ''),
                  trailing: Wrap(children: [
                    CameraButton(PhotoTarget(parentId: widget.roomId, visitId: visit.id, projectId: visit.projectId, roomId: widget.roomId, lotCode: _lot, defaultCaption: r.data?.title ?? '')),
                    IconButton(tooltip: tr('Fiche du local', 'Room sheet'), icon: const Icon(Icons.edit_outlined), onPressed: () => openEntityById(context, widget.roomId)),
                    if (canEdit)
                      PopupMenuButton<String>(
                        onSelected: (k) => _menu(context, visit, k),
                        itemBuilder: (c) => [
                          PopupMenuItem(value: 'lot', child: Text(tr('Ajouter un lot', 'Add a trade'))),
                          PopupMenuItem(value: 'checklist', child: Text(tr('Appliquer une checklist', 'Apply a checklist'))),
                          PopupMenuItem(value: 'cp', child: Text(tr('Ajouter un point de contrôle', 'Add a checkpoint'))),
                          PopupMenuItem(value: 'target', child: Text(tr('Définir comme cible de l\'iPhone compagnon', 'Set as companion iPhone target'))),
                          PopupMenuItem(value: 'remove', child: Text(tr('Retirer le local de la visite', 'Remove room from visit'))),
                        ],
                      ),
                  ]),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                  ChoiceChip(label: Text(tr('Tous les lots', 'All trades')), selected: _lot == null, onSelected: (_) => setState(() => _lot = null)),
                  for (final l in lots)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ChoiceChip(
                        label: Text('$l ${all.where((c) => c.lotCode == l && c.status != 'non_controle' && c.status.isNotEmpty).length}/${all.where((c) => c.lotCode == l).length}'),
                        tooltip: lotLabel(_lots, l),
                        selected: _lot == l,
                        onSelected: (_) => setState(() => _lot = l),
                      ),
                    ),
                ]),
              ),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                  FilterChip(label: Text(tr('Tous', 'All')), selected: _result == null, onSelected: (_) => setState(() => _result = null)),
                  for (final o in checkResults)
                    Padding(padding: const EdgeInsets.only(left: 6), child: FilterChip(label: Text('${o.label} (${all.where((c) => c.status == o.code).length})'), selected: _result == o.code, onSelected: (_) => setState(() => _result = _result == o.code ? null : o.code))),
                ]),
              ),
              const Divider(height: 1),
              Expanded(
                child: cps.isEmpty
                    ? EmptyState(Icons.checklist, tr('Aucun point de contrôle.', 'No checkpoint.'))
                    : ListView.separated(
                        itemCount: cps.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (c, i) => CheckpointTile(visit: visit, cp: cps[i], showLot: _lot == null, lots: _lots),
                      ),
              ),
            ]);
          },
        );
      },
    );
  }

  Future<void> _menu(BuildContext context, Entity visit, String k) async {
    final s = AppServices.of(context);
    switch (k) {
      case 'lot':
        final l = await showDialog<String>(
          context: context,
          builder: (c) => SimpleDialog(title: Text(tr('Ajouter un lot', 'Add a trade')), children: [
            for (final l in _lots) SimpleDialogOption(onPressed: () => Navigator.pop(c, l.s('code')), child: Text('${l.s('code')} — ${l.s('name')}')),
          ]),
        );
        if (l != null && context.mounted) await runBusy(context, '…', () => s.visits.addLotToRoom(visit, widget.roomId, l));
      case 'checklist':
        final lists = await s.repo.list(type: 'checklist');
        if (!context.mounted) return;
        final cl = await showDialog<Entity>(
          context: context,
          builder: (c) => SimpleDialog(title: Text(tr('Checklist', 'Checklist')), children: [
            if (lists.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr('Aucune checklist dans la bibliothèque.', 'No checklist in the library.'))),
            for (final l in lists) SimpleDialogOption(onPressed: () => Navigator.pop(c, l), child: Text(l.title)),
          ]),
        );
        if (cl != null && context.mounted) {
          final n = await runBusy(context, '…', () => s.visits.applyChecklist(visit, cl, roomId: widget.roomId));
          if (n != null && context.mounted) toast(context, tr('$n point(s) ajouté(s)', '$n check(s) added'));
        }
      case 'cp':
        final d = await promptText(context, tr('Description du point de contrôle', 'Checkpoint description'));
        if (d == null || d.trim().isEmpty) return;
        final lot = _lot ?? '';
        final code = await s.repo.nextNumber('checkpoint', lot.isEmpty ? 'PC-' : '$lot-X', visitId: visit.id, width: 2);
        await s.repo.create('checkpoint', {'code': code, 'description': d.trim(), 'result': 'non_controle', 'nature': 'visuel'},
            parentId: visit.id, visitId: visit.id, projectId: visit.projectId, roomId: widget.roomId, lotCode: lot.isEmpty ? null : lot, sortOrder: 9999);
      case 'target':
        final room = await s.repo.get(widget.roomId);
        await setCaptureTarget(s, visit, roomId: widget.roomId, lotCode: _lot, label: [room?.title ?? '', if (_lot != null) _lot!].join(' — '));
        if (context.mounted) toast(context, tr('Cible envoyée à la prochaine synchronisation.', 'Target sent at next sync.'));
      case 'remove':
        if (await confirm(context, tr('Retirer le local', 'Remove room'), tr('Le local ne figurera plus dans cette visite. Les points de contrôle déjà saisis sont conservés.', 'The room will no longer be part of this visit. Existing checks are kept.'))) {
          await s.visits.removeRoomFromVisit(visit, widget.roomId);
        }
    }
  }
}

/// Ligne de point de contrôle avec saisie rapide du résultat.
class CheckpointTile extends StatelessWidget {
  final Entity visit;
  final Entity cp;
  final bool showLot;
  final List<Entity> lots;
  const CheckpointTile({super.key, required this.visit, required this.cp, this.showLot = true, this.lots = const []});

  static const _quick = ['conforme', 'non_conforme', 'a_verifier', 'na'];

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    final wide = isMedium(context);
    final quick = Wrap(spacing: 4, children: [
      for (final code in _quick)
        _ResultButton(
          opt: checkResults.firstWhere((o) => o.code == code),
          selected: cp.status == code,
          onTap: canEdit
              ? () async {
                  await s.repo.update(cp.id, set: {'result': cp.status == code ? 'non_controle' : code});
                  if (code == 'non_conforme' && cp.status != code) {
                    final fresh = (await s.repo.get(cp.id))!;
                    if (context.mounted) await showCheckpointSheet(context, visit, fresh);
                  }
                }
              : null,
        ),
    ]);
    return InkWell(
      onTap: () => showCheckpointSheet(context, visit, cp),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 64, child: Text(cp.ref, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(cp.s('description')),
                if (cp.s('measuredValue').isNotEmpty || cp.s('unit').isNotEmpty || cp.s('expected').isNotEmpty)
                  Text(
                    [if (cp.s('measuredValue').isNotEmpty) '${tr('Mesuré', 'Measured')} : ${cp.s('measuredValue')} ${cp.s('unit')}', if (cp.s('expected').isNotEmpty) '${tr('Attendu', 'Expected')} : ${cp.s('expected')}'].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (cp.s('observation').isNotEmpty) Text(cp.s('observation'), maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              ]),
            ),
            if (cp.criticality.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 6), child: StatusChip(criticalities, cp.criticality)),
            if (!_quick.contains(cp.status)) Padding(padding: const EdgeInsets.only(left: 6), child: StatusChip(checkResults, cp.status)),
            if (wide) Padding(padding: const EdgeInsets.only(left: 8), child: quick),
          ]),
          if (!wide) Padding(padding: const EdgeInsets.only(top: 6, left: 64), child: quick),
        ]),
      ),
    );
  }
}

class _ResultButton extends StatelessWidget {
  final Opt opt;
  final bool selected;
  final VoidCallback? onTap;
  const _ResultButton({required this.opt, required this.selected, this.onTap});
  @override
  Widget build(BuildContext context) {
    final c = opt.color ?? Colors.grey;
    final short = switch (opt.code) { 'conforme' => 'C', 'non_conforme' => 'NC', 'a_verifier' => '?', 'na' => 'NA', _ => opt.code };
    return Tooltip(
      message: opt.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 36),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? c : c.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: c.withValues(alpha: 0.6))),
          child: Text(short, style: TextStyle(color: selected ? Colors.white : c, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- observations
class _ObservationsTab extends StatelessWidget {
  final Entity visit;
  const _ObservationsTab({required this.visit});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      floatingActionButton: s.security.can(Perm.edit)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final o = await s.repo.create('observation', {'nature': 'visuel', 'text': ''}, parentId: visit.id, visitId: visit.id, projectId: visit.projectId);
                if (context.mounted) await _editObservation(context, o);
              },
              icon: const Icon(Icons.note_add_outlined),
              label: Text(tr('Note', 'Note')),
            )
          : null,
      body: LiveEntityList(
        stream: s.repo.watchList(type: 'observation', visitId: visit.id),
        emptyIcon: Icons.sticky_note_2_outlined,
        emptyText: tr('Aucune observation. Utilisez la dictée du clavier (micro) ou la bibliothèque de phrases.', 'No note. Use keyboard dictation (mic) or the phrase library.'),
        itemBuilder: (c, o) => ListTile(
          leading: Icon(o.s('nature') == 'mesure' ? Icons.straighten : Icons.sticky_note_2_outlined),
          title: Text(o.s('text').isEmpty ? tr('(vide)', '(empty)') : o.s('text'), maxLines: 3, overflow: TextOverflow.ellipsis),
          subtitle: Text('${optLabel(observationNatures, o.s('nature'))} · ${fmtDateTime(o.updatedAt)}'),
          onTap: () => _editObservation(c, o),
        ),
      ),
    );
  }
}

Future<void> _editObservation(BuildContext context, Entity o) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom, left: 16, right: 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Observation', 'Note'), style: Theme.of(c).textTheme.titleMedium),
            EntityForm(entity: o, readOnly: !AppServices.of(context).security.can(Perm.edit)),
            PhotoStrip(PhotoTarget(parentId: o.id, visitId: o.visitId, projectId: o.projectId, roomId: o.roomId)),
            const SizedBox(height: 16),
          ]),
        ),
      ),
    );

// --------------------------------------------------------------------- photos
class _PhotosTab extends StatefulWidget {
  final Entity visit;
  const _PhotosTab({required this.visit});
  @override
  State<_PhotosTab> createState() => _PhotosTabState();
}

class _PhotosTabState extends State<_PhotosTab> {
  bool _onlyReport = false;
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final v = widget.visit;
    return Scaffold(
      floatingActionButton: s.security.can(Perm.edit)
          ? FloatingActionButton.extended(onPressed: () => capturePhotos(context, PhotoTarget(parentId: v.id, visitId: v.id, projectId: v.projectId)), icon: const Icon(Icons.add_a_photo_outlined), label: Text(tr('Photo', 'Photo')))
          : null,
      body: StreamBuilder<List<Entity>>(
        stream: s.repo.watchList(type: 'photo', visitId: v.id),
        builder: (context, snap) {
          var photos = snap.data ?? const <Entity>[];
          if (_onlyReport) photos = photos.where((p) => p.data['includeInReport'] != false).toList();
          photos = [...photos]..sort((a, b) => a.ref.compareTo(b.ref));
          return Column(children: [
            SwitchListTile(value: _onlyReport, onChanged: (x) => setState(() => _onlyReport = x), title: Text(tr('Uniquement les photos retenues pour le rapport', 'Only photos selected for the report')), subtitle: Text('${photos.length} ${tr('photo(s)', 'photo(s)')}')),
            Expanded(
              child: photos.isEmpty
                  ? EmptyState(Icons.photo_library_outlined, tr('Aucune photographie.', 'No photo.'))
                  : GridView.builder(
                      padding: const EdgeInsets.all(8),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.82),
                      itemCount: photos.length,
                      itemBuilder: (c, i) {
                        final p = photos[i];
                        return InkWell(
                          onTap: () => openEntity(c, p),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Stack(fit: StackFit.expand, children: [
                                ClipRRect(borderRadius: BorderRadius.circular(8), child: PhotoThumb(p.s('annotatedSha').isEmpty ? p.s('sha') : p.s('annotatedSha'), size: 180)),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton(
                                    tooltip: tr('Inclure dans le rapport', 'Include in report'),
                                    icon: Icon(p.data['includeInReport'] == false ? Icons.check_box_outline_blank : Icons.check_box, color: Colors.white, shadows: const [Shadow(blurRadius: 4)]),
                                    onPressed: () => s.repo.update(p.id, set: {'includeInReport': p.data['includeInReport'] == false}),
                                  ),
                                ),
                              ]),
                            ),
                            Text('${p.ref} ${p.s('caption')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          ]),
                        );
                      },
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ documents
class _DocumentsTab extends StatelessWidget {
  final Entity visit;
  const _DocumentsTab({required this.visit});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      floatingActionButton: s.security.can(Perm.edit)
          ? FloatingActionButton.extended(onPressed: () => addDocuments(context, parentId: visit.projectId!, projectId: visit.projectId, visitId: visit.id), icon: const Icon(Icons.attach_file), label: Text(tr('Ajouter', 'Add')))
          : null,
      body: LiveEntityList(
        stream: s.repo.watchList(type: 'document', projectId: visit.projectId),
        emptyIcon: Icons.description_outlined,
        emptyText: tr('Aucun document. Les plans PDF permettent de positionner des repères.', 'No document. PDF drawings let you place pins.'),
        itemBuilder: (c, d) => EntityTile(d, leading: Icon(d.s('fileName').toLowerCase().endsWith('.pdf') ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined), subtitle: optLabel(documentCategories, d.s('category')), onTap: () => openEntity(c, d)),
      ),
    );
  }
}

// -------------------------------------------------------------------- reports
class _ReportsTab extends StatelessWidget {
  final Entity visit;
  const _ReportsTab({required this.visit});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      floatingActionButton: s.security.can(Perm.writeReport)
          ? FloatingActionButton.extended(
              onPressed: () async {
                final r = await newReportFlow(context, visit);
                if (r != null && context.mounted) await openEntity(context, r);
              },
              icon: const Icon(Icons.post_add),
              label: Text(tr('Nouveau rapport', 'New report')),
            )
          : null,
      body: LiveEntityList(
        stream: s.repo.watchList(type: 'report', visitId: visit.id),
        emptyIcon: Icons.description_outlined,
        emptyText: tr('Aucun rapport pour cette visite.', 'No report for this visit.'),
        itemBuilder: (c, r) => EntityTile(r, leading: const Icon(Icons.description_outlined), subtitle: '${optLabel(reportKinds, r.s('kind'))} · ${optLabel(reportLevels, r.s('level'))} · ${tr('indice', 'rev.')} ${r.s('revision')}', onTap: () => openEntity(c, r)),
      ),
    );
  }
}

String visitTitle(Entity v) => visitLabel(v);
String fieldLabel(String type, String key) => typeDef(type).field(key)?.label ?? key;

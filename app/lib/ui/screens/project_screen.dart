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
import '../widgets/files.dart';
import 'anomalies_screen.dart';
import 'visits_screen.dart';

/// Ajoute un document (plan PDF, image, DWG/IFC en pièce jointe…) au projet ou à un élément.
Future<void> addDocuments(BuildContext context, {required String parentId, String? projectId, String? visitId, String? roomId}) async {
  final s = AppServices.of(context);
  final files = await pickManyFiles();
  for (final (name, bytes) in files) {
    final sha = await s.media.put(bytes, name);
    final ext = name.split('.').last.toLowerCase();
    await s.repo.create('document', {
      'name': name,
      'sha': sha,
      'fileName': name,
      'category': ext == 'pdf' || ext == 'dwg' || ext == 'dxf' ? 'plan' : (['jpg', 'jpeg', 'png', 'heic'].contains(ext) ? 'photo' : 'autre'),
      'includeInAnnex': false,
    }, parentId: parentId, projectId: projectId, visitId: visitId, roomId: roomId);
  }
  if (files.isNotEmpty && context.mounted) toast(context, tr('${files.length} document(s) ajouté(s)', '${files.length} document(s) added'));
}

class ProjectScreen extends StatelessWidget {
  final String projectId;
  const ProjectScreen({super.key, required this.projectId});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(projectId),
      builder: (context, snap) {
        final p = snap.data;
        if (p == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final canEdit = s.security.can(Perm.edit);
        return DefaultTabController(
          length: 5,
          child: Scaffold(
            appBar: AppBar(
              title: Text('${p.ref} — ${p.title}', overflow: TextOverflow.ellipsis),
              bottom: TabBar(isScrollable: true, tabs: [
                Tab(text: tr('Fiche', 'Details')),
                Tab(text: tr('Sites & locaux', 'Sites & rooms')),
                Tab(text: tr('Visites', 'Visits')),
                Tab(text: tr('Documents', 'Documents')),
                Tab(text: tr('Réserves', 'Punch list')),
              ]),
              actions: [
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'export') {
                      final bytes = await runBusy(context, tr('Préparation du paquet projet…', 'Preparing project package…'), () async => (await s.exporter()).exportProject(p.id));
                      if (bytes != null && context.mounted) await saveOrShare(context, '${p.ref}_${p.title}.divisit', bytes, mime: 'application/zip');
                    } else if (v == 'reserves') {
                      final bytes = await runBusy(context, tr('Export des réserves…', 'Exporting punch list…'), () async => (await s.exporter()).reservesXlsx(p.id));
                      if (bytes != null && context.mounted) await saveOrShare(context, '${p.ref}_registre_reserves.xlsx', bytes, mime: mimeTypes['xlsx']!);
                    }
                  },
                  itemBuilder: (c) => [
                    PopupMenuItem(value: 'export', child: Text(tr('Exporter le projet complet (.divisit)', 'Export full project (.divisit)'))),
                    PopupMenuItem(value: 'reserves', child: Text(tr('Registre des réserves (Excel)', 'Punch list register (Excel)'))),
                  ],
                ),
                EntityMenu(p, allowDuplicate: false, onDeleted: () => Navigator.of(context).maybePop()),
              ],
            ),
            body: TabBarView(children: [
              ListView(padding: const EdgeInsets.all(12), children: [
                if (p.b('demo')) Card(color: kOrange.withValues(alpha: 0.12), child: ListTile(leading: const Icon(Icons.info_outline), title: Text(tr('Projet de démonstration — données fictives', 'Demonstration project — fictitious data')))),
                SectionCard(title: tr('Fiche projet', 'Project sheet'), icon: Icons.folder_outlined, child: EntityForm(entity: p, readOnly: !canEdit)),
                FutureBuilder<Entity?>(
                  future: p.parentId == null ? Future.value(null) : s.repo.get(p.parentId!),
                  builder: (c, cs) => cs.data == null ? const SizedBox.shrink() : Card(child: EntityTile(cs.data!, leading: const Icon(Icons.business), subtitle: tr('Client', 'Client'), onTap: () => openEntity(c, cs.data!))),
                ),
              ]),
              _ProjectTree(project: p),
              Scaffold(
                floatingActionButton: canEdit ? FloatingActionButton.extended(onPressed: () => newVisitFlow(context, project: p), icon: const Icon(Icons.add_task), label: Text(tr('Nouvelle visite', 'New visit'))) : null,
                body: LiveEntityList(
                  stream: s.repo.watchList(type: 'visit', projectId: p.id),
                  emptyText: tr('Aucune visite pour ce projet.', 'No visit for this project.'),
                  sort: (a, b) => b.s('date').compareTo(a.s('date')),
                  itemBuilder: (c, v) => EntityTile(v, leading: const Icon(Icons.assignment_outlined), subtitle: '${fmtIsoDate(v.s('date'))} · ${optLabel(visitTypes, v.s('visitType'))}', onTap: () => openEntity(c, v)),
                ),
              ),
              Scaffold(
                floatingActionButton: canEdit ? FloatingActionButton.extended(onPressed: () => addDocuments(context, parentId: p.id, projectId: p.id), icon: const Icon(Icons.attach_file), label: Text(tr('Ajouter', 'Add'))) : null,
                body: LiveEntityList(
                  stream: s.repo.watchList(type: 'document', projectId: p.id),
                  emptyText: tr('Aucun document. Ajoutez plans PDF, schémas, notices, photos…', 'No document. Add PDF drawings, diagrams, manuals, photos…'),
                  itemBuilder: (c, d) => EntityTile(d, leading: const Icon(Icons.description_outlined), subtitle: '${optLabel(documentCategories, d.s('category'))} · ${d.s('fileName')}', onTap: () => openEntity(c, d)),
                ),
              ),
              AnomaliesView(projectId: p.id),
            ]),
          ),
        );
      },
    );
  }
}

/// Arborescence Site → Bâtiment → Niveau → Local.
class _ProjectTree extends StatelessWidget {
  final Entity project;
  const _ProjectTree({required this.project});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    return StreamBuilder<List<Entity>>(
      stream: s.repo.watchList(types: const ['site', 'building', 'level', 'room'], projectId: project.id),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        List<Entity> kids(String parentId, String type) => all.where((e) => e.parentId == parentId && e.type == type).toList();
        Widget add(String type, String parentId) => canEdit
            ? IconButton(
                tooltip: '${tr('Ajouter', 'Add')} ${typeLabel(type)}',
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => createEntityDialog(context, type, parentId: parentId, projectId: project.id),
              )
            : const SizedBox.shrink();

        Widget node(Entity e, int depth) {
          final childType = switch (e.type) { 'site' => 'building', 'building' => 'level', 'level' => 'room', _ => null };
          final icon = switch (e.type) { 'site' => Icons.location_city, 'building' => Icons.apartment, 'level' => Icons.layers_outlined, _ => Icons.meeting_room_outlined };
          if (childType == null) {
            return ListTile(
              contentPadding: EdgeInsets.only(left: 16.0 * depth + 8, right: 8),
              leading: Icon(icon),
              title: Text([if (e.ref.isNotEmpty) e.ref, e.title].join(' — ')),
              subtitle: Text([e.s('roomType'), if (e.s('area').isNotEmpty) '${e.s('area')} m²'].where((x) => x.isNotEmpty).join(' · ')),
              onTap: () => openEntity(context, e),
            );
          }
          final children = kids(e.id, childType);
          return ExpansionTile(
            initiallyExpanded: depth < 3,
            tilePadding: EdgeInsets.only(left: 16.0 * depth + 8, right: 8),
            leading: Icon(icon),
            title: Text(e.title),
            subtitle: Text('${children.length} ${typePlural(childType).toLowerCase()}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: tr('Ouvrir la fiche', 'Open'), icon: const Icon(Icons.edit_outlined), onPressed: () => openEntity(context, e)),
              add(childType, e.id),
            ]),
            children: [for (final c in children) node(c, depth + 1)],
          );
        }

        final sites = kids(project.id, 'site');
        return ListView(padding: const EdgeInsets.all(8), children: [
          Row(children: [
            Expanded(child: Text(tr('Hiérarchie du patrimoine', 'Asset hierarchy'), style: Theme.of(context).textTheme.titleMedium)),
            if (canEdit) TextButton.icon(onPressed: () => createEntityDialog(context, 'site', parentId: project.id, projectId: project.id), icon: const Icon(Icons.add), label: Text(tr('Site', 'Site'))),
          ]),
          if (sites.isEmpty) EmptyState(Icons.location_city, tr('Aucun site. Ajoutez un site, ou créez une visite : un site, un bâtiment et un niveau par défaut seront créés.', 'No site. Add one, or create a visit: a default site, building and level will be created.')),
          for (final site in sites) Card(child: node(site, 0)),
        ]);
      },
    );
  }
}

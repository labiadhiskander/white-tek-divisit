import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';

Future<Entity?> newClientFlow(BuildContext context) async {
  final c = await createEntityDialog(context, 'client');
  if (c != null && context.mounted) await openEntity(context, c);
  return c;
}

Future<Entity?> pickEntity(BuildContext context, String type, String title, {String? projectId, bool Function(Entity)? where}) async {
  final s = AppServices.of(context);
  var items = await s.repo.list(type: type, projectId: projectId);
  if (where != null) items = items.where(where).toList();
  if (!context.mounted) return null;
  return showDialog<Entity>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(title),
      children: [
        if (items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr('Aucun élément disponible.', 'Nothing available.'))),
        for (final e in items) SimpleDialogOption(onPressed: () => Navigator.pop(c, e), child: Text([if (e.ref.isNotEmpty) e.ref, e.title].join(' — '))),
      ],
    ),
  );
}

Future<Entity?> newProjectFlow(BuildContext context, {Entity? client}) async {
  client ??= await pickEntity(context, 'client', tr('Client du projet', 'Project client'));
  if (client == null) {
    if (context.mounted) toast(context, tr('Créez ou choisissez d\'abord un client.', 'Create or choose a client first.'));
    return null;
  }
  if (!context.mounted) return null;
  final p = await createEntityDialog(context, 'project', parentId: client.id);
  if (p == null) return null;
  final s = AppServices.of(context);
  await s.repo.update(p.id, projectId: p.id);
  if (context.mounted) await openEntity(context, p);
  return p;
}

class ProjectsScreen extends StatelessWidget {
  const ProjectsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Clients & projets', 'Clients & projects')),
          bottom: TabBar(isScrollable: true, tabs: [Tab(text: tr('Projets', 'Projects')), Tab(text: tr('Clients', 'Clients'))]),
          actions: [
            IconButton(tooltip: tr('Importer un projet (.divisit)', 'Import a project (.divisit)'), icon: const Icon(Icons.file_open_outlined), onPressed: () => importProjectFlow(context)),
          ],
        ),
        floatingActionButton: Builder(
          builder: (c) => FloatingActionButton.extended(
            onPressed: () => DefaultTabController.of(c).index == 0 ? newProjectFlow(context) : newClientFlow(context),
            icon: const Icon(Icons.add),
            label: Text(tr('Nouveau', 'New')),
          ),
        ),
        body: TabBarView(children: [
          LiveEntityList(
            stream: s.repo.watchList(type: 'project'),
            emptyIcon: Icons.folder_open,
            emptyText: tr('Aucun projet. Créez un client puis un projet.', 'No project. Create a client, then a project.'),
            sort: (a, b) => b.updatedAt.compareTo(a.updatedAt),
            itemBuilder: (c, e) => EntityTile(e,
                leading: const Icon(Icons.folder_outlined),
                subtitle: [optLabel(missionTypes, e.s('missionType')), optLabel(projectPhases, e.s('phase')), if (e.b('demo')) tr('DONNÉES FICTIVES', 'FICTITIOUS DATA')].where((x) => x.isNotEmpty).join(' · '),
                onTap: () => openEntity(c, e)),
          ),
          LiveEntityList(
            stream: s.repo.watchList(type: 'client'),
            emptyIcon: Icons.business,
            emptyText: tr('Aucun client.', 'No client.'),
            itemBuilder: (c, e) => EntityTile(e, leading: const Icon(Icons.business), subtitle: e.s('address'), onTap: () => openEntity(c, e)),
          ),
        ]),
      ),
    );
  }
}

Future<void> importProjectFlow(BuildContext context) => importDivisitFile(context);

Future<void> importDivisitFile(BuildContext context) async {
  final s = AppServices.of(context);
  final picked = await pickOneFileForImport();
  if (picked == null || !context.mounted) return;
  final r = await runBusy(context, tr('Import du projet…', 'Importing project…'), () async => (await s.exporter()).importProject(picked));
  if (r != null && context.mounted) {
    toast(context, '${tr('Import terminé', 'Import complete')} : ${r.applied} ${tr('appliqués', 'applied')}, ${r.unchanged} ${tr('inchangés', 'unchanged')}, ${r.conflicts} ${tr('conflits', 'conflicts')}, ${r.files} ${tr('fichiers', 'files')}');
  }
}


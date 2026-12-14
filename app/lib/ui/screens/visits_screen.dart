import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/report/export_service.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_list.dart';
import 'projects_screen.dart';

/// Création d'une visite : vierge, depuis un modèle, depuis une visite précédente, ou avec une checklist.
Future<Entity?> newVisitFlow(BuildContext context, {Entity? project}) async {
  final s = AppServices.of(context);
  if (!s.security.can(Perm.edit)) {
    toast(context, tr('Droits insuffisants.', 'Insufficient rights.'), error: true);
    return null;
  }
  project ??= await pickEntity(context, 'project', tr('Projet de la visite', 'Visit project'));
  if (project == null || !context.mounted) return null;
  final templates = await s.repo.list(type: 'visit_template');
  final previous = await s.repo.list(type: 'visit', projectId: project.id);
  final checklists = await s.repo.list(type: 'checklist');
  if (!context.mounted) return null;
  final subject = TextEditingController(text: project.title);
  final date = ValueNotifier(DateTime.now());
  String mode = 'template';
  Entity? template = templates.isEmpty ? null : templates.first;
  Entity? fromVisit = previous.isEmpty ? null : (previous..sort((a, b) => b.s('date').compareTo(a.s('date')))).first;
  Entity? checklist;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setSt) => AlertDialog(
        title: Text('${tr('Nouvelle visite', 'New visit')} — ${project!.ref}'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: subject, decoration: InputDecoration(labelText: tr('Objet de la visite', 'Visit subject'))),
              const SizedBox(height: 8),
              ValueListenableBuilder<DateTime>(
                valueListenable: date,
                builder: (c, d, _) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(fmtIsoDate(d.toIso8601String())),
                  onTap: () async {
                    final p = await showDatePicker(context: c, initialDate: d, firstDate: DateTime(2000), lastDate: DateTime(2100));
                    if (p != null) date.value = p;
                  },
                ),
              ),
              RadioGroup<String>(
                groupValue: mode,
                onChanged: (v) => setSt(() => mode = v!),
                child: Column(children: [
                  RadioListTile(value: 'blank', title: Text(tr('Visite vierge', 'Blank visit'))),
                  RadioListTile(value: 'template', title: Text(tr('Depuis un modèle de visite', 'From a visit template')), enabled: templates.isNotEmpty),
                  RadioListTile(value: 'previous', title: Text(tr('Dupliquer une visite précédente', 'Duplicate a previous visit')), enabled: previous.isNotEmpty),
                  RadioListTile(value: 'checklist', title: Text(tr('Avec une checklist', 'With a checklist')), enabled: checklists.isNotEmpty),
                ]),
              ),
              if (mode == 'template')
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: template?.id,
                  items: [for (final t in templates) DropdownMenuItem(value: t.id, child: Text(t.title, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setSt(() => template = templates.firstWhere((t) => t.id == v)),
                ),
              if (mode == 'previous')
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: fromVisit?.id,
                  items: [for (final v in previous) DropdownMenuItem(value: v.id, child: Text(visitLabel(v), overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setSt(() => fromVisit = previous.firstWhere((t) => t.id == v)),
                ),
              if (mode == 'checklist')
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: checklist?.id,
                  hint: Text(tr('Choisir', 'Choose')),
                  items: [for (final v in checklists) DropdownMenuItem(value: v.id, child: Text(v.title, overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setSt(() => checklist = checklists.firstWhere((t) => t.id == v)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Créer', 'Create'))),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return null;
  final v = await runBusy(
    context,
    tr('Création de la visite…', 'Creating visit…'),
    () => s.visits.createVisit(
      project!,
      {'subject': subject.text.trim().isEmpty ? project.title : subject.text.trim(), 'date': date.value.toIso8601String().substring(0, 10)},
      template: mode == 'template' ? template : null,
      fromVisit: mode == 'previous' ? fromVisit : null,
      checklist: mode == 'checklist' ? checklist : null,
    ),
  );
  if (v != null && context.mounted) await openEntity(context, v);
  return v;
}

class VisitsScreen extends StatefulWidget {
  const VisitsScreen({super.key});
  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  String? _status;
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Visites', 'Visits'))),
      floatingActionButton: s.security.can(Perm.edit) ? FloatingActionButton.extended(onPressed: () => newVisitFlow(context), icon: const Icon(Icons.add_task), label: Text(tr('Nouvelle visite', 'New visit'))) : null,
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            ChoiceChip(label: Text(tr('Toutes', 'All')), selected: _status == null, onSelected: (_) => setState(() => _status = null)),
            for (final o in visitStatuses) Padding(padding: const EdgeInsets.only(left: 6), child: ChoiceChip(label: Text(o.label), selected: _status == o.code, onSelected: (_) => setState(() => _status = o.code))),
          ]),
        ),
        Expanded(
          child: LiveEntityList(
            stream: s.repo.watchList(type: 'visit'),
            where: (v) => _status == null || v.status == _status,
            sort: (a, b) => b.s('date').compareTo(a.s('date')),
            emptyIcon: Icons.assignment_outlined,
            emptyText: tr('Aucune visite.', 'No visit.'),
            itemBuilder: (c, v) => EntityTile(v, leading: const Icon(Icons.assignment_outlined), subtitle: '${fmtIsoDate(v.s('date'))} · ${optLabel(visitTypes, v.s('visitType'))}', onTap: () => openEntity(c, v)),
          ),
        ),
      ]),
    );
  }
}

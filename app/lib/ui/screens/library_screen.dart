import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/security/security_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';
import 'measurements.dart';

const libraryTypes = ['lot_def', 'room_type', 'checklist', 'visit_template', 'phrase', 'standard', 'instrument'];

/// Bibliothèques configurables : lots, types de locaux, checklists, modèles,
/// phrases types, références normatives (identification seulement), instruments.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canManage = s.security.can(Perm.manageLibrary);
    return DefaultTabController(
      length: libraryTypes.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Bibliothèque', 'Library')),
          actions: [
            IconButton(tooltip: tr('Calculateurs', 'Calculators'), icon: const Icon(Icons.calculate_outlined), onPressed: () => push(context, const CalculatorsScreen())),
            PopupMenuButton<String>(
              onSelected: (v) => v == 'export' ? _export(context) : _import(context),
              itemBuilder: (c) => [
                PopupMenuItem(value: 'export', child: Text(tr('Exporter la bibliothèque (JSON)', 'Export library (JSON)'))),
                if (canManage) PopupMenuItem(value: 'import', child: Text(tr('Importer une bibliothèque (JSON)', 'Import a library (JSON)'))),
              ],
            ),
          ],
          bottom: TabBar(isScrollable: true, tabs: [for (final t in libraryTypes) Tab(text: typeDef(t).plural)]),
        ),
        body: TabBarView(children: [for (final t in libraryTypes) _LibraryList(type: t, canManage: canManage)]),
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    final s = AppServices.of(context);
    final out = <Map<String, dynamic>>[];
    for (final t in libraryTypes) {
      for (final e in await s.repo.list(type: t)) {
        out.add({'type': t, 'data': e.data});
      }
    }
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert({'format': 'divisit-library', 'version': 1, 'items': out})));
    if (context.mounted) await saveOrShare(context, 'bibliotheque_divisit.json', bytes, mime: 'application/json');
  }

  Future<void> _import(BuildContext context) async {
    final s = AppServices.of(context);
    final f = await pickOneFile(extensions: const ['json']);
    if (f == null) return;
    try {
      final m = jsonDecode(utf8.decode(f.$2)) as Map<String, dynamic>;
      if (m['format'] != 'divisit-library') throw const FormatException('format');
      var n = 0, skipped = 0;
      for (final it in (m['items'] as List).cast<Map<String, dynamic>>()) {
        final t = it['type'] as String;
        if (!libraryTypes.contains(t)) continue;
        final data = Map<String, dynamic>.from(it['data'] as Map);
        final key = typeDef(t).titleKey;
        final exists = (await s.repo.list(type: t)).any((e) => '${e.data[key]}' == '${data[key]}' && '${e.data['code'] ?? ''}' == '${data['code'] ?? ''}');
        if (exists) {
          skipped++;
          continue;
        }
        await s.repo.create(t, data);
        n++;
      }
      if (context.mounted) toast(context, tr('$n élément(s) importé(s), $skipped déjà présent(s)', '$n item(s) imported, $skipped already present'));
    } catch (e) {
      if (context.mounted) toast(context, tr('Fichier de bibliothèque invalide', 'Invalid library file'), error: true);
    }
  }
}

class _LibraryList extends StatelessWidget {
  final String type;
  final bool canManage;
  const _LibraryList({required this.type, required this.canManage});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton(
              heroTag: 'lib$type',
              tooltip: tr('Ajouter', 'Add'),
              onPressed: () async {
                final e = await createEntityDialog(context, type, defaults: type == 'checklist' ? {'items': <Map<String, dynamic>>[]} : const {});
                if (e != null && context.mounted) await _open(context, e);
              },
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(children: [
        if (type == 'standard')
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(
              tr('Références d\'identification uniquement (titre, édition, domaine). Le texte des normes n\'est pas reproduit ; consultez les éditions officielles.', 'Identification only (title, edition, scope). Standards text is not reproduced; refer to the official editions.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        Expanded(
          child: LiveEntityList(
            stream: s.repo.watchList(type: type),
            sort: (a, b) => (a.ref.isEmpty ? a.title : a.ref).compareTo(b.ref.isEmpty ? b.title : b.ref),
            emptyText: tr('Aucun élément.', 'No item.'),
            itemBuilder: (c, e) => EntityTile(e, subtitle: _subtitle(e), onTap: () => _open(c, e)),
          ),
        ),
      ]),
    );
  }

  String _subtitle(Entity e) => switch (e.type) {
        'lot_def' => '${e.strings('items').length} ${tr('points de contrôle', 'checkpoints')}',
        'room_type' => e.strings('defaultLots').join(', '),
        'checklist' => '${e.maps('items').length} ${tr('points', 'items')}',
        'visit_template' => '${optLabel(visitTypes, e.s('visitType'))} · ${e.strings('rooms').length} ${tr('locaux', 'rooms')}',
        'phrase' => e.s('lot'),
        'standard' => [e.s('edition'), e.s('scope')].where((x) => x.isNotEmpty).join(' · '),
        'instrument' => [e.s('reference'), if (e.s('calibrationDate').isNotEmpty) '${tr('étalonné le', 'calibrated')} ${fmtIsoDate(e.s('calibrationDate'))}'].join(' · '),
        _ => '',
      };

  Future<void> _open(BuildContext context, Entity e) => type == 'checklist' ? push(context, ChecklistEditor(id: e.id)) : openEntity(context, e);
}

/// Éditeur de checklist personnalisée.
class ChecklistEditor extends StatelessWidget {
  final String id;
  const ChecklistEditor({super.key, required this.id});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final can = s.security.can(Perm.manageLibrary);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(id),
      builder: (context, snap) {
        final e = snap.data;
        if (e == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final items = e.maps('items');
        Future<void> save(List<Map<String, dynamic>> it) => s.repo.update(e.id, set: {'items': it});
        Future<void> edit(int? i) async {
          final cur = i == null ? <String, dynamic>{} : Map<String, dynamic>.from(items[i]);
          final res = await _itemDialog(context, cur);
          if (res == null) return;
          final next = [...items];
          i == null ? next.add(res) : next[i] = res;
          await save(next);
        }

        return Scaffold(
          appBar: AppBar(title: Text(e.title), actions: [EntityMenu(e, onDeleted: () => Navigator.of(context).maybePop())]),
          floatingActionButton: can ? FloatingActionButton.extended(onPressed: () => edit(null), icon: const Icon(Icons.add), label: Text(tr('Point', 'Item'))) : null,
          body: ListView(padding: const EdgeInsets.all(12), children: [
            SectionCard(title: tr('Checklist', 'Checklist'), child: EntityForm(entity: e, readOnly: !can, exclude: const {'items'})),
            SectionCard(
              title: '${items.length} ${tr('points de contrôle', 'checkpoints')}',
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: can,
                physics: const NeverScrollableScrollPhysics(),
                onReorder: (a, b) {
                  final next = [...items];
                  final x = next.removeAt(a);
                  next.insert(b > a ? b - 1 : b, x);
                  save(next);
                },
                children: [
                  for (var i = 0; i < items.length; i++)
                    ListTile(
                      key: ValueKey('$i${items[i]['description']}'),
                      title: Text('${items[i]['lot'] ?? ''} ${items[i]['description'] ?? ''}'),
                      subtitle: Text([items[i]['criterion'], if ('${items[i]['expected'] ?? ''}'.isNotEmpty) '${tr('attendu', 'expected')} ${items[i]['expected']} ${items[i]['unit'] ?? ''}'].whereType<String>().where((x) => x.isNotEmpty).join(' · ')),
                      onTap: can ? () => edit(i) : null,
                      trailing: can ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => save([...items]..removeAt(i))) : null,
                    ),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  Future<Map<String, dynamic>?> _itemDialog(BuildContext context, Map<String, dynamic> cur) async {
    final lots = await AppServices.of(context).visits.lots();
    final c = {for (final k in ['description', 'criterion', 'standardRef', 'expected', 'unit']) k: TextEditingController(text: '${cur[k] ?? ''}')};
    String? lot = cur['lot'] as String?;
    String? crit = (cur['criticality'] as String?)?.isEmpty == true ? null : cur['criticality'] as String?;
    if (!context.mounted) return null;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setSt) => AlertDialog(
          title: Text(tr('Point de contrôle', 'Checkpoint')),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: c['description'], decoration: InputDecoration(labelText: tr('Description', 'Description'))),
                DropdownButtonFormField<String>(
                  initialValue: lots.any((l) => l.s('code') == lot) ? lot : null,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: tr('Lot', 'Trade')),
                  items: [for (final l in lots) DropdownMenuItem(value: l.s('code'), child: Text('${l.s('code')} — ${l.s('name')}'))],
                  onChanged: (v) => setSt(() => lot = v),
                ),
                TextField(controller: c['criterion'], decoration: InputDecoration(labelText: tr('Critère de contrôle', 'Criterion'))),
                TextField(controller: c['standardRef'], decoration: InputDecoration(labelText: tr('Référence normative (identification)', 'Standard reference (identification)'))),
                Row(children: [
                  Expanded(child: TextField(controller: c['expected'], decoration: InputDecoration(labelText: tr('Valeur attendue (ex. ≥ 500)', 'Expected (e.g. ≥ 500)')))),
                  const SizedBox(width: 8),
                  SizedBox(width: 90, child: TextField(controller: c['unit'], decoration: InputDecoration(labelText: tr('Unité', 'Unit')))),
                ]),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: crit,
                  decoration: InputDecoration(labelText: tr('Criticité par défaut', 'Default criticality')),
                  items: [for (final o in criticalities) DropdownMenuItem(value: o.code, child: Text(o.label))],
                  onChanged: (v) => setSt(() => crit = v),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Annuler', 'Cancel'))),
            FilledButton(
              onPressed: () => Navigator.pop(d, {for (final e in c.entries) e.key: e.value.text.trim(), 'lot': lot ?? '', 'criticality': crit ?? ''}),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }
}

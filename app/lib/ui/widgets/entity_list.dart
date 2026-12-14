import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/security/security_service.dart';
import 'common.dart';

/// Dialogue de création générique : demande les champs obligatoires du type.
Future<Entity?> createEntityDialog(
  BuildContext context,
  String type, {
  String? parentId,
  String? projectId,
  String? visitId,
  String? roomId,
  String? lotCode,
  Map<String, dynamic> defaults = const {},
  String? title,
}) async {
  final s = AppServices.of(context);
  if (!s.security.can(Perm.edit)) {
    toast(context, tr('Droits insuffisants.', 'Insufficient rights.'), error: true);
    return null;
  }
  final def = typeDef(type);
  final fields = def.fields.where((f) => f.required && (f.kind == FieldKind.text || f.kind == FieldKind.select || f.kind == FieldKind.dynamicSelect || f.kind == FieldKind.multiline)).toList();
  if (fields.isEmpty) fields.add(def.fields.firstWhere((f) => f.key == def.titleKey, orElse: () => def.fields.first));
  final values = <String, dynamic>{...defaults};
  final ctrls = {for (final f in fields) f.key: TextEditingController(text: '${defaults[f.key] ?? ''}')};
  final dyn = <String, List<String>>{};
  for (final f in fields.where((f) => f.kind == FieldKind.dynamicSelect)) {
    final lib = await s.repo.list(type: f.refType ?? '');
    dyn[f.key] = [for (final e in lib) e.title];
  }
  if (!context.mounted) return null;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setSt) => AlertDialog(
        title: Text(title ?? '${tr('Nouveau', 'New')} : ${def.label.toLowerCase()}'),
        content: SizedBox(
          width: 480,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: switch (f.kind) {
                  FieldKind.select => DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: values[f.key] as String?,
                      decoration: InputDecoration(labelText: f.label),
                      items: [for (final o in f.options) DropdownMenuItem(value: o.code, child: Text(o.label))],
                      onChanged: (v) => setSt(() => values[f.key] = v),
                    ),
                  FieldKind.dynamicSelect => DropdownButtonFormField<String>(
                      initialValue: values[f.key] as String?,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: f.label),
                      items: [for (final o in dyn[f.key] ?? const <String>[]) DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setSt(() => values[f.key] = v),
                    ),
                  _ => TextField(controller: ctrls[f.key], autofocus: f == fields.first, decoration: InputDecoration(labelText: f.label)),
                },
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Créer', 'Create'))),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  for (final f in fields) {
    if (f.kind == FieldKind.text || f.kind == FieldKind.multiline) values[f.key] = ctrls[f.key]!.text.trim();
  }
  final missing = fields.where((f) => '${values[f.key] ?? ''}'.trim().isEmpty).toList();
  if (missing.isNotEmpty) {
    if (context.mounted) toast(context, '${tr('Champ obligatoire', 'Required field')} : ${missing.first.label}', error: true);
    return null;
  }
  return s.repo.create(type, values, parentId: parentId, projectId: projectId, visitId: visitId, roomId: roomId, lotCode: lotCode);
}

/// Ligne standard pour un enregistrement.
class EntityTile extends StatelessWidget {
  final Entity e;
  final VoidCallback? onTap;
  final Widget? leading;
  final Widget? trailing;
  final String? subtitle;
  const EntityTile(this.e, {super.key, this.onTap, this.leading, this.trailing, this.subtitle});
  @override
  Widget build(BuildContext context) {
    final def = typeDef(e.type);
    final statusOpts = def.statusKey == null ? null : def.fields.firstWhere((f) => f.key == def.statusKey).options;
    return ListTile(
      leading: leading,
      title: Text([if (e.ref.isNotEmpty) e.ref, if (e.title.isNotEmpty) e.title].join(' — '), maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: trailing ??
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (e.criticality.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 4), child: StatusChip(criticalities, e.criticality)),
            if (statusOpts != null) StatusChip(statusOpts, e.status),
            if (e.syncState == 'conflict') const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.call_split, color: kRed, size: 18)),
          ]),
      onTap: onTap,
    );
  }
}

/// Liste réactive d'enregistrements avec filtre texte.
class LiveEntityList extends StatefulWidget {
  final Stream<List<Entity>> stream;
  final Widget Function(BuildContext, Entity) itemBuilder;
  final String emptyText;
  final IconData emptyIcon;
  final bool filter;
  final bool Function(Entity)? where;
  final int Function(Entity, Entity)? sort;
  final bool shrink;
  const LiveEntityList({super.key, required this.stream, required this.itemBuilder, this.emptyText = '', this.emptyIcon = Icons.inbox_outlined, this.filter = true, this.where, this.sort, this.shrink = false});
  @override
  State<LiveEntityList> createState() => _LiveEntityListState();
}

class _LiveEntityListState extends State<LiveEntityList> {
  String _q = '';
  @override
  Widget build(BuildContext context) => StreamBuilder<List<Entity>>(
        stream: widget.stream,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()));
          var items = snap.data!;
          if (widget.where != null) items = items.where(widget.where!).toList();
          if (_q.isNotEmpty) {
            final q = _q.toLowerCase();
            items = items.where((e) => '${e.ref} ${e.title} ${e.data.values.whereType<String>().join(' ')}'.toLowerCase().contains(q)).toList();
          }
          if (widget.sort != null) items = [...items]..sort(widget.sort);
          final list = items.isEmpty
              ? EmptyState(widget.emptyIcon, _q.isEmpty ? widget.emptyText : tr('Aucun résultat.', 'No result.'))
              : ListView.separated(
                  shrinkWrap: widget.shrink,
                  physics: widget.shrink ? const NeverScrollableScrollPhysics() : null,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) => widget.itemBuilder(c, items[i]),
                );
          if (!widget.filter) return list;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: TextField(
                decoration: InputDecoration(prefixIcon: const Icon(Icons.filter_list), hintText: tr('Filtrer…', 'Filter…'), isDense: true, border: const OutlineInputBorder()),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
            ),
            if (widget.shrink) list else Expanded(child: list),
          ]);
        },
      );
}

/// Menu « … » standard : historique, dupliquer, supprimer.
class EntityMenu extends StatelessWidget {
  final Entity e;
  final bool allowDuplicate;
  final VoidCallback? onDeleted;
  const EntityMenu(this.e, {super.key, this.allowDuplicate = true, this.onDeleted});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'history':
            await showHistory(context, e);
          case 'dup':
            final d = await s.repo.duplicate(e.id, deep: true, overrides: {typeDef(e.type).titleKey: '${e.title} (${tr('copie', 'copy')})'});
            if (context.mounted) toast(context, '${tr('Dupliqué', 'Duplicated')} : ${d.title}');
          case 'delete':
            if (await confirm(context, tr('Supprimer', 'Delete'), tr('Placer « ${e.title} » et ses éléments dans la corbeille ?', 'Move "${e.title}" and its children to the trash?'), danger: true)) {
              await s.repo.softDelete(e.id);
              onDeleted?.call();
            }
        }
      },
      itemBuilder: (c) => [
        PopupMenuItem(value: 'history', child: Text(tr('Historique des versions', 'Version history'))),
        if (allowDuplicate && s.security.can(Perm.edit)) PopupMenuItem(value: 'dup', child: Text(tr('Dupliquer', 'Duplicate'))),
        if (s.security.can(Perm.delete)) PopupMenuItem(value: 'delete', child: Text(tr('Supprimer', 'Delete'))),
      ],
    );
  }
}

Future<void> showHistory(BuildContext context, Entity e) async {
  final s = AppServices.of(context);
  final h = await s.repo.history(e.id);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('${tr('Historique', 'History')} — ${e.title}'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: ListView(children: [
          for (final v in h.reversed)
            ExpansionTile(
              title: Text('v${v.version} · ${fmtDateTime(v.savedAt)} · ${v.origin}'),
              subtitle: Text(v.deviceId),
              children: [Padding(padding: const EdgeInsets.all(8), child: SelectableText(v.snapshot, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)))],
            ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Fermer', 'Close')))],
    ),
  );
}

String typeLabel(String type) => typeDef(type).label.toLowerCase();
String typePlural(String type) => typeDef(type).plural;

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../domain/schema.dart';
import '../../services/security/security_service.dart';
import 'ai_assist.dart';
import 'common.dart';

/// Formulaire générique piloté par le registre de schémas, avec
/// enregistrement automatique (600 ms après la dernière saisie).
class EntityForm extends StatefulWidget {
  final Entity entity;
  final List<String>? only;
  final Set<String> exclude;
  final String? section;
  final bool readOnly;
  final int columns;
  const EntityForm({super.key, required this.entity, this.only, this.exclude = const {}, this.section, this.readOnly = false, this.columns = 0});
  @override
  State<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends State<EntityForm> {
  final _ctrls = <String, TextEditingController>{};
  final _pending = <String, dynamic>{};
  final _deb = Debouncer();
  late Map<String, dynamic> _data;

  @override
  void initState() {
    super.initState();
    _data = Map.of(widget.entity.data);
  }

  @override
  void didUpdateWidget(covariant EntityForm old) {
    super.didUpdateWidget(old);
    if (old.entity.id != widget.entity.id) {
      _flush();
      _ctrls.clear();
      _data = Map.of(widget.entity.data);
    } else {
      // Mise à jour externe (synchronisation) : on n'écrase pas une saisie en cours.
      for (final e in widget.entity.data.entries) {
        if (_pending.containsKey(e.key)) continue;
        _data[e.key] = e.value;
        final c = _ctrls[e.key];
        final txt = e.value?.toString() ?? '';
        if (c != null && c.text != txt) c.text = txt;
      }
    }
  }

  @override
  void dispose() {
    _flush();
    _deb.dispose();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _flush() {
    if (_pending.isEmpty) return;
    final set = Map<String, dynamic>.of(_pending);
    _pending.clear();
    AppServices.of(context).repo.update(widget.entity.id, set: set);
  }

  void _set(String key, dynamic value, {bool immediate = false}) {
    _data[key] = value;
    _pending[key] = value;
    if (immediate) {
      _flush();
      setState(() {});
    } else {
      _deb(_flush);
    }
  }

  TextEditingController _ctrl(String key) => _ctrls.putIfAbsent(key, () => TextEditingController(text: _data[key]?.toString() ?? ''));

  @override
  Widget build(BuildContext context) {
    final def = typeDef(widget.entity.type);
    final canEdit = !widget.readOnly && AppServices.of(context).security.can(Perm.edit);
    final fields = def.fields.where((f) {
      if (widget.only != null && !widget.only!.contains(f.key)) return false;
      if (widget.exclude.contains(f.key)) return false;
      if (widget.section != null && f.section != widget.section) return false;
      if (f.key == 'logoSha') return false;
      return true;
    }).toList();
    final cols = widget.columns > 0 ? widget.columns : (isWide(context) ? 2 : 1);
    return LayoutBuilder(builder: (context, box) {
      final w = cols == 1 ? box.maxWidth : (box.maxWidth - 12) / 2;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final f in fields)
          SizedBox(
            width: (f.kind == FieldKind.multiline || f.kind == FieldKind.people || f.kind == FieldKind.stringList) ? box.maxWidth : w,
            child: _field(context, f, canEdit),
          ),
      ]);
    });
  }

  Widget _field(BuildContext context, FieldDef f, bool canEdit) {
    switch (f.kind) {
      case FieldKind.text:
      case FieldKind.multiline:
      case FieldKind.integer:
      case FieldKind.decimal:
        final numeric = f.kind == FieldKind.integer || f.kind == FieldKind.decimal;
        return TextField(
          controller: _ctrl(f.key),
          enabled: canEdit,
          minLines: f.kind == FieldKind.multiline ? 2 : 1,
          maxLines: f.kind == FieldKind.multiline ? 10 : 1,
          keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true, signed: true) : (f.kind == FieldKind.multiline ? TextInputType.multiline : TextInputType.text),
          decoration: InputDecoration(
            labelText: f.label + (f.required ? ' *' : ''),
            suffixText: f.unit,
            suffixIcon: f.kind == FieldKind.multiline && canEdit
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    if (f.dictation)
                      Tooltip(
                        message: tr('Dictée vocale : touche micro du clavier (iPad/iPhone) ou Win + H (Windows)', 'Voice dictation: keyboard mic (iPad/iPhone) or Win + H (Windows)'),
                        child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.mic_none, size: 20)),
                      ),
                    IconButton(
                      tooltip: tr('Formulations types', 'Standard phrases'),
                      icon: const Icon(Icons.format_quote_outlined, size: 20),
                      onPressed: () async {
                        final p = await pickPhrase(context);
                        if (p == null) return;
                        final c = _ctrl(f.key);
                        c.text = c.text.isEmpty ? p : '${c.text}\n$p';
                        _set(f.key, c.text, immediate: true);
                      },
                    ),
                    AiMenuButton(
                      text: () => _ctrl(f.key).text,
                      onResult: (r) {
                        _ctrl(f.key).text = r;
                        _set(f.key, r, immediate: true);
                      },
                    ),
                  ])
                : null,
          ),
          onChanged: (v) {
            if (numeric) {
              final n = num.tryParse(v.replaceAll(',', '.').trim());
              _set(f.key, v.trim().isEmpty ? null : (f.kind == FieldKind.integer ? n?.toInt() : n?.toDouble()));
            } else {
              _set(f.key, v);
            }
          },
          onEditingComplete: _flush,
        );
      case FieldKind.select:
        final v = _data[f.key]?.toString();
        return DropdownButtonFormField<String>(
          initialValue: f.options.any((o) => o.code == v) ? v : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: f.label),
          items: [
            DropdownMenuItem<String>(value: null, child: Text('—', style: TextStyle(color: Theme.of(context).hintColor))),
            for (final o in f.options)
              DropdownMenuItem(
                value: o.code,
                child: Row(children: [
                  if (o.color != null) Padding(padding: const EdgeInsets.only(right: 8), child: CircleAvatar(radius: 5, backgroundColor: o.color)),
                  Flexible(child: Text(o.label, overflow: TextOverflow.ellipsis)),
                ]),
              ),
          ],
          onChanged: canEdit ? (x) => _set(f.key, x, immediate: true) : null,
        );
      case FieldKind.dynamicSelect:
        return _DynamicSelect(field: f, value: _data[f.key]?.toString(), enabled: canEdit, onChanged: (x) => _set(f.key, x, immediate: true));
      case FieldKind.date:
      case FieldKind.time:
        final v = _data[f.key]?.toString() ?? '';
        final isDate = f.kind == FieldKind.date;
        return InkWell(
          onTap: !canEdit
              ? null
              : () async {
                  if (isDate) {
                    final init = DateTime.tryParse(v) ?? DateTime.now();
                    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(1990), lastDate: DateTime(2100));
                    if (d != null) _set(f.key, d.toIso8601String().substring(0, 10), immediate: true);
                  } else {
                    final parts = v.split(':');
                    final t = await showTimePicker(context: context, initialTime: parts.length == 2 ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts[1]) ?? 0) : TimeOfDay.now());
                    if (t != null) _set(f.key, '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}', immediate: true);
                  }
                },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: f.label,
              suffixIcon: v.isNotEmpty && canEdit
                  ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: () => _set(f.key, null, immediate: true))
                  : Icon(isDate ? Icons.event : Icons.schedule, size: 20),
            ),
            child: Text(isDate ? fmtIsoDate(v) : v),
          ),
        );
      case FieldKind.boolean:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          value: _data[f.key] == true,
          onChanged: canEdit ? (x) => _set(f.key, x, immediate: true) : null,
        );
      case FieldKind.people:
        return PeopleEditor(
          label: f.label,
          value: (_data[f.key] is List) ? List<Map<String, dynamic>>.from((_data[f.key] as List).map((e) => Map<String, dynamic>.from(e as Map))) : [],
          enabled: canEdit,
          onChanged: (v) => _set(f.key, v, immediate: true),
        );
      case FieldKind.stringList:
        return StringListEditor(
          label: f.label,
          value: (_data[f.key] is List) ? List<String>.from((_data[f.key] as List).map((e) => '$e')) : [],
          enabled: canEdit,
          onChanged: (v) => _set(f.key, v, immediate: true),
        );
      case FieldKind.multiselect:
        final sel = (_data[f.key] is List) ? List<String>.from((_data[f.key] as List).map((e) => '$e')) : <String>[];
        return InputDecorator(
          decoration: InputDecoration(labelText: f.label),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in f.options)
              FilterChip(
                label: Text(o.label),
                selected: sel.contains(o.code),
                onSelected: canEdit ? (x) => _set(f.key, x ? [...sel, o.code] : sel.where((c) => c != o.code).toList(), immediate: true) : null,
              ),
          ]),
        );
      case FieldKind.ref:
        return InputDecorator(decoration: InputDecoration(labelText: f.label), child: Text(_data[f.key]?.toString() ?? ''));
    }
  }
}

class _DynamicSelect extends StatelessWidget {
  final FieldDef field;
  final String? value;
  final bool enabled;
  final ValueChanged<String?> onChanged;
  const _DynamicSelect({required this.field, required this.value, required this.enabled, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final repo = AppServices.of(context).repo;
    return StreamBuilder<List<Entity>>(
      stream: repo.watchList(type: field.refType),
      builder: (context, snap) {
        final items = snap.data ?? const <Entity>[];
        final isLot = field.refType == 'lot_def';
        final opts = [for (final e in items) (isLot ? e.s('code') : e.title, isLot ? '${e.s('code')} — ${e.s('name')}' : e.title)];
        final has = opts.any((o) => o.$1 == value);
        return DropdownButtonFormField<String>(
          initialValue: has ? value : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: field.label),
          items: [
            const DropdownMenuItem<String>(value: null, child: Text('—')),
            for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: enabled ? onChanged : null,
        );
      },
    );
  }
}

class PeopleEditor extends StatelessWidget {
  final String label;
  final List<Map<String, dynamic>> value;
  final bool enabled;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;
  const PeopleEditor({super.key, required this.label, required this.value, required this.enabled, required this.onChanged});

  Future<Map<String, dynamic>?> _edit(BuildContext context, Map<String, dynamic> p) async {
    final keys = [('name', tr('Nom', 'Name')), ('company', tr('Société', 'Company')), ('role', tr('Fonction', 'Role')), ('email', 'E-mail'), ('phone', tr('Téléphone', 'Phone'))];
    final ctrls = {for (final k in keys) k.$1: TextEditingController(text: p[k.$1]?.toString() ?? '')};
    var present = p['present'] != false;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(label),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final k in keys) Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: ctrls[k.$1], decoration: InputDecoration(labelText: k.$2))),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('Présent', 'Present')), value: present, onChanged: (v) => set(() => present = v)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, {for (final k in keys) k.$1: ctrls[k.$1]!.text.trim(), 'present': present}), child: const Text('OK')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < value.length; i++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(value[i]['present'] == false ? Icons.person_off_outlined : Icons.person_outline),
              title: Text('${value[i]['name'] ?? ''}'),
              subtitle: Text([value[i]['company'], value[i]['role'], value[i]['email'], value[i]['phone']].where((e) => e != null && '$e'.isNotEmpty).join(' · ')),
              onTap: !enabled
                  ? null
                  : () async {
                      final r = await _edit(context, value[i]);
                      if (r != null) onChanged([...value]..[i] = r);
                    },
              trailing: enabled ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => onChanged([...value]..removeAt(i))) : null,
            ),
          if (enabled)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.person_add_alt),
                label: Text(tr('Ajouter', 'Add')),
                onPressed: () async {
                  final r = await _edit(context, {});
                  if (r != null && (r['name'] as String).isNotEmpty) onChanged([...value, r]);
                },
              ),
            ),
        ]),
      );
}

class StringListEditor extends StatelessWidget {
  final String label;
  final List<String> value;
  final bool enabled;
  final ValueChanged<List<String>> onChanged;
  const StringListEditor({super.key, required this.label, required this.value, required this.enabled, required this.onChanged});
  @override
  Widget build(BuildContext context) => InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (var i = 0; i < value.length; i++) InputChip(label: Text(value[i]), onDeleted: enabled ? () => onChanged([...value]..removeAt(i)) : null),
          if (enabled)
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(tr('Ajouter', 'Add')),
              onPressed: () async {
                final t = await promptText(context, label);
                if (t != null && t.trim().isNotEmpty) onChanged([...value, t.trim()]);
              },
            ),
        ]),
      );
}

/// Sélection d'une formulation dans la bibliothèque.
Future<String?> pickPhrase(BuildContext context, {String? lot}) async {
  final repo = AppServices.of(context).repo;
  final all = await repo.list(type: 'phrase');
  if (!context.mounted) return null;
  var filter = '';
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final items = all.where((p) => filter.isEmpty || p.s('text').toLowerCase().contains(filter.toLowerCase())).toList()
        ..sort((a, b) => (lot != null && a.s('lot') == lot ? 0 : 1).compareTo(lot != null && b.s('lot') == lot ? 0 : 1));
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('Rechercher une formulation', 'Search a phrase')), onChanged: (v) => set(() => filter = v)),
            ),
            Expanded(
              child: ListView(children: [
                for (final p in items)
                  ListTile(
                    title: Text(I18n.isFr || p.s('textEn').isEmpty ? p.s('text') : p.s('textEn')),
                    subtitle: Text([optLabel(const [Opt('observation', 'Observation', 'Observation'), Opt('diagnostic', 'Diagnostic', 'Diagnosis'), Opt('recommandation', 'Recommandation', 'Recommendation'), Opt('conclusion', 'Conclusion', 'Conclusion')], p.s('category')), p.s('lot')].where((e) => e.isNotEmpty).join(' · ')),
                    onTap: () => Navigator.pop(c, I18n.isFr || p.s('textEn').isEmpty ? p.s('text') : p.s('textEn')),
                  ),
              ]),
            ),
          ]),
        ),
      );
    }),
  );
}

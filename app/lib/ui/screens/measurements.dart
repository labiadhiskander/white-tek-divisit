import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/calculators.dart';
import '../../services/security/security_service.dart';
import '../../services/visit_service.dart';
import '../nav.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/photos.dart';

class MeasurementsTab extends StatelessWidget {
  final Entity visit;
  const MeasurementsTab({super.key, required this.visit});
  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final canEdit = s.security.can(Perm.edit);
    return Scaffold(
      floatingActionButton: canEdit
          ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              FloatingActionButton.small(heroTag: 'calc', tooltip: tr('Calculateurs', 'Calculators'), onPressed: () => push(context, CalculatorsScreen(visit: visit)), child: const Icon(Icons.calculate_outlined)),
              const SizedBox(height: 8),
              FloatingActionButton.extended(
                heroTag: 'mes',
                onPressed: () async {
                  final m = await s.visits.createMeasurement(visit, {'label': '', 'kind': 'autre'});
                  if (context.mounted) await editMeasurement(context, visit, m);
                },
                icon: const Icon(Icons.add),
                label: Text(tr('Relevé', 'Measurement')),
              ),
            ])
          : null,
      body: LiveEntityList(
        stream: s.repo.watchList(type: 'measurement', visitId: visit.id),
        emptyIcon: Icons.straighten,
        emptyText: tr('Aucun relevé.', 'No measurement.'),
        sort: (a, b) => a.ref.compareTo(b.ref),
        itemBuilder: (c, m) {
          final sug = ThresholdEval.evaluate((m.data['value'] as num?)?.toDouble(), m.s('expected'));
          return ListTile(
            leading: Icon(sug == ThresholdSuggestion.outside ? Icons.warning_amber : Icons.straighten, color: sug == ThresholdSuggestion.outside ? kOrange : null),
            title: Text('${m.ref} — ${m.s('label')}'),
            subtitle: Text([
              '${m.s('value')} ${m.s('unit')}',
              if (m.s('expected').isNotEmpty) '${tr('attendu', 'expected')} ${m.s('expected')}',
              if (m.s('instrument').isNotEmpty) m.s('instrument'),
              m.s('measuredAt'),
            ].join(' · ')),
            onTap: () => editMeasurement(c, visit, m),
          );
        },
      ),
    );
  }
}

Future<void> editMeasurement(BuildContext context, Entity visit, Entity m) async {
  final s = AppServices.of(context);
  final rooms = await s.repo.list(type: 'room', projectId: visit.projectId);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (c) => StreamBuilder<Entity?>(
      stream: s.repo.watch(m.id),
      builder: (c, snap) {
        final e = snap.data ?? m;
        final sug = ThresholdEval.evaluate((e.data['value'] as num?)?.toDouble(), e.s('expected'));
        return Padding(
          padding: EdgeInsets.only(left: 16, right: 16, bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: ListView(shrinkWrap: true, children: [
            Text('${tr('Relevé', 'Measurement')} ${e.ref}', style: Theme.of(c).textTheme.titleMedium),
            DropdownButtonFormField<String>(
              initialValue: rooms.any((r) => r.id == e.roomId) ? e.roomId : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Local', 'Room')),
              items: [for (final r in rooms) DropdownMenuItem(value: r.id, child: Text(r.title))],
              onChanged: (v) => s.repo.update(e.id, roomId: v),
            ),
            if (sug != ThresholdSuggestion.none) ListTile(leading: const Icon(Icons.info_outline), title: Text(suggestionLabel(sug))),
            EntityForm(entity: e, readOnly: !s.security.can(Perm.edit)),
            PhotoStrip(PhotoTarget(parentId: e.id, visitId: visit.id, projectId: visit.projectId, roomId: e.roomId, defaultCaption: e.s('label'))),
            Row(children: [
              const Spacer(),
              TextButton.icon(
                onPressed: () async {
                  if (await confirm(c, tr('Supprimer', 'Delete'), tr('Supprimer ce relevé ?', 'Delete this measurement?'), danger: true)) {
                    await s.repo.softDelete(e.id);
                    if (c.mounted) Navigator.pop(c);
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: Text(tr('Supprimer', 'Delete')),
              ),
            ]),
            const SizedBox(height: 16),
          ]),
        );
      },
    ),
  );
}

/// Calculateurs techniques : formule et hypothèses affichées et conservées.
class CalculatorsScreen extends StatefulWidget {
  final Entity? visit;
  const CalculatorsScreen({super.key, this.visit});
  @override
  State<CalculatorsScreen> createState() => _CalculatorsScreenState();
}

class _CalculatorsScreenState extends State<CalculatorsScreen> {
  Calculator _calc = calculators.first;
  final _ctrls = <String, TextEditingController>{};
  CalcResult? _res;
  String? _err;

  TextEditingController _ctrl(CalcInput i) => _ctrls.putIfAbsent('${_calc.id}.${i.key}', () => TextEditingController(text: i.defaultValue?.toString() ?? ''));

  void _compute() {
    final v = <String, double>{};
    for (final i in _calc.inputs) {
      final x = double.tryParse(_ctrl(i).text.replaceAll(',', '.'));
      if (x == null) {
        setState(() {
          _err = '${tr('Valeur manquante', 'Missing value')} : ${i.label}';
          _res = null;
        });
        return;
      }
      v[i.key] = x;
    }
    try {
      setState(() {
        _res = _calc.compute(v);
        _err = null;
      });
    } catch (e) {
      setState(() => _err = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Calculateurs techniques', 'Technical calculators'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          initialValue: _calc.id,
          isExpanded: true,
          items: [for (final c in calculators) DropdownMenuItem(value: c.id, child: Text(c.name))],
          onChanged: (v) => setState(() {
            _calc = calculators.firstWhere((c) => c.id == v);
            _res = null;
          }),
        ),
        const SizedBox(height: 12),
        for (final i in _calc.inputs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: _ctrl(i),
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(labelText: i.label, suffixText: i.unit),
              onSubmitted: (_) => _compute(),
            ),
          ),
        FilledButton.icon(onPressed: _compute, icon: const Icon(Icons.calculate), label: Text(tr('Calculer', 'Compute'))),
        if (_err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err!, style: const TextStyle(color: kRed))),
        if (_res != null)
          Card(
            margin: const EdgeInsets.only(top: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_fmt(_res!.value)} ${_res!.unit}', style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text('${tr('Formule', 'Formula')} : ${_res!.formula}'),
                const SizedBox(height: 4),
                Text(tr('Hypothèses :', 'Assumptions:')),
                for (final h in _res!.hypotheses) Text('• $h'),
                if (widget.visit != null && s.security.can(Perm.edit)) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      final inputs = [for (final i in _calc.inputs) '${i.label} = ${_ctrl(i).text} ${i.unit}'].join(' ; ');
                      final m = await s.visits.createMeasurement(widget.visit!, {
                        'label': _calc.name,
                        'kind': 'autre',
                        'value': double.parse(_fmt(_res!.value)),
                        'unit': _res!.unit,
                        'calcFormula': '${_res!.formula} — $inputs — ${tr('Hypothèses', 'Assumptions')} : ${_res!.hypotheses.join(' ; ')}',
                        'comment': tr('Valeur calculée (non mesurée)', 'Computed value (not measured)'),
                      });
                      if (context.mounted) toast(context, '${tr('Enregistré', 'Saved')} : ${m.ref}');
                    },
                    icon: const Icon(Icons.save_outlined),
                    label: Text(tr('Enregistrer dans la visite', 'Save to visit')),
                  ),
                ],
              ]),
            ),
          ),
      ]),
    );
  }
}

String _fmt(double v) => v.abs() >= 100 ? v.toStringAsFixed(1) : v.toStringAsFixed(2);

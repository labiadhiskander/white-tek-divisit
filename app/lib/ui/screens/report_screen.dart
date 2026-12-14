import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../domain/options.dart';
import '../../services/report/report_builder.dart';
import '../../services/security/security_service.dart';
import '../widgets/common.dart';
import '../widgets/entity_form.dart';
import '../widgets/entity_list.dart';
import '../widgets/files.dart';
import '../widgets/signature_pad.dart';

Future<Entity?> newReportFlow(BuildContext context, Entity visit) async {
  final s = AppServices.of(context);
  String kind = 'rapport_technique', level = 'standard';
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setSt) => AlertDialog(
        title: Text(tr('Nouveau rapport', 'New report')),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: kind,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Type de rapport', 'Report type')),
              items: [for (final o in reportKinds) DropdownMenuItem(value: o.code, child: Text(o.label))],
              onChanged: (v) => setSt(() {
                kind = v!;
                if (kind == 'photographique') level = 'photo';
              }),
            ),
            DropdownButtonFormField<String>(
              initialValue: level,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('Niveau de détail', 'Detail level')),
              items: [for (final o in reportLevels) DropdownMenuItem(value: o.code, child: Text(o.label))],
              onChanged: (v) => setSt(() => level = v!),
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
  final n = await s.repo.count('report', where: 'visit_id = ?', args: [visit.id]);
  return s.repo.create('report', {
    'title': optLabel(reportKinds, kind),
    'docRef': '${visit.s('number')}-R${(n + 1).toString().padLeft(2, '0')}',
    'kind': kind,
    'level': level,
    'status': 'brouillon',
    'revision': 'V0.1',
    'date': DateTime.now().toIso8601String().substring(0, 10),
    'orientation': 'portrait',
    'photoLayout': 'left',
    'photoMaxSide': 1600,
    'photoQuality': 75,
    'onlySelectedPhotos': true,
    'revisions': [
      {'index': 'V0.1', 'date': DateTime.now().toIso8601String().substring(0, 10), 'author': s.security.current.value?.name ?? '', 'description': 'Création du document'}
    ],
  }, parentId: visit.id, visitId: visit.id, projectId: visit.projectId);
}

/// Transition de workflow : (de, vers, droit requis, libellé, clé d'approbation à signer).
class _Step {
  final String from, to;
  final Perm perm;
  final String fr, en;
  final String? approval;
  const _Step(this.from, this.to, this.perm, this.fr, this.en, [this.approval]);
}

const _steps = [
  _Step('brouillon', 'redaction', Perm.writeReport, 'Commencer la rédaction', 'Start writing'),
  _Step('redaction', 'a_verifier', Perm.writeReport, 'Soumettre à vérification', 'Submit for checking', 'author'),
  _Step('a_verifier', 'a_approuver', Perm.verifyReport, 'Vérifié — soumettre à approbation', 'Checked — submit for approval', 'checker'),
  _Step('a_verifier', 'redaction', Perm.verifyReport, 'Renvoyer en rédaction', 'Send back to writing'),
  _Step('a_approuver', 'valide', Perm.approveReport, 'Approuver', 'Approve', 'approver'),
  _Step('a_approuver', 'redaction', Perm.approveReport, 'Refuser — renvoyer en rédaction', 'Reject — back to writing'),
  _Step('valide', 'diffuse', Perm.issueReport, 'Diffuser', 'Issue'),
  _Step('diffuse', 'archive', Perm.issueReport, 'Archiver', 'Archive'),
];

String nextIndex(String cur, {bool major = false}) {
  final m = RegExp(r'V?(\d+)\.(\d+)').firstMatch(cur);
  final a = int.tryParse(m?.group(1) ?? '0') ?? 0, b = int.tryParse(m?.group(2) ?? '1') ?? 1;
  return major ? 'V${a + 1}.0' : 'V$a.${b + 1}';
}

class ReportScreen extends StatelessWidget {
  final String reportId;
  const ReportScreen({super.key, required this.reportId});

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    return StreamBuilder<Entity?>(
      stream: s.repo.watch(reportId),
      builder: (context, snap) {
        final r = snap.data;
        if (r == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        final locked = {'valide', 'diffuse', 'archive'}.contains(r.status);
        final canWrite = s.security.can(Perm.writeReport) && !locked;
        final steps = _steps.where((t) => t.from == r.status && s.security.can(t.perm)).toList();
        final disabled = r.strings('disabledSections').toSet();
        return Scaffold(
          appBar: AppBar(
            title: Text('${r.s('docRef')} — ${r.title}', overflow: TextOverflow.ellipsis),
            actions: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: StatusChip(reportStatuses, r.status, dense: false)),
              EntityMenu(r, onDeleted: () => Navigator.of(context).maybePop()),
            ],
          ),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            SectionCard(
              title: tr('Produire le rapport', 'Produce the report'),
              icon: Icons.picture_as_pdf_outlined,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(onPressed: () => _preview(context, r), icon: const Icon(Icons.preview_outlined), label: Text(tr('Aperçu / impression', 'Preview / print'))),
                FilledButton.tonalIcon(onPressed: () => _export(context, r, 'pdf'), icon: const Icon(Icons.picture_as_pdf), label: const Text('PDF')),
                FilledButton.tonalIcon(onPressed: () => _export(context, r, 'docx'), icon: const Icon(Icons.description), label: Text(tr('Word (modifiable)', 'Word (editable)'))),
                OutlinedButton.icon(onPressed: () => _export(context, r, 'zip'), icon: const Icon(Icons.folder_zip_outlined), label: Text(tr('Dossier ZIP', 'ZIP package'))),
              ]),
            ),
            SectionCard(
              title: tr('Circuit de validation', 'Validation workflow'),
              icon: Icons.approval_outlined,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  for (final o in reportStatuses) ...[
                    Opacity(opacity: o.code == r.status ? 1 : 0.45, child: StatusChip(reportStatuses, o.code)),
                    if (o != reportStatuses.last) const Icon(Icons.chevron_right, size: 16),
                  ],
                ]),
                const SizedBox(height: 8),
                Text('${tr('Indice', 'Revision')} : ${r.s('revision')}'),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final t in steps) FilledButton.tonal(onPressed: () => _transition(context, r, t), child: Text(tr(t.fr, t.en))),
                  if ((r.status == 'valide' || r.status == 'diffuse') && s.security.can(Perm.writeReport))
                    OutlinedButton.icon(onPressed: () => _newIndex(context, r), icon: const Icon(Icons.restart_alt), label: Text(tr('Nouvel indice', 'New revision'))),
                  if (steps.isEmpty && r.status != 'archive') Text(tr('Aucune action disponible pour votre rôle à cette étape.', 'No action available for your role at this step.'), style: Theme.of(context).textTheme.bodySmall),
                ]),
                const Divider(),
                for (final k in const ['author', 'checker', 'approver'])
                  Builder(builder: (c) {
                    final a = Map<String, dynamic>.from((r.data['approvals'] ?? {})[k] ?? {});
                    final label = {'author': tr('Rédaction', 'Author'), 'checker': tr('Vérification', 'Check'), 'approver': tr('Approbation', 'Approval')}[k]!;
                    return ListTile(
                      dense: true,
                      leading: Icon(a.isEmpty ? Icons.radio_button_unchecked : Icons.check_circle, color: a.isEmpty ? null : kGreen),
                      title: Text(label),
                      subtitle: Text(a.isEmpty ? '—' : '${a['name']} · ${fmtIsoDate('${a['date']}')}${'${a['comment'] ?? ''}'.isEmpty ? '' : ' · ${a['comment']}'}${a['signatureSha'] != null ? ' · ✍' : ''}'),
                    );
                  }),
                const Divider(),
                Text(tr('Historique des indices', 'Revision history'), style: const TextStyle(fontWeight: FontWeight.w600)),
                for (final rev in r.maps('revisions')) Text('${rev['index']} · ${fmtIsoDate('${rev['date']}')} · ${rev['author']} · ${rev['description']}'),
              ]),
            ),
            if (locked)
              Card(color: kBlue.withValues(alpha: 0.1), child: ListTile(leading: const Icon(Icons.lock_outline), title: Text(tr('Rapport validé : verrouillé. Créez un nouvel indice pour le modifier.', 'Validated report: locked. Create a new revision to edit it.')))),
            SectionCard(title: tr('Identification', 'Identification'), icon: Icons.badge_outlined, child: EntityForm(entity: r, readOnly: !canWrite, exclude: const {'status'})),
            SectionCard(
              title: tr('Mise en page', 'Layout'),
              icon: Icons.tune,
              child: Column(children: [
                _Choice(label: tr('Orientation', 'Orientation'), value: r.s('orientation').isEmpty ? 'portrait' : r.s('orientation'), options: {'portrait': tr('Portrait', 'Portrait'), 'landscape': tr('Paysage', 'Landscape')}, enabled: canWrite, onChanged: (v) => s.repo.update(r.id, set: {'orientation': v})),
                _Choice(label: tr('Tableaux photographiques', 'Photo tables'), value: r.s('photoLayout').isEmpty ? 'left' : r.s('photoLayout'), options: {for (final o in photoLayouts) o.code: o.label}, enabled: canWrite, onChanged: (v) => s.repo.update(r.id, set: {'photoLayout': v})),
                _Choice(
                  label: tr('Compression des photos', 'Photo compression'),
                  value: '${r.data['photoMaxSide'] ?? 1600}',
                  options: {'1024': tr('Légère (1024 px)', 'Light (1024 px)'), '1600': tr('Standard (1600 px)', 'Standard (1600 px)'), '2400': tr('Haute (2400 px)', 'High (2400 px)')},
                  enabled: canWrite,
                  onChanged: (v) => s.repo.update(r.id, set: {'photoMaxSide': int.parse(v), 'photoQuality': v == '1024' ? 65 : (v == '2400' ? 85 : 75)}),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: r.data['onlySelectedPhotos'] != false,
                  onChanged: canWrite ? (v) => s.repo.update(r.id, set: {'onlySelectedPhotos': v}) : null,
                  title: Text(tr('Uniquement les photos cochées « inclure au rapport »', 'Only photos marked "include in report"')),
                ),
              ]),
            ),
            SectionCard(
              title: tr('Sections du rapport', 'Report sections'),
              icon: Icons.list_alt,
              child: Column(children: [
                for (final e in reportSectionIds.entries)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: !disabled.contains(e.key),
                    onChanged: canWrite
                        ? (v) {
                            final d = {...disabled};
                            v == true ? d.remove(e.key) : d.add(e.key);
                            s.repo.update(r.id, set: {'disabledSections': d.toList()});
                          }
                        : null,
                    title: Text(e.value),
                  ),
                Text(tr('Le niveau de détail choisi filtre également les sections.', 'The selected detail level also filters sections.'), style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Future<void> _transition(BuildContext context, Entity r, _Step t) async {
    final s = AppServices.of(context);
    final user = s.security.current.value;
    final set = <String, dynamic>{'status': t.to};
    if (t.approval != null) {
      final comment = await promptText(context, tr('Commentaire (facultatif)', 'Comment (optional)'));
      if (comment == null || !context.mounted) return;
      final sig = await captureSignature(context, user?.name ?? '');
      final approvals = Map<String, dynamic>.from(r.data['approvals'] ?? {});
      approvals[t.approval!] = {
        'name': user?.name ?? '',
        'userId': user?.id,
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'comment': comment,
        if (sig != null) 'signatureSha': await s.media.put(sig, 'signature_${t.approval}.png'),
      };
      set['approvals'] = approvals;
    } else if (!await confirm(context, tr(t.fr, t.en), '${optLabel(reportStatuses, r.status)} → ${optLabel(reportStatuses, t.to)}')) {
      return;
    }
    if (t.to == 'diffuse') {
      set['revisions'] = [
        ...r.maps('revisions'),
        {'index': r.s('revision'), 'date': DateTime.now().toIso8601String().substring(0, 10), 'author': user?.name ?? '', 'description': 'Diffusion'}
      ];
    }
    await s.repo.update(r.id, set: set);
    await s.repo.log('report_status', 'report', r.id, '${r.status} → ${t.to}');
  }

  Future<void> _newIndex(BuildContext context, Entity r) async {
    final s = AppServices.of(context);
    final desc = await promptText(context, tr('Motif de la révision', 'Reason for revision'));
    if (desc == null || desc.trim().isEmpty) return;
    final idx = nextIndex(r.s('revision'));
    await s.repo.update(r.id, set: {
      'revision': idx,
      'status': 'redaction',
      'approvals': <String, dynamic>{},
      'revisions': [
        ...r.maps('revisions'),
        {'index': idx, 'date': DateTime.now().toIso8601String().substring(0, 10), 'author': s.security.current.value?.name ?? '', 'description': desc.trim()}
      ],
    });
    await s.repo.log('report_revision', 'report', r.id, idx);
  }

  Future<Entity?> _visit(BuildContext context, Entity r) => AppServices.of(context).repo.get(r.visitId!);

  Future<void> _preview(BuildContext context, Entity r) async {
    final s = AppServices.of(context);
    final v = await _visit(context, r);
    if (v == null || !context.mounted) return;
    final ex = await s.exporter();
    final bytes = await runBusy(context, tr('Génération du rapport…', 'Generating report…'), () => ex.pdf(v, r));
    if (bytes == null || !context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(r.s('docRef'))),
        body: PdfPreview(build: (_) async => bytes, pdfFileName: '${safeFileName(r.s('docRef'))}.pdf', canChangePageFormat: false, canChangeOrientation: false, canDebug: false),
      ),
    ));
  }

  Future<void> _export(BuildContext context, Entity r, String fmt) async {
    final s = AppServices.of(context);
    final v = await _visit(context, r);
    if (v == null || !context.mounted) return;
    final ex = await s.exporter();
    if (!context.mounted) return;
    final name = safeFileName('${r.s('docRef')}_${r.s('revision')}');
    final bytes = await runBusy(context, tr('Génération…', 'Generating…'), () => switch (fmt) { 'pdf' => ex.pdf(v, r), 'docx' => ex.docx(v, r), _ => ex.visitZip(v, r) });
    if (bytes == null || !context.mounted) return;
    await s.repo.log('export', 'report', r.id, fmt);
    if (!context.mounted) return;
    await saveOrShare(context, '$name.$fmt', bytes, mime: mimeTypes[fmt] ?? 'application/octet-stream');
  }
}

class _Choice extends StatelessWidget {
  final String label;
  final String value;
  final Map<String, String> options;
  final bool enabled;
  final ValueChanged<String> onChanged;
  const _Choice({required this.label, required this.value, required this.options, required this.enabled, required this.onChanged});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DropdownButtonFormField<String>(
          initialValue: options.containsKey(value) ? value : options.keys.first,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: enabled ? (v) => onChanged(v!) : null,
        ),
      );
}

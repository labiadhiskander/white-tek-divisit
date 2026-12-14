import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../services/ai/ai_service.dart';
import '../../services/security/security_service.dart';
import 'common.dart';

const aiTaskLabels = <AiTask, (String, String)>{
  AiTask.reformulate: ('Reformuler professionnellement', 'Professional rewording'),
  AiTask.spellcheck: ('Corriger l\'orthographe', 'Spell-check'),
  AiTask.structure: ('Structurer des notes brutes', 'Structure raw notes'),
  AiTask.recommend: ('Proposer des recommandations', 'Suggest recommendations'),
  AiTask.conclusion: ('Préparer la conclusion', 'Draft the conclusion'),
  AiTask.summarizeAnomalies: ('Synthétiser les anomalies', 'Summarize issues'),
  AiTask.translateFrEn: ('Traduire FR → EN', 'Translate FR → EN'),
  AiTask.translateEnFr: ('Traduire EN → FR', 'Translate EN → FR'),
};

/// Consentement explicite, appel, puis validation humaine. Retourne le texte
/// accepté (éventuellement modifié) ou null.
Future<String?> aiAssist(BuildContext context, AiTask task, String text, {Uint8List? image}) async {
  final s = AppServices.of(context);
  if (!s.security.can(Perm.useAi)) {
    toast(context, tr('Droit insuffisant pour utiliser l\'IA', 'Not allowed to use AI'), error: true);
    return null;
  }
  final cfg = await s.ai.config();
  if (!cfg.enabled) {
    if (context.mounted) toast(context, tr('Module IA désactivé (Paramètres > IA)', 'AI module disabled (Settings > AI)'));
    return null;
  }
  if (!context.mounted) return null;
  final ok = await confirm(
    context,
    tr('Envoyer à l\'IA ?', 'Send to AI?'),
    '${tr('Destination', 'Destination')} : ${s.ai.describeDestination(cfg)}\n\n'
        '${tr('Données envoyées', 'Data sent')} : ${text.length} ${tr('caractères', 'characters')}${image != null ? tr(' + 1 photographie', ' + 1 photo') : ''}.\n\n'
        '${tr('Ne transmettez pas d\'informations confidentielles sans autorisation du client. Le résultat devra être validé.', 'Do not send confidential data without client authorisation. The result must be validated.')}',
    ok: tr('J\'autorise l\'envoi', 'I authorise'),
  );
  if (!ok || !context.mounted) return null;
  final result = await runBusy(context, tr('Traitement IA…', 'AI processing…'), () => s.ai.run(task, text, consented: true, image: image));
  if (result == null || !context.mounted) return null;
  final ctrl = TextEditingController(text: result);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Proposition IA — validation requise', 'AI proposal — review required')),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Texte d\'origine', 'Original'), style: Theme.of(c).textTheme.labelLarge),
            Container(
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.symmetric(vertical: 6),
              color: Theme.of(c).colorScheme.surfaceContainerHighest,
              child: Text(text.isEmpty ? '—' : text),
            ),
            Text(tr('Proposition (modifiable)', 'Proposal (editable)'), style: Theme.of(c).textTheme.labelLarge),
            const SizedBox(height: 6),
            TextField(controller: ctrl, minLines: 4, maxLines: 14),
            const SizedBox(height: 8),
            Text(
              tr('Vérifiez qu\'aucune mesure, référence ou constat n\'a été inventé avant d\'accepter.', 'Check that no measurement, reference or finding was invented before accepting.'),
              style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 12),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Rejeter', 'Reject'))),
        FilledButton(
          onPressed: () async {
            await s.repo.log('ai_accepted', '', '', task.name);
            if (c.mounted) Navigator.pop(c, ctrl.text);
          },
          child: Text(tr('Valider et utiliser', 'Validate and use')),
        ),
      ],
    ),
  );
}

class AiMenuButton extends StatelessWidget {
  final String Function() text;
  final void Function(String) onResult;
  final List<AiTask> tasks;
  const AiMenuButton({super.key, required this.text, required this.onResult, this.tasks = const [AiTask.reformulate, AiTask.spellcheck, AiTask.structure, AiTask.recommend, AiTask.translateFrEn, AiTask.translateEnFr]});
  @override
  Widget build(BuildContext context) => PopupMenuButton<AiTask>(
        tooltip: tr('Assistant IA (facultatif)', 'AI assistant (optional)'),
        icon: const Icon(Icons.auto_awesome_outlined, size: 20),
        itemBuilder: (_) => [for (final t in tasks) PopupMenuItem(value: t, child: Text(tr(aiTaskLabels[t]!.$1, aiTaskLabels[t]!.$2)))],
        onSelected: (t) async {
          final r = await aiAssist(context, t, text());
          if (r != null) onResult(r);
        },
      );
}

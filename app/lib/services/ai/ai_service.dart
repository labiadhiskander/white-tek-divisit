import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../data/repository.dart';
import '../sync/sync_crypto.dart';

/// Module IA FACULTATIF. Désactivé par défaut ; l'application fonctionne
/// intégralement sans lui. Aucun envoi sans consentement explicite ;
/// chaque proposition est soumise à validation humaine dans l'interface.
enum AiTask { reformulate, spellcheck, structure, summarizeAnomalies, recommend, conclusion, translateFrEn, translateEnFr, nameplate, classifyPhoto }

class AiConfig {
  bool enabled;
  String provider; // 'anthropic' | 'openai_compatible' (Ollama, LM Studio, serveur privé…)
  String baseUrl;
  String model;
  bool localOnly; // n'autorise que des adresses du réseau local
  AiConfig({this.enabled = false, this.provider = 'anthropic', this.baseUrl = 'https://api.anthropic.com', this.model = 'claude-opus-5-5', this.localOnly = false});

  Map<String, String> toMap() => {'enabled': '$enabled', 'provider': provider, 'baseUrl': baseUrl, 'model': model, 'localOnly': '$localOnly'};
}

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

const _rules = '''Tu assistes un ingénieur d'un bureau d'études techniques (data centers, électricité CFO/CFA, CVC, sécurité incendie).
Règles impératives :
- N'invente JAMAIS de mesure, de valeur, d'observation, de référence normative, de date ni de diagnostic absent du texte fourni.
- Ne déclare jamais une installation conforme à une norme.
- Si une information manque, écris « [à compléter] ».
- Conserve la distinction : constat visuel, mesure réalisée, information déclarative, conclusion technique.
- Réponds uniquement par le texte demandé, sans préambule.''';

String promptFor(AiTask t) {
  switch (t) {
    case AiTask.reformulate:
      return 'Reformule le texte suivant en français professionnel, clair et factuel, pour un rapport technique.';
    case AiTask.spellcheck:
      return 'Corrige uniquement l\'orthographe, la grammaire et la ponctuation du texte suivant, sans changer le sens ni ajouter d\'information.';
    case AiTask.structure:
      return 'Transforme ces notes brutes en constats structurés (une ligne par constat, préfixée par sa nature entre crochets : [Constat visuel], [Mesure], [Déclaratif], [Conclusion]).';
    case AiTask.summarizeAnomalies:
      return 'Rédige une synthèse des anomalies listées ci-dessous, en les regroupant par criticité, sans en ajouter.';
    case AiTask.recommend:
      return 'Propose des recommandations techniques génériques correspondant strictement aux constats ci-dessous. Indique qu\'elles doivent être validées par l\'ingénieur.';
    case AiTask.conclusion:
      return 'Prépare un projet de conclusion de rapport de visite à partir des éléments ci-dessous uniquement.';
    case AiTask.translateFrEn:
      return 'Translate the following French technical text into professional English. Keep numbers, units and references unchanged.';
    case AiTask.translateEnFr:
      return 'Traduis le texte anglais suivant en français technique professionnel. Conserve nombres, unités et références.';
    case AiTask.nameplate:
      return 'Lis la plaque signalétique sur l\'image. Réponds en JSON avec les clés manufacturer, model, serial, year, power, capacity, other. Mets null pour toute valeur illisible ; ne devine rien.';
    case AiTask.classifyPhoto:
      return 'Décris en une ligne le sujet principal de la photo (type d\'équipement ou d\'élément de bâtiment), sans conclusion de conformité.';
  }
}

class AiService {
  final EntityRepository repo;
  final KeyStore keys;
  final http.Client _http;
  AiService(this.repo, this.keys, {http.Client? client}) : _http = client ?? http.Client();

  Future<AiConfig> config() async {
    final c = AiConfig();
    c.enabled = await repo.setting('ai.enabled') == 'true';
    c.provider = await repo.setting('ai.provider') ?? c.provider;
    c.baseUrl = await repo.setting('ai.baseUrl') ?? c.baseUrl;
    c.model = await repo.setting('ai.model') ?? c.model;
    c.localOnly = await repo.setting('ai.localOnly') == 'true';
    return c;
  }

  Future<void> save(AiConfig c, {String? apiKey}) async {
    for (final e in c.toMap().entries) {
      await repo.setSetting('ai.${e.key}', e.value);
    }
    if (apiKey != null) {
      if (apiKey.isEmpty) {
        await keys.delete('ai_api_key');
      } else {
        await keys.write('ai_api_key', Uint8List.fromList(utf8.encode(apiKey)));
      }
    }
    await repo.log('ai_config', '', '', 'enabled=${c.enabled} provider=${c.provider} url=${c.baseUrl}');
  }

  /// Description de ce qui sera envoyé (affichée dans la boîte de consentement).
  String describeDestination(AiConfig c) => '${c.provider == 'anthropic' ? 'API Anthropic' : 'Serveur compatible OpenAI'} — ${c.baseUrl} — modèle ${c.model}';

  /// Exécute une tâche. [consented] doit provenir d'une confirmation explicite de l'utilisateur.
  Future<String> run(AiTask task, String text, {required bool consented, Uint8List? image}) async {
    final c = await config();
    if (!c.enabled) throw AiException('Le module IA est désactivé dans les paramètres.');
    if (!consented) throw AiException('Envoi annulé : consentement non donné.');
    final host = Uri.parse(c.baseUrl).host;
    if (c.localOnly && !isPrivateHost(host)) throw AiException('Seule une IA locale est autorisée (paramètre administrateur).');
    final key = await keys.read('ai_api_key');
    await repo.log('ai_request', '', '', '${task.name} → ${c.baseUrl} (${text.length} car.${image != null ? ', 1 image' : ''})');
    final instruction = '${promptFor(task)}\n\n<texte>\n$text\n</texte>';
    if (c.provider == 'anthropic') {
      if (key == null) throw AiException('Clé API non configurée.');
      final r = await _http.post(Uri.parse('${c.baseUrl}/v1/messages'),
          headers: {
            'x-api-key': utf8.decode(key),
            'anthropic-version': '2026-10-21',
            'anthropic-beta': 'server-side-fallback-2026-07-01',
            'content-type': 'application/json',
          },
          body: jsonEncode({
            'model': c.model,
            'max_tokens': 16000,
            'system': _rules,
            'output_config': {'effort': 'low'},
            'fallbacks': 'default',
            'messages': [
              {
                'role': 'user',
                'content': [
                  if (image != null) {'type': 'image', 'source': {'type': 'base64', 'media_type': 'image/jpeg', 'data': base64Encode(image)}},
                  {'type': 'text', 'text': instruction},
                ]
              }
            ],
          }));
      if (r.statusCode != 200) throw AiException('Erreur API (${r.statusCode}) : ${r.body.length > 300 ? r.body.substring(0, 300) : r.body}');
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      if (m['stop_reason'] == 'refusal') throw AiException('Demande déclinée par le service IA.');
      return (m['content'] as List).where((b) => b['type'] == 'text').map((b) => b['text']).join('\n').trim();
    }
    // Fournisseur compatible OpenAI (IA locale : Ollama, LM Studio, vLLM…).
    final r = await _http.post(Uri.parse('${c.baseUrl}/v1/chat/completions'),
        headers: {'content-type': 'application/json', if (key != null) 'authorization': 'Bearer ${utf8.decode(key)}'},
        body: jsonEncode({
          'model': c.model,
          'messages': [
            {'role': 'system', 'content': _rules},
            {
              'role': 'user',
              'content': image == null
                  ? instruction
                  : [
                      {'type': 'text', 'text': instruction},
                      {'type': 'image_url', 'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(image)}'}}
                    ]
            },
          ],
        }));
    if (r.statusCode != 200) throw AiException('Erreur du serveur IA (${r.statusCode})');
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return ((m['choices'] as List).first['message']['content'] as String).trim();
  }
}

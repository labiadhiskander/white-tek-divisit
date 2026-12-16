import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../domain/options.dart';
import '../../data/db.dart';
import '../../data/entity.dart';
import '../../domain/schema.dart';
import '../../services/security/security_service.dart';
import '../../services/sync/sync_client.dart';
import '../../services/sync/sync_host.dart';
import '../nav.dart';
import '../widgets/common.dart';
import 'account_screens.dart';
import '../widgets/scanner.dart';
import 'companion_camera.dart';

/// Synchronise avec un hôte et affiche le résultat.
Future<SyncSummary?> runSync(BuildContext context, SyncPeerRow peer) async {
  final s = AppServices.of(context);
  final progress = ValueNotifier<SyncProgress>(const SyncProgress('…', 0, 0));
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: Text('${tr('Synchronisation', 'Sync')} — ${peer.name}'),
      content: ValueListenableBuilder<SyncProgress>(
        valueListenable: progress,
        builder: (c, p, _) => Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: p.total == 0 ? null : p.ratio),
          const SizedBox(height: 8),
          Text('${p.phase} ${p.total == 0 ? '' : '${p.done}/${p.total}'}'),
        ]),
      ),
    ),
  );
  try {
    final r = await s.client.sync(peer, onProgress: (p) => progress.value = p);
    nav.pop();
    s.syncStatus.value = '${fmtDateTime(DateTime.now().toUtc().millisecondsSinceEpoch)} — $r';
    if (context.mounted) toast(context, r.toString(), error: r.errors.isNotEmpty);
    return r;
  } catch (e) {
    nav.pop();
    if (context.mounted) toast(context, '${tr('Synchronisation interrompue', 'Sync interrupted')} : $e', error: true);
    return null;
  }
}

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  List<String> _addrs = [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    SyncHost.localAddresses().then((a) {
      if (mounted) setState(() => _addrs = a);
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && AppServices.of(context).host.pairing != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final db = s.repo.db;
    final isAdmin = s.security.can(Perm.admin);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Synchronisation', 'Sync'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        StreamBuilder<List<ConflictRow>>(
          stream: s.repo.watchConflicts(),
          builder: (c, snap) {
            final cs = snap.data ?? const <ConflictRow>[];
            if (cs.isEmpty) return const SizedBox.shrink();
            return SectionCard(
              title: '${cs.length} ${tr('conflit(s) à résoudre', 'conflict(s) to resolve')}',
              icon: Icons.call_split,
              child: Column(children: [
                Text(tr('Les deux versions sont conservées. Aucune modification n\'a été écrasée.', 'Both versions are kept. Nothing was overwritten.'), style: Theme.of(context).textTheme.bodySmall),
                for (final cf in cs)
                  ListTile(
                    leading: const Icon(Icons.call_split, color: kRed),
                    title: Text('${typeDef(cf.entityType).label} — ${(jsonDecode(cf.localSnapshot) as Map)['title'] ?? ''}'),
                    subtitle: Text('${tr('détecté le', 'detected')} ${fmtDateTime(cf.detectedAt)} · ${cf.peer}'),
                    onTap: () => push(context, ConflictScreen(conflict: cf)),
                  ),
              ]),
            );
          },
        ),
        const AccountCard(),
        if (!kIsWeb) SectionCard(
          title: tr('Se synchroniser avec un hôte', 'Sync with a host'),
          icon: Icons.sync,
          actions: [
            FilledButton.tonalIcon(onPressed: () => _pair(context), icon: const Icon(Icons.link), label: Text(tr('Appairer', 'Pair'))),
          ],
          child: StreamBuilder<List<SyncPeerRow>>(
            stream: db.select(db.syncPeers).watch(),
            builder: (c, snap) {
              final peers = snap.data ?? const <SyncPeerRow>[];
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ValueListenableBuilder<String>(valueListenable: s.syncStatus, builder: (c, v, _) => v.isEmpty ? const SizedBox.shrink() : Text(v, style: Theme.of(context).textTheme.bodySmall)),
                FutureBuilder<int>(future: s.repo.pendingCount(), builder: (c, n) => Text('${tr('Modifications locales en attente', 'Pending local changes')} : ${n.data ?? '…'}')),
                if (peers.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(tr('Aucun hôte. Sur le PC : Synchronisation › Démarrer l\'hôte › Appairer un appareil, puis scannez le QR code.', 'No host. On the PC: Sync › Start host › Pair a device, then scan the QR code.'))),
                for (final p in peers)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(p.kind == 'remote' ? Icons.cloud_outlined : Icons.lan_outlined),
                    title: Text(p.name),
                    subtitle: Text('${p.url}\n${p.lastSyncAt == 0 ? tr('Jamais synchronisé', 'Never synced') : '${fmtDateTime(p.lastSyncAt)} — ${p.lastResult}'}'),
                    isThreeLine: true,
                    trailing: Wrap(children: [
                      IconButton(tooltip: tr('Synchroniser maintenant', 'Sync now'), icon: const Icon(Icons.sync), onPressed: () => runSync(context, p)),
                      IconButton(
                        tooltip: tr('Oublier cet hôte', 'Forget this host'),
                        icon: const Icon(Icons.link_off),
                        onPressed: () async {
                          if (await confirm(context, tr('Oublier l\'hôte', 'Forget host'), p.name, danger: true)) {
                            await s.keys.delete('peer:${p.id}');
                            await (db.delete(db.syncPeers)..where((t) => t.id.equals(p.id))).go();
                          }
                        },
                      ),
                    ]),
                  ),
                if (isMobilePlatform)
                  OutlinedButton.icon(onPressed: () => push(context, const CompanionCameraScreen()), icon: const Icon(Icons.camera_alt_outlined), label: Text(tr('Mode appareil photo compagnon', 'Companion camera mode'))),
              ]);
            },
          ),
        ),
        if (!kIsWeb && (isAdmin || s.security.can(Perm.sync))) _hostCard(context),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            tr(
              'Les échanges sont chiffrés de bout en bout (X25519 + AES-256-GCM) avec la clé établie lors de l\'appairage. En mode réseau local, les adresses publiques sont refusées. Ne jamais exposer l\'hôte directement sur Internet : utilisez le serveur de synchronisation derrière un reverse-proxy HTTPS ou un VPN.',
              'Exchanges are end-to-end encrypted (X25519 + AES-256-GCM) with the key set up at pairing. In LAN mode public addresses are refused. Never expose the host directly to the Internet: use the sync server behind an HTTPS reverse proxy or a VPN.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }

  Widget _hostCard(BuildContext context) {
    final s = AppServices.of(context);
    final db = s.repo.db;
    final h = s.host;
    final w = h.pairing;
    return SectionCard(
      title: tr('Cet appareil comme hôte (PC du bureau d\'études)', 'This device as host (office PC)'),
      icon: Icons.dns_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: h.running,
          title: Text(h.running ? '${tr('Hôte actif', 'Host running')} — ${tr('port', 'port')} ${h.port}' : tr('Hôte arrêté', 'Host stopped')),
          subtitle: Text(_addrs.isEmpty ? tr('Aucune adresse de réseau local détectée.', 'No local network address found.') : _addrs.map((a) => '$a:${h.port ?? 47820}').join('  ·  ')),
          onChanged: (v) async {
            try {
              v ? await h.start() : await h.stop();
              await s.repo.setSetting('sync.hostAutoStart', '$v');
            } catch (e) {
              if (context.mounted) toast(context, '$e', error: true);
            }
            if (mounted) setState(() {});
          },
        ),
        if (h.running && w == null)
          Wrap(spacing: 8, children: [
            FilledButton.icon(onPressed: () => _open(context, 'full'), icon: const Icon(Icons.qr_code_2), label: Text(tr('Appairer un appareil (complet)', 'Pair a device (full)'))),
            OutlinedButton.icon(onPressed: () => _open(context, 'camera'), icon: const Icon(Icons.camera_alt_outlined), label: Text(tr('Appairer un iPhone appareil photo', 'Pair an iPhone camera'))),
            OutlinedButton.icon(onPressed: () => _open(context, 'read'), icon: const Icon(Icons.visibility_outlined), label: Text(tr('Lecture seule', 'Read only'))),
          ]),
        if (h.running && w != null && !w.expired && _addrs.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 24, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Container(color: Colors.white, padding: const EdgeInsets.all(8), child: QrImageView(data: w.qrPayload(_addrs.first, h.port!, h.hostId), size: 220)),
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('Code d\'appairage', 'Pairing code')),
                  SelectableText(w.code, style: Theme.of(context).textTheme.displaySmall?.copyWith(letterSpacing: 6, fontWeight: FontWeight.w700)),
                  Text('${tr('Rôle', 'Role')} : ${w.role} · ${tr('expire dans', 'expires in')} ${w.expires.difference(DateTime.now()).inSeconds} s'),
                  Text('${tr('Adresse', 'Address')} : http://${_addrs.first}:${h.port}'),
                  TextButton(onPressed: () => setState(h.closePairing), child: Text(tr('Fermer la fenêtre d\'appairage', 'Close pairing window'))),
                ]),
              ]),
            ),
          ),
        const Divider(),
        Text(tr('Appareils appairés', 'Paired devices'), style: const TextStyle(fontWeight: FontWeight.w600)),
        StreamBuilder<List<PairedDeviceRow>>(
          stream: db.select(db.pairedDevices).watch(),
          builder: (c, snap) => Column(children: [
            for (final d in snap.data ?? const <PairedDeviceRow>[])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(d.revoked ? Icons.block : Icons.devices_other, color: d.revoked ? kRed : null),
                title: Text(d.name),
                subtitle: Text('${d.role} · ${tr('appairé le', 'paired')} ${fmtDateTime(d.pairedAt)}${d.lastSeen > 0 ? ' · ${tr('vu le', 'seen')} ${fmtDateTime(d.lastSeen)}' : ''}${d.revoked ? ' · ${tr('RÉVOQUÉ', 'REVOKED')}' : ''}'),
                trailing: d.revoked
                    ? null
                    : TextButton(
                        onPressed: () async {
                          if (await confirm(context, tr('Révoquer', 'Revoke'), tr('${d.name} ne pourra plus se synchroniser.', '${d.name} will no longer be able to sync.'), danger: true)) await h.revoke(d.deviceId);
                        },
                        child: Text(tr('Révoquer', 'Revoke')),
                      ),
              ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _open(BuildContext context, String role) async {
    await AppServices.of(context).host.openPairing(role: role);
    setState(() {});
  }

  Future<void> _pair(BuildContext context) async {
    final s = AppServices.of(context);
    String? url, code, pub;
    var kind = 'lan';
    if (isMobilePlatform) {
      final raw = await scanCode(context, title: tr('Scanner le QR code d\'appairage', 'Scan the pairing QR code'));
      if (raw != null) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          if (m['dv'] != 1) throw const FormatException();
          url = m['u'] as String;
          code = m['c'] as String;
          pub = m['k'] as String;
        } catch (_) {
          if (context.mounted) toast(context, tr('QR code non reconnu.', 'Unrecognised QR code.'), error: true);
          return;
        }
      }
    }
    if (url == null) {
      if (!context.mounted) return;
      final u = TextEditingController(text: 'http://192.168.1.10:47820');
      final cd = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, setSt) => AlertDialog(
            title: Text(tr('Appairer avec un hôte', 'Pair with a host')),
            content: SizedBox(
              width: 440,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SegmentedButton<String>(
                  segments: [ButtonSegment(value: 'lan', label: Text(tr('Réseau local', 'Local network'))), ButtonSegment(value: 'remote', label: Text(tr('Serveur distant', 'Remote server')))],
                  selected: {kind},
                  onSelectionChanged: (v) => setSt(() => kind = v.first),
                ),
                TextField(controller: u, decoration: InputDecoration(labelText: tr('Adresse de l\'hôte', 'Host address'))),
                TextField(controller: cd, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Code à 6 chiffres', '6-digit code'))),
                if (kind == 'remote') Text(tr('Mode distant : HTTPS obligatoire et activation préalable par l\'administrateur (Paramètres › Synchronisation).', 'Remote mode: HTTPS required and must be enabled by the administrator (Settings › Sync).'), style: Theme.of(c).textTheme.bodySmall),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annuler', 'Cancel'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Appairer', 'Pair'))),
            ],
          ),
        ),
      );
      if (ok != true) return;
      url = u.text.trim().replaceAll(RegExp(r'/+$'), '');
      code = cd.text.trim();
    }
    if (!context.mounted) return;
    final peer = await runBusy(context, tr('Appairage…', 'Pairing…'), () => s.client.pair(url!, code!, kind: kind, expectedHostPubB64: pub));
    if (peer != null && context.mounted) {
      toast(context, '${tr('Appairé avec', 'Paired with')} ${peer.name}');
      await runSync(context, peer);
    }
  }
}

/// Résolution d'un conflit : version locale, distante, ou fusion champ par champ.
class ConflictScreen extends StatefulWidget {
  final ConflictRow conflict;
  const ConflictScreen({super.key, required this.conflict});
  @override
  State<ConflictScreen> createState() => _ConflictScreenState();
}

class _ConflictScreenState extends State<ConflictScreen> {
  late final Map<String, dynamic> _local = jsonDecode(widget.conflict.localSnapshot) as Map<String, dynamic>;
  late final Map<String, dynamic> _remote = jsonDecode(widget.conflict.remoteSnapshot) as Map<String, dynamic>;
  final _pick = <String, String>{}; // clé → 'local' | 'remote'

  Map<String, dynamic> get _ld => Map<String, dynamic>.from(jsonDecode(_local['data'] is String ? _local['data'] as String : jsonEncode(_local['data'] ?? {})) as Map);
  Map<String, dynamic> get _rd => Map<String, dynamic>.from(jsonDecode(_remote['data'] is String ? _remote['data'] as String : jsonEncode(_remote['data'] ?? {})) as Map);

  @override
  Widget build(BuildContext context) {
    final s = AppServices.of(context);
    final ld = _ld, rd = _rd;
    final keys = {...ld.keys, ...rd.keys}.where((k) => jsonEncode(ld[k]) != jsonEncode(rd[k])).toList()..sort();
    final def = typeDef(widget.conflict.entityType);
    Future<void> resolve(String how) async {
      Map<String, dynamic> merged;
      if (how == 'local') {
        merged = Map.of(_local);
      } else if (how == 'remote') {
        merged = Map.of(_remote);
      } else {
        final data = Map<String, dynamic>.from(ld);
        for (final k in keys) {
          if ((_pick[k] ?? 'local') == 'remote') {
            rd.containsKey(k) ? data[k] = rd[k] : data.remove(k);
          }
        }
        merged = Map.of(_local)..['data'] = _local['data'] is String ? jsonEncode(data) : data;
      }
      await s.repo.resolveConflict(widget.conflict, merged, how);
      if (context.mounted) Navigator.pop(context);
    }

    String show(Object? v) => v == null ? '—' : (v is String ? v : jsonEncode(v));
    return Scaffold(
      appBar: AppBar(title: Text('${tr('Conflit', 'Conflict')} — ${def.label}')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('${tr('Version locale', 'Local version')} v${_local['version']} (${_local['device_id']}) · ${tr('version distante', 'remote version')} v${_remote['version']} (${_remote['device_id']})'),
        if (_local['deleted'] != _remote['deleted']) Text(tr('Attention : l\'une des versions est une suppression.', 'Warning: one of the versions is a deletion.'), style: const TextStyle(color: kRed)),
        const SizedBox(height: 8),
        for (final k in keys)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(def.field(k)?.label ?? k, style: const TextStyle(fontWeight: FontWeight.w600)),
                RadioGroup<String>(
                  groupValue: _pick[k] ?? 'local',
                  onChanged: (v) => setState(() => _pick[k] = v!),
                  child: Column(children: [
                    RadioListTile<String>(value: 'local', dense: true, title: Text(show(ld[k])), subtitle: Text(tr('Cet appareil', 'This device'))),
                    RadioListTile<String>(value: 'remote', dense: true, title: Text(show(rd[k])), subtitle: Text(tr('Autre appareil', 'Other device'))),
                  ]),
                ),
              ]),
            ),
          ),
        if (keys.isEmpty) Text(tr('Les données métier sont identiques ; seuls les rattachements diffèrent.', 'Business data is identical; only links differ.')),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: () => resolve('merge'), child: Text(tr('Appliquer la fusion champ par champ', 'Apply field-by-field merge'))),
          OutlinedButton(onPressed: () => resolve('local'), child: Text(tr('Garder la version locale', 'Keep local version'))),
          OutlinedButton(onPressed: () => resolve('remote'), child: Text(tr('Garder la version distante', 'Keep remote version'))),
        ]),
      ]),
    );
  }
}

String entityTitle(Entity e) => e.title;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/db.dart';
import '../../data/entity.dart';
import '../widgets/photos.dart';
import 'sync_screen.dart';

/// Définit (depuis le PC ou l'iPad) la cible de prise de vue de l'iPhone compagnon.
Future<void> setCaptureTarget(AppServices s, Entity visit, {String? roomId, String? lotCode, String label = ''}) async {
  final id = 'ct-${s.repo.deviceId}';
  final data = {'title': label, 'visitId': visit.id, 'projectId': visit.projectId, 'roomId': roomId, 'lotCode': lotCode, 'setBy': s.deviceName};
  final cur = await s.repo.get(id);
  if (cur == null || cur.deleted) {
    await s.repo.create('capture_target', data, id: cur == null ? id : null, projectId: visit.projectId, visitId: visit.id, roomId: roomId, lotCode: lotCode);
  } else {
    await s.repo.update(id, set: data, roomId: roomId, lotCode: lotCode, visitId: visit.id);
  }
}

/// Mode iPhone « appareil photo compagnon » : prise de vue rapide rattachée
/// à la cible choisie sur le PC / l'iPad, puis envoi par synchronisation.
class CompanionCameraScreen extends StatefulWidget {
  const CompanionCameraScreen({super.key});
  @override
  State<CompanionCameraScreen> createState() => _CompanionCameraScreenState();
}

class _CompanionCameraScreenState extends State<CompanionCameraScreen> {
  Entity? _target;
  Entity? _visit;
  Entity? _room;
  SyncPeerRow? _peer;
  bool _autoSync = true;
  int _taken = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_peer == null) _refresh(sync: false);
  }

  Future<void> _refresh({bool sync = true}) async {
    final s = AppServices.of(context);
    final peers = await s.repo.db.select(s.repo.db.syncPeers).get();
    _peer = peers.isEmpty ? null : peers.first;
    if (sync && _peer != null && mounted) await runSync(context, _peer!);
    final targets = await s.repo.list(type: 'capture_target');
    targets.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _target = targets.isEmpty ? null : targets.first;
    if (_target != null) {
      _visit = await s.repo.get(_target!.s('visitId'));
      final rid = _target!.data['roomId'] as String?;
      _room = rid == null ? null : await s.repo.get(rid);
    }
    if (mounted) setState(() {});
  }

  Future<void> _chooseManually() async {
    final s = AppServices.of(context);
    final visits = (await s.repo.list(type: 'visit')).where((v) => v.status != 'terminee').toList();
    if (!mounted) return;
    final v = await showDialog<Entity>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(tr('Visite', 'Visit')), children: [for (final v in visits) SimpleDialogOption(onPressed: () => Navigator.pop(c, v), child: Text('${v.ref} — ${v.title}'))]),
    );
    if (v == null) return;
    final roomIds = Map<String, dynamic>.from(v.data['roomLots'] ?? {}).keys.toList();
    final rooms = [for (final id in roomIds) await s.repo.get(id)].whereType<Entity>().toList();
    if (!mounted) return;
    final r = await showDialog<Entity>(
      context: context,
      builder: (c) => SimpleDialog(title: Text(tr('Local', 'Room')), children: [for (final r in rooms) SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: Text(r.title))]),
    );
    setState(() {
      _visit = v;
      _room = r;
      _target = null;
    });
  }

  Future<void> _shoot() async {
    final s = AppServices.of(context);
    final v = _visit;
    if (v == null) return;
    final picker = ImagePicker();
    var n = 0;
    while (true) {
      final x = await picker.pickImage(source: ImageSource.camera, imageQuality: 92, requestFullMetadata: false);
      if (x == null) break;
      await savePhoto(
        s,
        await x.readAsBytes(),
        'iphone_${DateTime.now().millisecondsSinceEpoch}.jpg',
        PhotoTarget(parentId: _room?.id ?? v.id, visitId: v.id, projectId: v.projectId, roomId: _room?.id, lotCode: _target?.lotCode, defaultCaption: _target?.title ?? _room?.title ?? ''),
      );
      n++;
    }
    setState(() => _taken += n);
    if (n > 0 && _autoSync && _peer != null && mounted) await runSync(context, _peer!);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('Appareil photo compagnon', 'Companion camera')), actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.sync))]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.center_focus_strong),
              title: Text(_visit == null ? tr('Aucune cible', 'No target') : '${_visit!.ref} — ${_room?.title ?? tr('visite entière', 'whole visit')}'),
              subtitle: Text(_target == null ? tr('Choisissez une cible ou définissez-la depuis le PC / l\'iPad (local › menu › Cible iPhone).', 'Choose a target or set it from the PC / iPad (room › menu › iPhone target).') : '${tr('Définie par', 'Set by')} ${_target!.s('setBy')}${_target!.lotCode == null ? '' : ' · ${_target!.lotCode}'}'),
              trailing: TextButton(onPressed: _chooseManually, child: Text(tr('Choisir', 'Choose'))),
            ),
          ),
          SwitchListTile(value: _autoSync, onChanged: (v) => setState(() => _autoSync = v), title: Text(tr('Envoyer automatiquement après la prise de vue', 'Send automatically after shooting')), subtitle: Text(_peer == null ? tr('Aucun hôte appairé', 'No paired host') : _peer!.name)),
          const SizedBox(height: 24),
          Center(
            child: SizedBox(
              width: 160,
              height: 160,
              child: FilledButton(
                style: FilledButton.styleFrom(shape: const CircleBorder()),
                onPressed: _visit == null ? null : _shoot,
                child: const Icon(Icons.camera_alt, size: 64),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(tr('$_taken photo(s) prise(s) dans cette session', '$_taken photo(s) taken this session'))),
          if (_visit != null) ...[const SizedBox(height: 16), PhotoStrip(PhotoTarget(parentId: _room?.id ?? _visit!.id, visitId: _visit!.id, projectId: _visit!.projectId, roomId: _room?.id))],
          if (_peer != null) Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton.icon(onPressed: () => runSync(context, _peer!), icon: const Icon(Icons.upload), label: Text(tr('Envoyer maintenant', 'Send now')))),
          const SizedBox(height: 8),
          Text(tr('Astuce : appairez l\'iPhone avec le rôle « appareil photo » : il ne peut envoyer que des photos et des notes.', 'Tip: pair the iPhone with the "camera" role: it can only send photos and notes.'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
}


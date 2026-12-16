import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_services.dart';
import '../../core/i18n.dart';
import '../../data/entity.dart';
import '../../data/media_store.dart';
import '../screens/photo_viewer.dart';
import 'common.dart';

/// Rattachement d'une photographie : cible (parent) + contexte de visite.
class PhotoTarget {
  final String? parentId;
  final String? visitId;
  final String? projectId;
  final String? roomId;
  final String? lotCode;
  final Map<String, dynamic> links;
  final String defaultCaption;
  /// Appelé après l'enregistrement de chaque photographie (ex. : rattachement avant/après d'une réserve).
  final Future<void> Function(Entity photo)? onSaved;
  const PhotoTarget({this.parentId, this.visitId, this.projectId, this.roomId, this.lotCode, this.links = const {}, this.defaultCaption = '', this.onSaved});
}

Future<Map<String, dynamic>?> _gps(AppServices s) async {
  if (await s.repo.setting('photo.gps') != 'true') return null;
  try {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)));
    return {'lat': p.latitude, 'lon': p.longitude, 'acc': p.accuracy};
  } catch (_) {
    return null;
  }
}

Future<Entity> savePhoto(AppServices s, Uint8List bytes, String name, PhotoTarget t) async {
  final sha = await s.media.put(bytes, name);
  final number = t.visitId == null ? await s.repo.nextNumber('photo', 'P', projectId: t.projectId) : await s.visits.nextPhotoNumber(t.visitId!);
  final gps = await _gps(s);
  final photo = await s.repo.create('photo', {
    'sha': sha,
    'fileName': name,
    'number': number,
    'caption': t.defaultCaption,
    'includeInReport': true,
    'takenAt': DateTime.now().toIso8601String().substring(0, 19),
    'device': s.deviceName,
    if (gps != null) 'gps': gps,
    ...t.links,
  }, parentId: t.parentId, visitId: t.visitId, projectId: t.projectId, roomId: t.roomId, lotCode: t.lotCode);
  await t.onSaved?.call(photo);
  return photo;
}

/// Icône caméra : appareil photo, prises successives ou import.
Future<int> capturePhotos(BuildContext context, PhotoTarget t) async {
  final s = AppServices.of(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (isMobilePlatform || kIsWeb) ...[
          ListTile(leading: const Icon(Icons.photo_camera), title: Text(tr('Prendre une photographie', 'Take a photo')), onTap: () => Navigator.pop(c, 'one')),
          ListTile(leading: const Icon(Icons.burst_mode), title: Text(tr('Prises successives', 'Successive shots')), onTap: () => Navigator.pop(c, 'burst')),
        ],
        ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(tr('Importer des photographies', 'Import photos')), onTap: () => Navigator.pop(c, 'import')),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return 0;
  var n = 0;
  if (choice == 'import') {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['jpg', 'jpeg', 'png', 'heic']);
    for (final f in files) {
      await savePhoto(s, await f.readAsBytes(), f.name, t);
      n++;
    }
  } else {
    final picker = ImagePicker();
    do {
      final x = await picker.pickImage(source: ImageSource.camera, imageQuality: 92, requestFullMetadata: false);
      if (x == null) break;
      await savePhoto(s, await x.readAsBytes(), 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg', t);
      n++;
    } while (choice == 'burst');
  }
  if (n > 0 && context.mounted) toast(context, tr('$n photographie(s) enregistrée(s)', '$n photo(s) saved'));
  return n;
}

class CameraButton extends StatelessWidget {
  final PhotoTarget target;
  final bool compact;
  const CameraButton(this.target, {super.key, this.compact = true});
  @override
  Widget build(BuildContext context) => compact
      ? IconButton(tooltip: tr('Photographier', 'Take photo'), icon: const Icon(Icons.photo_camera_outlined), onPressed: () => capturePhotos(context, target))
      : FilledButton.tonalIcon(onPressed: () => capturePhotos(context, target), icon: const Icon(Icons.photo_camera_outlined), label: Text(tr('Photographier', 'Take photo')));
}

class PhotoThumb extends StatelessWidget {
  final String sha;
  final double size;
  const PhotoThumb(this.sha, {super.key, this.size = 84});
  @override
  Widget build(BuildContext context) {
    final media = AppServices.of(context).media;
    return SizedBox(
      width: size,
      height: size,
      child: FutureBuilder<Uint8List?>(
        future: media.thumbnail(sha),
        builder: (c, snap) => ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: snap.data == null
              ? Container(color: Theme.of(c).colorScheme.surfaceContainerHighest, child: const Icon(Icons.image_outlined))
              : Image.memory(snap.data!, fit: BoxFit.cover, cacheWidth: (size * 2).round(), gaplessPlayback: true),
        ),
      ),
    );
  }
}

/// Bandeau de photographies rattachées à une cible.
class PhotoStrip extends StatelessWidget {
  final PhotoTarget target;
  final double size;
  const PhotoStrip(this.target, {super.key, this.size = 84});
  @override
  Widget build(BuildContext context) {
    final repo = AppServices.of(context).repo;
    return StreamBuilder<List<Entity>>(
      stream: repo.watchList(type: 'photo', parentId: target.parentId),
      builder: (c, snap) {
        final photos = snap.data ?? const <Entity>[];
        return SizedBox(
          height: size + 22,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in photos)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => PhotoViewer(photoId: p.id))),
                  child: Column(children: [
                    Stack(children: [
                      PhotoThumb(p.s('annotatedSha').isNotEmpty ? p.s('annotatedSha') : p.s('sha'), size: size),
                      if (p.data['includeInReport'] == false) const Positioned(right: 2, top: 2, child: Icon(Icons.visibility_off, size: 16, color: Colors.white)),
                    ]),
                    Text(p.ref, style: const TextStyle(fontSize: 11)),
                  ]),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () => capturePhotos(c, target),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(c).colorScheme.outline)),
                  child: const Icon(Icons.add_a_photo_outlined),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

bool isImageName(String n) => MediaStore.isImage(n);

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../data/entity.dart';
import '../data/media_store.dart';
import '../data/repository.dart';
import '../services/visit_service.dart';

/// Données de démonstration — FICTIVES et identifiées comme telles.
/// Scénario du cahier des charges § 29 : « DC-2027-001 — Visite technique Data Center ».
class DemoSeeder {
  final EntityRepository repo;
  final MediaStore media;
  DemoSeeder(this.repo, this.media);

  static const demoRooms = ['Salle informatique', 'Local télécom', 'Local énergie', 'Local climatisation', 'Local gaz d\'extinction'];
  static const demoRoomTypes = ['Salle informatique Data Hall', 'Local télécom', 'Local énergie', 'Local climatisation', 'Local gaz d\'extinction'];

  /// Image de démonstration générée (aucune photo réelle).
  static Uint8List demoImage(String label, {int seed = 0}) {
    final im = img.Image(width: 1200, height: 900);
    for (var y = 0; y < im.height; y++) {
      for (var x = 0; x < im.width; x++) {
        im.setPixelRgb(x, y, (40 + (x * 60 ~/ im.width) + seed * 20) % 255, 60 + (y * 80 ~/ im.height), 110 + seed * 15 % 100);
      }
    }
    img.fillRect(im, x1: 0, y1: 380, x2: 1200, y2: 520, color: img.ColorRgb8(255, 255, 255));
    img.drawString(im, 'PHOTO FICTIVE - DEMO', font: img.arial48, x: 300, y: 400, color: img.ColorRgb8(200, 30, 30));
    img.drawString(im, label, font: img.arial24, x: 300, y: 470, color: img.ColorRgb8(20, 20, 20));
    return Uint8List.fromList(img.encodeJpg(im, quality: 80));
  }

  Future<Entity> seed() async {
    final vs = VisitService(repo);
    await vs.seedLibraries();
    final client = await repo.create('client', {
      'name': 'CLIENT FICTIF — Démonstration DiVisit',
      'address': '1 rue de l\'Exemple, 75000 Paris (adresse fictive)',
      'technicalManager': 'M. Responsable Technique (fictif)',
      'projectManager': 'Mme Responsable Projet (fictive)',
      'contacts': [
        {'name': 'Contact Fictif', 'company': 'Client fictif', 'role': 'Exploitant', 'email': 'contact@exemple.invalid', 'phone': '00 00 00 00 00'}
      ],
      'demo': true,
    });
    final project = await repo.create('project', {
      'reference': 'DC-2027-001',
      'title': 'Visite technique Data Center',
      'siteAddress': 'Zone d\'activité fictive, 00000 Démoville',
      'projectLead': 'Chef de projet WHITE-TEK',
      'engineer': 'Ingénieur WHITE-TEK',
      'missionType': 'audit',
      'phase': 'faisabilite',
      'startDate': '2027-01-11',
      'description': 'Projet de démonstration — données fictives. Data center de démonstration comprenant une salle informatique et ses locaux techniques associés.',
      'demo': true,
    }, parentId: client.id);
    await repo.update(project.id, projectId: project.id);
    final level = await vs.ensureDefaultLevel((await repo.get(project.id))!);
    final rooms = <Entity>[];
    for (var i = 0; i < demoRooms.length; i++) {
      rooms.add(await repo.create('room', {
        'name': demoRooms[i],
        'reference': 'R${(i + 1).toString().padLeft(2, '0')}',
        'roomType': demoRoomTypes[i],
        'condition': 'bon',
        'length': 8.0 + i,
        'width': 6.0,
        'height': 3.2,
        'area': (8.0 + i) * 6.0,
      }, parentId: level.id, projectId: project.id, sortOrder: i));
    }
    final visit = await vs.createVisit((await repo.get(project.id))!, {
      'subject': 'Visite technique Data Center — état des lieux des infrastructures (DÉMO)',
      'visitType': 'technique',
      'status': 'en_cours',
      'date': '2027-01-12',
      'startTime': '09:00',
      'endTime': '12:30',
      'address': 'Zone d\'activité fictive, 00000 Démoville',
      'participants': [
        {'name': 'Ingénieur WHITE-TEK', 'company': 'WHITE-TEK Engineering & Consulting', 'role': 'Ingénieur responsable', 'present': true},
        {'name': 'Exploitant fictif', 'company': 'Client fictif', 'role': 'Responsable de site', 'present': true},
      ],
      'companies': ['WHITE-TEK Engineering & Consulting', 'Client fictif'],
      'objectives': 'Établir un état des lieux technique des locaux de la salle informatique et des locaux techniques associés.',
      'scope': 'Locaux listés au § Description des locaux. Pas d\'essais fonctionnels ni de manœuvres sur les installations.',
      'safety': 'Port des EPI ; accompagnement permanent par l\'exploitant.',
    });
    for (var i = 0; i < rooms.length; i++) {
      final lots = await vs.defaultLotsForRoom(rooms[i]);
      await vs.addRoomToVisit((await repo.get(visit.id))!, rooms[i], lots);
    }
    return (await repo.get(visit.id))!;
  }

  /// Étapes 7 à 13 du scénario : local télécom, lot éclairage, photo, mesure,
  /// observation, anomalie, recommandation.
  Future<void> fieldWork(Entity visit, {String deviceLabel = 'iPad'}) async {
    final vs = VisitService(repo);
    final rooms = await repo.list(type: 'room', projectId: visit.projectId);
    final telecom = rooms.firstWhere((r) => r.title == 'Local télécom');
    final cps = await repo.list(type: 'checkpoint', visitId: visit.id, roomId: telecom.id, lotCode: 'L09');
    final lux = cps.firstWhere((c) => c.s('description').startsWith('Niveau d\'éclairement'));
    final sha = await media.put(demoImage('Local telecom - eclairage ($deviceLabel)'), 'photo_demo.jpg');
    final photo = await repo.create('photo', {
      'sha': sha,
      'fileName': 'photo_demo.jpg',
      'number': await vs.nextPhotoNumber(visit.id),
      'caption': 'Éclairage du local télécom (photo fictive)',
      'includeInReport': true,
      'takenAt': DateTime.now().toIso8601String(),
      'checkpointId': lux.id,
      'device': deviceLabel,
    }, parentId: lux.id, visitId: visit.id, projectId: visit.projectId, roomId: telecom.id, lotCode: 'L09');
    await vs.createMeasurement(visit, {
      'label': 'Éclairement moyen au sol, allée centrale',
      'kind': 'eclairement',
      'value': 320.0,
      'unit': 'lux',
      'expected': '≥ 500 (exigence client fictive)',
      'instrument': 'Luxmètre (fictif)',
      'instrumentRef': 'LX-0001',
      'conditions': 'Éclairage normal allumé, volets fermés',
      'checkpointId': lux.id,
    }, roomId: telecom.id, lotCode: 'L09');
    await repo.update(lux.id, set: {
      'result': 'non_conforme',
      'measuredValue': 320.0,
      'expected': '≥ 500',
      'nature': 'mesure',
      'observation': 'Niveau d\'éclairement mesuré inférieur à la valeur attendue (exigence client fictive).',
      'recommendation': 'Compléter l\'éclairage par des luminaires LED supplémentaires après étude d\'éclairement.',
      'criticality': 'moderee',
      'photoIds': [photo.id],
    });
    await repo.create('observation', {'nature': 'visuel', 'text': 'Deux luminaires hors service constatés au-dessus de la rangée B (constat fictif).'},
        parentId: visit.id, visitId: visit.id, projectId: visit.projectId, roomId: telecom.id, lotCode: 'L09');
    final an = await vs.anomalyFromCheckpoint(visit, (await repo.get(lux.id))!);
    await repo.update(an.id, set: {
      'risk': 'Conditions d\'intervention dégradées pour l\'exploitation.',
      'correctiveAction': 'Remplacer les luminaires défectueux et compléter l\'éclairage.',
      'responsible': 'Exploitant',
      'dueDate': '2027-03-31',
      'beforePhotos': [photo.id],
    });
    await repo.update(photo.id, set: {'anomalyId': an.id});
  }
}

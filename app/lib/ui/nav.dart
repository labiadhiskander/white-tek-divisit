import 'package:flutter/material.dart';

import '../app_services.dart';
import '../data/entity.dart';
import 'screens/document_screen.dart';
import 'screens/entity_detail_screen.dart';
import 'screens/photo_viewer.dart';
import 'screens/project_screen.dart';
import 'screens/report_screen.dart';
import 'screens/room_screen.dart';
import 'screens/visit_screen.dart';

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Ouvre l'écran adapté au type d'enregistrement.
Future<void> openEntity(BuildContext context, Entity e) async {
  switch (e.type) {
    case 'project':
      await push(context, ProjectScreen(projectId: e.id));
    case 'visit':
      await push(context, VisitScreen(visitId: e.id));
    case 'room':
      await push(context, RoomScreen(roomId: e.id));
    case 'photo':
      await push(context, PhotoViewer(photoId: e.id));
    case 'document':
      await push(context, DocumentScreen(documentId: e.id));
    case 'report':
      await push(context, ReportScreen(reportId: e.id));
    case 'checkpoint' || 'observation' || 'measurement':
      if (e.visitId != null) {
        await push(context, VisitScreen(visitId: e.visitId!, initialRoomId: e.roomId));
      }
    default:
      await push(context, EntityDetailScreen(entityId: e.id));
  }
}

/// Ouvre un enregistrement à partir de son identifiant.
Future<void> openEntityById(BuildContext context, String id) async {
  final e = await AppServices.of(context).repo.get(id);
  if (e != null && context.mounted) await openEntity(context, e);
}

import 'dart:convert';

import 'db.dart';

/// Vue applicative d'un enregistrement de la table `entities`.
class Entity {
  final String id;
  final String type;
  final String? parentId;
  final String? projectId;
  final String? visitId;
  final String? roomId;
  final String? lotCode;
  final String ref;
  final String title;
  final String status;
  final String criticality;
  final int sortOrder;
  final Map<String, dynamic> data;
  final int createdAt;
  final int updatedAt;
  final String createdBy;
  final String deviceId;
  final int version;
  final int syncedVersion;
  final String syncState;
  final int seq;
  final bool deleted;

  Entity({
    required this.id,
    required this.type,
    this.parentId,
    this.projectId,
    this.visitId,
    this.roomId,
    this.lotCode,
    this.ref = '',
    this.title = '',
    this.status = '',
    this.criticality = '',
    this.sortOrder = 0,
    Map<String, dynamic>? data,
    required this.createdAt,
    required this.updatedAt,
    this.createdBy = '',
    required this.deviceId,
    this.version = 1,
    this.syncedVersion = 0,
    this.syncState = 'pending',
    this.seq = 0,
    this.deleted = false,
  }) : data = data ?? <String, dynamic>{};

  factory Entity.fromRow(EntityRow r) => Entity(
        id: r.id,
        type: r.type,
        parentId: r.parentId,
        projectId: r.projectId,
        visitId: r.visitId,
        roomId: r.roomId,
        lotCode: r.lotCode,
        ref: r.ref,
        title: r.title,
        status: r.status,
        criticality: r.criticality,
        sortOrder: r.sortOrder,
        data: _decode(r.data),
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        createdBy: r.createdBy,
        deviceId: r.deviceId,
        version: r.version,
        syncedVersion: r.syncedVersion,
        syncState: r.syncState,
        seq: r.seq,
        deleted: r.deleted,
      );

  static Map<String, dynamic> _decode(String s) {
    try {
      final v = jsonDecode(s);
      if (v is Map<String, dynamic>) return v;
    } catch (_) {}
    return <String, dynamic>{};
  }

  String s(String key) {
    final v = data[key];
    if (v == null) return '';
    return v.toString();
  }

  double? d(String key) {
    final v = data[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.replaceAll(',', '.'));
    return null;
  }

  bool b(String key) => data[key] == true;

  List<String> strings(String key) {
    final v = data[key];
    if (v is List) return v.map((e) => e.toString()).toList();
    return const [];
  }

  List<Map<String, dynamic>> maps(String key) {
    final v = data[key];
    if (v is List) {
      return v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    }
    return const [];
  }

  /// Représentation transportée par la synchronisation.
  Map<String, dynamic> toSync() => {
        'id': id,
        'type': type,
        'parent_id': parentId,
        'project_id': projectId,
        'visit_id': visitId,
        'room_id': roomId,
        'lot_code': lotCode,
        'ref': ref,
        'title': title,
        'status': status,
        'criticality': criticality,
        'sort_order': sortOrder,
        'data': data,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'created_by': createdBy,
        'device_id': deviceId,
        'version': version,
        'deleted': deleted,
      };

  /// Contenu métier comparé pour détecter un vrai conflit (hors métadonnées).
  String contentFingerprint() => jsonEncode({
        'parent_id': parentId,
        'project_id': projectId,
        'visit_id': visitId,
        'room_id': roomId,
        'lot_code': lotCode,
        'sort_order': sortOrder,
        'data': data,
        'deleted': deleted,
      });

  static Entity fromSync(Map<String, dynamic> m,
          {int syncedVersion = 0, String syncState = 'synced', int seq = 0}) =>
      Entity(
        id: m['id'] as String,
        type: m['type'] as String,
        parentId: m['parent_id'] as String?,
        projectId: m['project_id'] as String?,
        visitId: m['visit_id'] as String?,
        roomId: m['room_id'] as String?,
        lotCode: m['lot_code'] as String?,
        ref: (m['ref'] ?? '') as String,
        title: (m['title'] ?? '') as String,
        status: (m['status'] ?? '') as String,
        criticality: (m['criticality'] ?? '') as String,
        sortOrder: (m['sort_order'] ?? 0) as int,
        data: Map<String, dynamic>.from((m['data'] ?? {}) as Map),
        createdAt: m['created_at'] as int,
        updatedAt: m['updated_at'] as int,
        createdBy: (m['created_by'] ?? '') as String,
        deviceId: (m['device_id'] ?? '') as String,
        version: m['version'] as int,
        syncedVersion: syncedVersion,
        syncState: syncState,
        seq: seq,
        deleted: m['deleted'] == true || m['deleted'] == 1,
      );
}

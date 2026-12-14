import 'package:drift/drift.dart';

part 'db.g.dart';

/// Table générique de tous les objets métier (client, projet, site, local,
/// visite, point de contrôle, photo, anomalie, mesure, rapport, bibliothèques…).
/// Les champs métier sont dans [data] (JSON) ; les colonnes indexées servent aux
/// filtres fréquents et à la synchronisation.
@DataClassName('EntityRow')
class Entities extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  TextColumn get parentId => text().nullable()();
  TextColumn get projectId => text().nullable()();
  TextColumn get visitId => text().nullable()();
  TextColumn get roomId => text().nullable()();
  TextColumn get lotCode => text().nullable()();
  TextColumn get ref => text().withDefault(const Constant(''))();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant(''))();
  TextColumn get criticality => text().withDefault(const Constant(''))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get data => text().withDefault(const Constant('{}'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  TextColumn get createdBy => text().withDefault(const Constant(''))();
  TextColumn get deviceId => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get syncedVersion => integer().withDefault(const Constant(0))();
  TextColumn get syncState => text().withDefault(const Constant('pending'))();
  IntColumn get seq => integer().withDefault(const Constant(0))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Historique : instantané de chaque version d'un enregistrement.
@DataClassName('EntityVersionRow')
class EntityVersions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityId => text()();
  IntColumn get version => integer()();
  TextColumn get snapshot => text()();
  IntColumn get savedAt => integer()();
  TextColumn get deviceId => text()();
  TextColumn get origin => text().withDefault(const Constant('local'))();
}

/// Conflits de synchronisation en attente de résolution.
@DataClassName('ConflictRow')
class Conflicts extends Table {
  TextColumn get id => text()();
  TextColumn get entityId => text()();
  TextColumn get entityType => text()();
  TextColumn get localSnapshot => text()();
  TextColumn get remoteSnapshot => text()();
  TextColumn get peer => text().withDefault(const Constant(''))();
  IntColumn get detectedAt => integer()();
  BoolColumn get resolved => boolean().withDefault(const Constant(false))();
  TextColumn get resolution => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Journal des opérations.
@DataClassName('AuditRow')
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ts => integer()();
  TextColumn get userName => text().withDefault(const Constant(''))();
  TextColumn get action => text()();
  TextColumn get entityType => text().withDefault(const Constant(''))();
  TextColumn get entityId => text().withDefault(const Constant(''))();
  TextColumn get details => text().withDefault(const Constant(''))();
}

/// Utilisateurs locaux (jamais synchronisés : les empreintes de PIN restent sur l'appareil).
@DataClassName('UserRow')
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get initials => text().withDefault(const Constant(''))();
  TextColumn get role => text()();
  TextColumn get pinHash => text()();
  TextColumn get pinSalt => text()();
  BoolColumn get biometric => boolean().withDefault(const Constant(false))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
  IntColumn get failedAttempts => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Fichiers du magasin adressé par contenu.
@DataClassName('BlobRow')
class Blobs extends Table {
  TextColumn get sha256 => text()();
  TextColumn get fileName => text()();
  TextColumn get mime => text()();
  IntColumn get size => integer()();
  IntColumn get createdAt => integer()();
  BoolColumn get present => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {sha256};
}

/// Appareils appairés (côté hôte) — la clé de session est dans le coffre sécurisé.
@DataClassName('PairedDeviceRow')
class PairedDevices extends Table {
  TextColumn get deviceId => text()();
  TextColumn get name => text()();
  TextColumn get role => text().withDefault(const Constant('full'))();
  IntColumn get pairedAt => integer()();
  IntColumn get lastSeen => integer().withDefault(const Constant(0))();
  BoolColumn get revoked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {deviceId};
}

/// Hubs auxquels cet appareil se synchronise (côté client).
@DataClassName('SyncPeerRow')
class SyncPeers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get url => text()();
  TextColumn get kind => text().withDefault(const Constant('lan'))();
  IntColumn get lastSeq => integer().withDefault(const Constant(0))();
  IntColumn get lastSyncAt => integer().withDefault(const Constant(0))();
  TextColumn get lastResult => text().withDefault(const Constant(''))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Paramètres clé/valeur.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [
  Entities,
  EntityVersions,
  Conflicts,
  AuditLog,
  Users,
  Blobs,
  PairedDevices,
  SyncPeers,
  Settings,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          for (final s in const [
            'CREATE INDEX IF NOT EXISTS ix_ent_type ON entities(type, deleted)',
            'CREATE INDEX IF NOT EXISTS ix_ent_parent ON entities(parent_id)',
            'CREATE INDEX IF NOT EXISTS ix_ent_project ON entities(project_id)',
            'CREATE INDEX IF NOT EXISTS ix_ent_visit ON entities(visit_id)',
            'CREATE INDEX IF NOT EXISTS ix_ent_room ON entities(room_id)',
            'CREATE INDEX IF NOT EXISTS ix_ent_seq ON entities(seq)',
            'CREATE INDEX IF NOT EXISTS ix_ent_sync ON entities(sync_state)',
            'CREATE INDEX IF NOT EXISTS ix_ver_entity ON entity_versions(entity_id)',
            'CREATE INDEX IF NOT EXISTS ix_audit_ts ON audit_log(ts)',
          ]) {
            await customStatement(s);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

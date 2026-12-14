import 'package:divisit/data/db.dart';
import 'package:divisit/data/repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

EntityRepository memoryRepo(String device) => EntityRepository(memoryDb(), deviceId: device, currentUser: () => 'Test');

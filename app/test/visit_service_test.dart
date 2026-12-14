import 'package:divisit/services/calculators.dart';
import 'package:divisit/services/visit_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('seed libraries and create visit from template', () async {
    final repo = memoryRepo('pc');
    final vs = VisitService(repo);
    await vs.seedLibraries();
    await vs.seedLibraries(); // idempotent
    expect(await repo.count('lot_def'), 11);
    expect(await repo.count('room_type'), 31);
    expect(await repo.count('visit_template'), 17);
    final client = await repo.create('client', {'name': 'Client'});
    final project = await repo.create('project', {'reference': 'DC-2027-001', 'title': 'Test'}, parentId: client.id, projectId: null);
    final tpl = (await repo.list(type: 'visit_template')).firstWhere((t) => t.s('name') == 'Visite local télécom');
    final visit = await vs.createVisit(project, {'subject': 'Visite'}, template: tpl);
    expect(visit.s('number'), 'DC-2027-001-V01');
    final rooms = await repo.list(type: 'room', projectId: project.id);
    expect(rooms.single.s('name'), 'Local télécom');
    final cps = await repo.list(type: 'checkpoint', visitId: visit.id);
    expect(cps.length, greaterThan(50));
    expect(cps.where((c) => c.lotCode == 'L09').length, 10);
    final p = await vs.progress(visit.id);
    expect(p.done, 0);
    await repo.update(cps.first.id, set: {'result': 'non_conforme'});
    expect((await vs.progress(visit.id)).nonCompliant, 1);
    final a = await vs.anomalyFromCheckpoint(visit, (await repo.get(cps.first.id))!);
    expect(a.ref, 'A-001');
    // follow-up visit from previous
    final v2 = await vs.createVisit(project, {'subject': 'Suivi'}, fromVisit: visit);
    expect(v2.s('number'), 'DC-2027-001-V02');
    expect((await repo.list(type: 'checkpoint', visitId: v2.id)).length, cps.length);
  });

  test('threshold evaluation never auto-validates but proposes', () {
    expect(ThresholdEval.evaluate(520, '≥ 500'), ThresholdSuggestion.within);
    expect(ThresholdEval.evaluate(320, '>=500'), ThresholdSuggestion.outside);
    expect(ThresholdEval.evaluate(24, '18-27'), ThresholdSuggestion.within);
    expect(ThresholdEval.evaluate(30, '18..27'), ThresholdSuggestion.outside);
    expect(ThresholdEval.evaluate(30, ''), ThresholdSuggestion.none);
  });

  test('calculators', () {
    final tri = calculators.firstWhere((c) => c.id == 'p_tri');
    expect(tri.compute({'u': 400, 'i': 100, 'cos': 1}).value, closeTo(69.28, 0.01));
    final froid = calculators.firstWhere((c) => c.id == 'froid');
    expect(froid.compute({'q': 3600, 'dt': 10}).value, closeTo(12.06, 0.01));
  });
}

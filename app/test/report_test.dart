import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/report/export_service.dart';
import 'package:divisit/services/report/pdf_renderer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'helpers.dart';

ReportFonts testFonts() => ReportFonts(
      File('assets/fonts/NotoSans-Regular.ttf').readAsBytesSync(),
      File('assets/fonts/NotoSans-Bold.ttf').readAsBytesSync(),
      File('assets/fonts/NotoSans-Italic.ttf').readAsBytesSync(),
      File('assets/fonts/NotoSansMath-Regular.ttf').readAsBytesSync(),
    );

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('divisit_report'));
  tearDown(() {
    // DIVISIT_SAMPLES_DIR=<dossier> : conserve les rapports d'exemple générés.
    final keep = Platform.environment['DIVISIT_SAMPLES_DIR'];
    final out = Directory('${tmp.path}/out');
    if (keep != null && out.existsSync()) {
      Directory(keep).createSync(recursive: true);
      for (final f in out.listSync().whereType<File>()) {
        f.copySync('$keep/${f.uri.pathSegments.last}');
      }
    }
    tmp.deleteSync(recursive: true);
  });

  test('demo scenario generates PDF, DOCX, XLSX, ZIP for every layout', () async {
    final repo = memoryRepo('pc');
    final media = MediaStore(repo.db, tmp);
    await media.init();
    final demo = DemoSeeder(repo, media);
    final visit = await demo.seed();
    await demo.fieldWork(visit);
    final report = await repo.create('report', {
      'title': 'Rapport de visite technique',
      'docRef': 'WT-DC-2027-001-RVT',
      'kind': 'rapport_technique',
      'level': 'detaille',
      'status': 'redaction',
      'revision': 'V0.1',
      'photoLayout': 'left',
    }, parentId: visit.id, visitId: visit.id, projectId: visit.projectId);
    final ex = ExportService(repo, media, testFonts());
    final out = Directory('${tmp.path}/out')..createSync();

    for (final layout in ['left', 'row', 'two', 'full', 'beforeafter']) {
      for (final landscape in [false, true]) {
        await repo.update(report.id, set: {'photoLayout': layout, 'orientation': landscape ? 'landscape' : 'portrait'});
        final r = (await repo.get(report.id))!;
        final pdf = await ex.pdf(visit, r);
        expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
        File('${out.path}/rapport_${layout}_${landscape ? 'L' : 'P'}.pdf').writeAsBytesSync(pdf);
        final docx = await ex.docx(visit, r);
        final arch = ZipDecoder().decodeBytes(docx);
        for (final f in arch.files.where((f) => f.name.endsWith('.xml') || f.name.endsWith('.rels'))) {
          XmlDocument.parse(utf8.decode(f.content as List<int>)); // bien formé
        }
        final docXml = utf8.decode(arch.findFile('word/document.xml')!.content as List<int>);
        expect(docXml, contains('<w:tblHeader/>'));
        expect(docXml, contains('TOC \\o'));
        expect(arch.files.any((f) => f.name.startsWith('word/media/')), isTrue);
        File('${out.path}/rapport_${layout}_${landscape ? 'L' : 'P'}.docx').writeAsBytesSync(docx);
      }
    }
    for (final level in ['synthetique', 'standard', 'photo']) {
      await repo.update(report.id, set: {'level': level, 'photoLayout': 'left', 'orientation': 'portrait'});
      final pdf = await ex.pdf(visit, (await repo.get(report.id))!);
      File('${out.path}/rapport_niveau_$level.pdf').writeAsBytesSync(pdf);
    }
    final xlsx = await ex.xlsx(visit);
    final xa = ZipDecoder().decodeBytes(xlsx);
    for (final f in xa.files.where((f) => f.name.endsWith('.xml'))) {
      XmlDocument.parse(utf8.decode(f.content as List<int>));
    }
    File('${out.path}/tableaux.xlsx').writeAsBytesSync(xlsx);
    final zip = await ex.visitZip(visit, (await repo.get(report.id))!);
    final za = ZipDecoder().decodeBytes(zip);
    expect(za.files.any((f) => f.name.contains('/photos/originales/')), isTrue);
    expect(za.files.any((f) => f.name.endsWith('.pdf')), isTrue);
    final csv = await ex.csv(visit, 'Anomalies et réserves');
    expect(utf8.decode(csv), contains('A-001'));

    // paquet projet : export puis import dans une autre base
    final pkg = await ex.exportProject(visit.projectId!);
    final repo2 = memoryRepo('pc2');
    final tmp2 = Directory('${tmp.path}/m2')..createSync();
    final media2 = MediaStore(repo2.db, tmp2);
    await media2.init();
    final rep = await ExportService(repo2, media2, testFonts()).importProject(Uint8List.fromList(pkg));
    expect(rep.conflicts, 0);
    expect(rep.applied, greaterThan(100));
    expect(rep.files, greaterThanOrEqualTo(1));
    expect(await repo2.count('anomaly'), 1);

    final keep = Platform.environment['DIVISIT_KEEP_REPORTS'];
    if (keep != null) {
      for (final f in out.listSync().whereType<File>()) {
        f.copySync('$keep/${f.uri.pathSegments.last}');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

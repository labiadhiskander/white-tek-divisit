// Test d'interface de bout en bout (sans plugins natifs) : premier démarrage,
// création de l'administrateur, tableau de bord, chargement du scénario de
// démonstration, ouverture de la visite et de ses onglets, rapport.
import 'dart:io';

import 'package:divisit/app_services.dart';
import 'package:divisit/data/media_store.dart';
import 'package:divisit/seed/demo.dart';
import 'package:divisit/services/sync/sync_crypto.dart';
import 'package:divisit/ui/app.dart';
import 'package:divisit/ui/screens/report_screen.dart';
import 'package:divisit/ui/screens/visit_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Laisse s'exécuter les requêtes SQLite (vraie asynchronie) puis dessine quelques images.
/// (pumpAndSettle ne convient pas : les indicateurs de chargement animés ne s'arrêtent
/// qu'après la fin des requêtes, qui s'exécutent hors de l'horloge simulée.)
Future<void> settle(WidgetTester tester, [int ms = 400]) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms ~/ 6 + 1)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final (label, size) in const [('PC / iPad paysage', Size(1600, 1000)), ('iPhone portrait', Size(390, 844)), ('iPad portrait', Size(820, 1180))]) {
    testWidgets('parcours principal — $label', (tester) async {
      tester.view.physicalSize = size;
    HomeShell.selected.value = 0;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = memoryRepo('dev-ui');
      final tmp = Directory.systemTemp.createTempSync('dv_ui');
      late AppServices s;
      await tester.runAsync(() async {
        final media = MediaStore(repo.db, Directory('${tmp.path}/media'));
        await media.init();
        s = AppServices(repo: repo, media: media, dataDir: tmp, keys: MemoryKeyStore(), deviceName: 'Poste de test');
        await s.visits.seedLibraries();
        await s.loadPrefs();
      });
      late String visitId, reportId;
      // Scénario de démonstration (données fictives).
      await tester.runAsync(() async {
        final seeder = DemoSeeder(repo, s.media);
        final v = await seeder.seed();
        await seeder.fieldWork(v);
        visitId = v.id;
        final r = await repo.create(
          'report',
          {'title': 'Rapport', 'docRef': 'DC-2027-001-V01-R01', 'kind': 'rapport_technique', 'level': 'standard', 'status': 'brouillon', 'revision': 'V0.1'},
          parentId: v.id,
          visitId: v.id,
          projectId: v.projectId,
        );
        reportId = r.id;
      });

      await tester.pumpWidget(ServicesScope(services: s, child: const DiVisitApp()));
      await settle(tester);
      expect(find.text('Créer le compte'), findsOneWidget);

      // Premier démarrage : création de l'administrateur.
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Ingénieur Test');
      await tester.enterText(fields.at(1), '482915');
      await tester.enterText(fields.at(2), '482915');
      await tester.tap(find.text('Créer le compte'));
      await settle(tester, 4000);
      expect(s.security.current.value?.role, 'admin');
      expect(find.text('Tableau de bord'), findsWidgets);

      // Toutes les rubriques principales s'affichent sans erreur de mise en page.
      for (var i = 6; i >= 0; i--) {
        HomeShell.selected.value = i;
        await settle(tester);
      }
      expect(find.text('Tableau de bord'), findsWidgets);

      // Onglet Visites puis ouverture de la visite.
      await tester.tap(find.text('Visites').first);
      await settle(tester);
      expect(find.textContaining('DC-2027-001-V01'), findsWidgets);

      final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
      nav.push(MaterialPageRoute(builder: (_) => VisitScreen(visitId: visitId)));
      await settle(tester);
      expect(find.text('Locaux & contrôles'), findsOneWidget);

      for (final tab in ['Locaux & contrôles', 'Observations', 'Relevés', 'Photos', 'Réserves', 'Documents', 'Rapports']) {
        await tester.ensureVisible(find.widgetWithText(Tab, tab));
        await tester.pump();
        await tester.tap(find.widgetWithText(Tab, tab));
        await settle(tester);
        if (tab == 'Réserves') expect(find.textContaining('A-001'), findsWidgets);
        if (tab == 'Relevés') expect(find.textContaining('M-001'), findsWidgets);
        if (tab == 'Rapports') expect(find.textContaining('DC-2027-001-V01-R01'), findsWidgets);
      }

      // Locaux : la liste et le panneau de contrôles s'affichent (mise en page PC).
      await tester.ensureVisible(find.widgetWithText(Tab, 'Locaux & contrôles'));
      await tester.pump();
      await tester.tap(find.widgetWithText(Tab, 'Locaux & contrôles'));
      await settle(tester, 800);
      expect(find.text('Local télécom'), findsWidgets);

      // Rapport : écran de circuit de validation.
      nav.push(MaterialPageRoute(builder: (_) => ReportScreen(reportId: reportId)));
      await settle(tester);
      expect(find.text('Circuit de validation'), findsOneWidget);
      expect(find.text('Commencer la rédaction'), findsOneWidget);

      // Verrouillage.
      s.security.lock();
      await settle(tester);
      expect(find.text('Déverrouiller'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => repo.db.close());
    });
  }
}

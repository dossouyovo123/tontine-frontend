import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/EncaissementPage.dart';

void main() {
  late int sem;
  final appels = <int>[];

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appels.clear();
    final store = TontineStore()..reset();
    sem = store.semaineCourante;
    store.membres = [
      Membre(id: 7, numRegistre: 1, nom: 'ABALLO Gilbert', telephone: '97', profession: 'X',
          dateInscription: '07/03/2026', montantCotisation: 5000),
    ];
    store.appliquerSemaine(sem, [
      {'membre_id': 7, 'statut': 'impaye', 'retards': [18, 23]},
    ]);
  });

  Future<void> monter(WidgetTester tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: EncaissementPage(
        encaisserApi: (membreId, semaine, montant) async {
          appels.add(semaine);
          return {
            'id': 1, 'num_semaine': 18, 'statut': 'paye', 'montant': 5000, 'verse': 5000,
            'repartition': [{'id': 1, 'num_semaine': 18, 'statut': 'paye', 'montant': 5000}],
          };
        },
      ),
    ));
    await tester.pump();
  }

  testWidgets('avec des retards, on prévient avant d\'encaisser et rien ne part si on annule', (tester) async {
    await monter(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('2 semaines en retard'), findsOneWidget);
    expect(find.textContaining('paiera d\'abord la semaine 18'), findsOneWidget);
    expect(find.textContaining('La semaine $sem restera à payer'), findsOneWidget);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(appels, isEmpty);
  });

  testWidgets('après confirmation, une fenêtre dit sur quelle semaine l\'argent est parti', (tester) async {
    await monter(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Encaisser quand même'));
    await tester.pumpAndSettle();

    expect(appels, [sem]);
    expect(find.text('Paiement enregistré'), findsOneWidget);
    expect(find.textContaining('semaine 18 payée'), findsOneWidget);
    expect(find.textContaining('La semaine $sem reste à payer'), findsOneWidget);
  });
}

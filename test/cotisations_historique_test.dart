import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/CotisationsPage.dart';

void main() {
  final store = TontineStore();
  final appels = <(int, int)>[];

  Future<void> ouvrir(WidgetTester tester, List<Map<String, dynamic>> semaines) async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('fr_FR', null);
    appels.clear();
    store.reset();
    store.membres = [
      Membre(id: 7, numRegistre: 1, nom: 'AFI Salarie', telephone: '', profession: 'X',
          dateInscription: '01/01/2026', montantCotisation: 10000, frequence: 'mensuel'),
    ];
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: CotisationsPage(
        historiqueApi: (_) async => {'cotisations': semaines},
        encaisserApi: (id, semaine, montant) async {
          appels.add((semaine, montant));
          final p = {'id': semaine, 'num_semaine': semaine, 'statut': 'paye', 'montant': 10000, 'reste': 0};
          return {...p, 'verse': montant, 'repartition': [p]};
        },
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AFI Salarie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Voir l'historique complet"));
    await tester.pumpAndSettle();
  }

  testWidgets('depuis l\'historique, un salarié ne paie que la semaine choisie, pas tout son mois', (tester) async {
    await ouvrir(tester, [
      {'id': 1, 'num_semaine': 1, 'statut': 'impaye', 'paye': false, 'montant': 0, 'date_samedi': '02/01/2027'},
    ]);

    await tester.tap(find.text('Encaisser'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();

    expect(appels, [(1, 10000)]);
    expect(store.aPayeSemaine(7, 1), isTrue);
    expect(find.text('Encaisser'), findsNothing);
  });

  testWidgets('une semaine partielle ne demande que son reste', (tester) async {
    await ouvrir(tester, [
      {'id': 1, 'num_semaine': 1, 'statut': 'partiel', 'paye': false, 'montant': 4000, 'date_samedi': '02/01/2027'},
    ]);

    await tester.tap(find.text('Encaisser'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();

    expect(appels, [(1, 6000)]);
  });
}

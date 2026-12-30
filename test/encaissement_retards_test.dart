import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/EncaissementPage.dart';

void main() {
  late int sem;
  late List<int> dus;
  final appels = <(int, int?)>[];
  final store = TontineStore();

  // Semaines relatives à la semaine en cours : le test ne dépend pas de la date du jour.
  void preparer({String frequence = 'hebdo', int? resteDuMois}) {
    store.reset();
    sem = store.semaineCourante;
    dus = [sem - 12, sem - 11, sem - 10];
    store.membres = [
      Membre(id: 7, numRegistre: 1, nom: 'ABALLO Gilbert', telephone: '97', profession: 'X',
          dateInscription: '07/03/2026', montantCotisation: 5000, frequence: frequence),
    ];
    store.appliquerSemaine(sem, [
      {
        'membre_id': 7, 'statut': 'impaye', 'retards': dus, 'retards_restes': [5000, 5000, 2000],
        'reste_du_mois': resteDuMois,
      },
    ]);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appels.clear();
    preparer();
  });

  String jour(int s) => DateFormat('d MMMM', 'fr_FR').format(store.dateDuSamedi(s));

  Future<void> monter(WidgetTester tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: EncaissementPage(
        encaisserApi: (membreId, semaine, montant) async {
          appels.add((semaine, montant));
          return {
            'id': 1, 'num_semaine': semaine, 'statut': 'paye', 'montant': 5000, 'reste': 0, 'verse': 5000,
            'repartition': [{'id': 1, 'num_semaine': semaine, 'statut': 'paye', 'montant': 5000, 'reste': 0}],
          };
        },
      ),
    ));
    await tester.pump();
  }

  Future<void> verser(WidgetTester tester, String montant) async {
    await tester.longPress(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, montant);
    await tester.pumpAndSettle();
  }

  testWidgets('la mise paie le samedi en cours et les retards restent dus', (tester) async {
    await monter(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('paie le samedi ${jour(sem)}.'), findsOneWidget);
    expect(find.textContaining('Restera dû : ${dus.reversed.map(jour).join(', ')}.'), findsOneWidget);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(appels, isEmpty);
  });

  testWidgets('après confirmation, le samedi en cours est payé sans autre fenêtre', (tester) async {
    await monter(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').last);
    await tester.pumpAndSettle();

    expect(appels, [(sem, null)]);
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.aPayeSemaine(7, sem), isTrue);
  });

  testWidgets('le surplus remonte du retard le plus récent au plus ancien', (tester) async {
    await monter(tester);
    await verser(tester, '8000');
    expect(find.textContaining('3 000 F sur les retards'.replaceAll(' 000', '${NumberFormat('#,###', 'fr_FR').symbols.GROUP_SEP}000')), findsOneWidget);

    await tester.tap(find.text('Encaisser ce montant'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Il paie aussi en retard : ${jour(dus[2])}.'), findsOneWidget);
    expect(find.textContaining('Et une partie du ${jour(dus[1])}.'), findsOneWidget);
    expect(find.textContaining('Restera dû : ${jour(dus[1])}, ${jour(dus[0])}.'), findsOneWidget);
  });

  testWidgets('un salarié paie son mois en cours, les anciens mois restent dus', (tester) async {
    preparer(frequence: 'mensuel', resteDuMois: 20000);
    await monter(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Encaisser').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('paie le mois de '), findsOneWidget);
    expect(find.textContaining('Restera dû : ${dus.reversed.map(jour).join(', ')}.'), findsOneWidget);
  });
}

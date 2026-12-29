import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/MembresPage.dart';

Membre _m(int id, int num, String nom, int annee, {bool reinscrire = false}) => Membre(
    id: id, numRegistre: num, nom: nom, telephone: '97', profession: 'X', dateInscription: '07/03/2026',
    anneeRegistre: annee, peutReinscrire: reinscrire);

void main() {
  tearDown(() => TontineStore().membres = []);

  testWidgets('la page montre le registre de l\'année, et les anciens se réinscrivent depuis le précédent', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final annee = anneeRegistre(DateTime.now());
    TontineStore().membres = [_m(1, 1, 'Nouveau Venu', annee), _m(2, 2, 'Ancien Resté', annee - 1, reinscrire: true)];
    final demandees = <int>[];

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: MembresPage(chargerRegistre: (a) async {
        demandees.add(a);
        return [_m(2, 2, 'Ancien Resté', a, reinscrire: true), _m(3, 1, 'Ancien Parti', a, reinscrire: true)];
      }),
    ));
    await tester.pump();

    expect(find.text('Registre $annee'), findsOneWidget);
    expect(find.text('Nouveau Venu'), findsOneWidget);
    expect(find.text('Ancien Resté'), findsNothing, reason: 'pas encore réinscrit');

    await tester.tap(find.byTooltip('Registre précédent'));
    await tester.pump();
    await tester.pump();

    expect(demandees, [annee - 1]);
    expect(find.text('Registre ${annee - 1}'), findsOneWidget);
    expect(find.text('Ancien Parti'), findsOneWidget);
    expect(find.text('Nouveau Venu'), findsNothing);
    expect(find.text('Réinscrire'), findsNothing, reason: 'la réinscription passe par « Nouveau membre »');
  });
}

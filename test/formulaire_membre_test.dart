import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/FormulaireMembrePage.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TontineStore()
      ..reset()
      ..tontines = [
        const TontineModel(id: 1, nom: 'Tontine 1 700 F', categorie: 'petits', montant: 1700, isActive: true),
        const TontineModel(id: 2, nom: 'Tontine 10 000 F', categorie: 'grands', montant: 10000, isActive: true),
      ];
  });

  Future<void> monter(WidgetTester tester, {Widget page = const FormulaireMembrePage()}) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page));
    await tester.pump();
  }

  testWidgets('les erreurs s\'affichent sous les champs, sans quitter la page', (tester) async {
    await monter(tester);

    await tester.tap(find.text('Inscrire le membre'));
    await tester.pump();

    expect(find.text('Le nom est obligatoire.'), findsOneWidget);
    expect(find.text('La profession est obligatoire.'), findsOneWidget);
    expect(find.text('Choisissez la tontine du membre.'), findsOneWidget);
    expect(find.byType(FormulaireMembrePage), findsOneWidget);
  });

  testWidgets('la tontine se choisit sur la même page', (tester) async {
    await monter(tester);
    final routesAvant = find.byType(ModalBottomSheetRoute).evaluate().length;

    await tester.tap(find.text('Grands'));
    await tester.pump();
    await tester.tap(find.text('${NumberFormat('#,###', 'fr_FR').format(10000)} F'));
    await tester.pump();

    expect(find.byType(BottomSheet), findsNothing);
    expect(routesAvant, 0);
    expect(find.textContaining('Tontine 10 000 F'), findsOneWidget);
  });

  testWidgets('le bouton reste visible quand le clavier est ouvert', (tester) async {
    await monter(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    await tester.showKeyboard(find.byType(TextField).first);
    await tester.pump();

    expect(find.text('Inscrire le membre').hitTestable(), findsOneWidget);
  });

  testWidgets('on choisit le paiement par semaine ou par mois', (tester) async {
    await monter(tester);

    expect(find.text('Par semaine'), findsOneWidget);
    await tester.ensureVisible(find.text('Par mois'));
    await tester.tap(find.text('Par mois'));
    await tester.pump();

    expect(find.text('Paie chaque mois la mise × le nombre de samedis du mois (4 ou 5), au plus tard le dernier samedi.'),
        findsOneWidget);
  });

  testWidgets('en plus de la liste, on peut saisir le montant à la main', (tester) async {
    await monter(tester);

    await tester.ensureVisible(find.text('Autre montant'));
    await tester.tap(find.text('Autre montant'));
    await tester.pump();
    await tester.ensureVisible(find.text('Inscrire le membre'));
    await tester.tap(find.text('Inscrire le membre'));
    await tester.pump();
    expect(find.text('Saisissez le montant par semaine (100 F au moins).'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Montant par semaine (F)'), '2750');
    await tester.pump();
    expect(find.textContaining('${NumberFormat('#,###', 'fr_FR').format(2750)} F par semaine'), findsOneWidget);
  });

  testWidgets('une inscription commencée est gardée en brouillon', (tester) async {
    await monter(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Nom complet *'), 'Afi Mensah');
    await tester.pump(const Duration(milliseconds: 600));

    await tester.pumpWidget(const SizedBox());
    await monter(tester);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Afi Mensah'), findsOneWidget);
  });

  testWidgets('la réinscription ne demande que la tontine et le paiement', (tester) async {
    final ancien = Membre(id: 7, numRegistre: 12, nom: 'Kodjo', telephone: '97', profession: 'X',
        dateInscription: '07/03/2026', anneeRegistre: 2026, peutReinscrire: true, tontine: TontineStore().tontines.first);
    await monter(tester, page: FormulaireMembrePage(membre: ancien, reinscription: true));

    expect(find.text('Nom complet *'), findsNothing);
    expect(find.textContaining('Réinscrire pour'), findsOneWidget);
    expect(find.text('Autre montant'), findsOneWidget);
  });

  testWidgets('un nom déjà connu propose de réinscrire ce membre', (tester) async {
    final annee = anneeRegistre(DateTime.now());
    final ancien = {
      'id': 9, 'num_registre': 4, 'nom': 'Afi', 'telephone': '97', 'profession': 'X',
      'date_inscription': '07/03/2026', 'annee_registre': annee - 1, 'peut_reinscrire': true,
    };
    await monter(tester,
        page: FormulaireMembrePage(
          creer: (_) async => throw ApiException(422, 'Ce membre existe déjà : réinscrivez-le depuis sa fiche.',
              {'nom': ['Ce membre existe déjà : réinscrivez-le depuis sa fiche.']}, {'membre_existant': ancien}),
        ));

    await tester.enterText(find.widgetWithText(TextField, 'Nom complet *'), 'afi');
    await tester.enterText(find.widgetWithText(TextField, 'Profession *'), 'X');
    await tester.tap(find.text('Petits'));
    await tester.pump();
    await tester.tap(find.text('${NumberFormat('#,###', 'fr_FR').format(1700)} F'));
    await tester.pump();
    await tester.tap(find.text('Inscrire le membre'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Afi est déjà membre'), findsOneWidget);
    await tester.tap(find.text('Réinscrire pour $annee'));
    await tester.pumpAndSettle();

    expect(find.text('Réinscrire Afi'), findsOneWidget);
  });
}

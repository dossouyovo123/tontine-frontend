import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/FormulaireMembrePage.dart';

void main() {
  setUp(() {
    TontineStore()
      ..reset()
      ..tontines = [
        const TontineModel(id: 1, nom: 'Tontine 1 700 F', categorie: 'petits', montant: 1700, isActive: true),
        const TontineModel(id: 2, nom: 'Tontine 10 000 F', categorie: 'grands', montant: 10000, isActive: true),
      ];
  });

  Future<void> monter(WidgetTester tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const FormulaireMembrePage()));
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
}

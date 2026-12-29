import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/DistributionsPage.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ApiService().role = 'secondaire';
    TontineStore().membres = [];
  });

  testWidgets('on peut abandonner une distribution commencée', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ApiService().role = 'principal';
    TontineStore().membres = [
      Membre(id: 1, numRegistre: 1, nom: 'Kossi Mensah', telephone: '97', profession: 'Commerçant', dateInscription: '2027-01-02'),
    ];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const DistributionsPage()));
    await tester.pump();

    expect(find.text('Annuler'), findsNothing, reason: 'rien à annuler tant que rien n\'est saisi');

    await tester.tap(find.text('Sélectionner un bénéficiaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kossi Mensah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Montant'), '50000');
    await tester.pump();

    await tester.tap(find.text('Annuler'));
    await tester.pump();

    expect(find.text('Sélectionner un bénéficiaire'), findsOneWidget);
    expect(find.text('50000'), findsNothing);
    expect(find.text('Annuler'), findsNothing);
  });

  testWidgets('une distribution commencée est retrouvée en revenant sur la page', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ApiService().role = 'principal';
    TontineStore().membres = [
      Membre(id: 1, numRegistre: 1, nom: 'Kossi Mensah', telephone: '97', profession: 'Commerçant', dateInscription: '2027-01-02'),
    ];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const DistributionsPage()));
    await tester.pump();
    await tester.tap(find.text('Sélectionner un bénéficiaire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kossi Mensah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Montant'), '50000');
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const DistributionsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('50000'), findsOneWidget);
    expect(find.text('Sélectionner un bénéficiaire'), findsNothing);

    await tester.tap(find.text('Annuler'));
    await tester.pump();
    expect(await SharedPreferences.getInstance().then((p) => p.getString('brouillon_distribution')), isNull);
  });
}

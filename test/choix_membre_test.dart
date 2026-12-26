import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/Sanctions.dart';
import 'package:tontine/admin/choix_membre.dart';

Membre _m(int n, String nom, {bool actif = true, bool abandon = false}) => Membre(
    id: n, numRegistre: n, nom: nom, telephone: '97', profession: 'Commerçant',
    isActive: actif, aAbandonne: abandon, dateInscription: '2027-01-02');

final _membres = [
  _m(12, 'Kossi Mensah'),
  _m(3, 'Blaïse Agossou'),
  _m(7, 'Afi Dossou', abandon: true),
  _m(9, 'Marie Sokégbé', actif: false),
  _m(1, 'Éric Zinsou'),
];

List<String> _noms(String requete) => [for (final m in rechercherMembresActifs(_membres, requete)) m.nom];

void main() {
  test('sans recherche : les membres actifs, par ordre alphabétique', () {
    expect(_noms(''), ['Blaïse Agossou', 'Éric Zinsou', 'Kossi Mensah']);
  });

  test('la recherche ignore les accents, la casse et l\'ordre des mots', () {
    expect(_noms('blaise'), ['Blaïse Agossou']);
    expect(_noms('eric'), ['Éric Zinsou']);
    expect(_noms('mensah kos'), ['Kossi Mensah']);
  });

  test('un numéro de registre exact passe en premier', () {
    expect(_noms('1').first, 'Éric Zinsou');
    expect(_noms('12'), ['Kossi Mensah']);
  });

  test('les membres inactifs ou abandonnés ne sont jamais proposés', () {
    expect(_noms('dossou'), isEmpty);
    expect(_noms('sokegbe'), isEmpty);
  });

  testWidgets('écran plein, clavier fermé à l\'ouverture, un toucher choisit le membre', (tester) async {
    Membre? choisi;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => choisi = await choisirMembre(context, titre: 'Choisir le bénéficiaire', membres: () => _membres),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();

    expect(find.text('Choisir le bénéficiaire'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isFalse);
    expect(find.text('3 membres actifs'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'kossi');
    await tester.pump();
    expect(find.text('Blaïse Agossou'), findsNothing);
    await tester.tap(find.text('Kossi Mensah'));
    await tester.pumpAndSettle();

    expect(choisi?.id, 12);
  });

  testWidgets('la page Sanctions ouvre le même écran de choix', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    ApiService().role = 'principal';
    TontineStore().membres = _membres;
    addTearDown(() {
      ApiService().role = 'secondaire';
      TontineStore().membres = [];
    });
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const SanctionsPage()));
    await tester.pump();

    await tester.tap(find.text('Choisir le membre'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Membre à sanctionner'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'blaise');
    await tester.pump();
    await tester.tap(find.text('Blaïse Agossou'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Blaïse Agossou'), findsOneWidget, reason: 'le membre choisi s\'affiche dans le formulaire');
  });
}

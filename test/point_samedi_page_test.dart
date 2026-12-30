import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/PointSamediPage.dart';

String _f(int n) => NumberFormat('#,###', 'fr_FR').format(n);

Map<String, dynamic> _point(int annee, int semaine) => {
      'semaine': semaine, 'annee': annee, 'date_samedi': '06/02/2027',
      'cotisants': [
        {'membre_id': 1, 'nom': 'Afi', 'num_registre': 1, 'montant': 10000, 'statut': 'paye', 'paye_le': null,
          'semaines': [{'num_semaine': semaine, 'montant': 10000}]},
        {'membre_id': 2, 'nom': 'Gilbert', 'num_registre': 2, 'montant': 5000, 'statut': 'impaye', 'paye_le': null,
          'semaines': [{'num_semaine': 1, 'montant': 5000}]},
        {'membre_id': 3, 'nom': 'Koffi', 'num_registre': 3, 'montant': 0, 'statut': 'paye', 'paye_le': '30/01/2027',
          'semaines': []},
      ],
      'total_cotise': 15000,
      'sanctionnes': [
        {'membre_id': 2, 'nom': 'Gilbert', 'num_registre': 2, 'motif': 'retard_cotisation', 'montant': 300,
          'statut': 'en_attente', 'etat': null},
      ],
      'total_sanctions': 300,
      'sanctions_calculees': true,
      'non_cotisants': [
        {'membre_id': 4, 'nom': 'Dossa', 'num_registre': 4, 'reste': 10000, 'frequence': 'hebdo'},
      ],
    };

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR', null));

  Future<List<(int, int)>> monter(WidgetTester tester, DateTime aujourdhui, {Map<String, dynamic> plus = const {}}) async {
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final demandes = <(int, int)>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: PointSamediPage(
        aujourdhui: aujourdhui,
        charger: (annee, semaine) async {
          demandes.add((annee, semaine));
          return {..._point(annee, semaine), ...plus};
        },
      ),
    ));
    await tester.pumpAndSettle();
    return demandes;
  }

  testWidgets('le point montre cotisants, sanctionnés et non cotisants', (tester) async {
    final demandes = await monter(tester, DateTime(2027, 2, 9));

    expect(demandes, [(2027, 6)]);
    expect(find.text('Samedi 6 février 2027'), findsOneWidget);
    expect(find.text('${_f(15000)} F'), findsOneWidget);
    expect(find.text('A payé la semaine 6'), findsOneWidget);
    expect(find.text('A payé la semaine 1 (retard)'), findsOneWidget);
    expect(find.text('Payé d\'avance le 30/01/2027'), findsOneWidget);
    expect(find.text('Dossa'), findsNothing);

    await tester.tap(find.text('Sanctionnés  1'));
    await tester.pumpAndSettle();
    expect(find.text('Gilbert'), findsOneWidget);
    expect(find.text('Retard cotisation'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);

    await tester.tap(find.text('Pas cotisé  1'));
    await tester.pumpAndSettle();
    expect(find.text('Dossa'), findsOneWidget);
  });

  testWidgets('on remonte les samedis, même d\'une année à l\'autre, sans dépasser le samedi en cours', (tester) async {
    final demandes = await monter(tester, DateTime(2027, 1, 3));
    await tester.tap(find.byTooltip('Samedi suivant'));
    await tester.pumpAndSettle();
    expect(demandes, [(2027, 1)], reason: 'pas de samedi futur');

    await tester.tap(find.byTooltip('Samedi précédent'));
    await tester.pumpAndSettle();
    expect(demandes.last, (2026, 52));
    expect(find.text('Samedi 26 décembre 2026'), findsOneWidget);

    await tester.tap(find.byTooltip('Samedi suivant'));
    await tester.pumpAndSettle();
    expect(demandes.last, (2027, 1));
  });

  testWidgets('avant le dimanche 8 h, la page dit que les sanctions ne sont pas encore calculées', (tester) async {
    await monter(tester, DateTime(2027, 2, 6), plus: {'sanctionnes': [], 'total_sanctions': 0, 'sanctions_calculees': false});
    await tester.tap(find.text('Sanctionnés  0'));
    await tester.pumpAndSettle();
    expect(find.text('Sanctions pas encore calculées'), findsOneWidget);
  });

  test('un paiement en avance et un partiel sont décrits', () {
    expect(detailCotisant({'statut': 'paye', 'montant': 15000, 'semaines': [
      {'num_semaine': 6, 'montant': 10000}, {'num_semaine': 7, 'montant': 5000}]}, 2027, 6),
        'A payé la semaine 6 · la semaine 7 (avance)');
    expect(detailCotisant({'statut': 'partiel', 'montant': 4000, 'semaines': [{'num_semaine': 6, 'montant': 4000}]}, 2027, 6),
        'A payé une partie de la semaine 6');
    expect(detailCotisant({'statut': 'paye', 'montant': 0, 'paye_le': '20/02/2027', 'semaines': []}, 2027, 6),
        'Payé plus tard, le 20/02/2027');
    expect(detailCotisant({'statut': 'paye', 'montant': 0, 'paye_le': '05/01/2027', 'semaines': []}, 2026, 52),
        'Payé plus tard, le 05/01/2027');
  });

  test('le PDF se génère, même avec beaucoup de membres', () async {
    final p = _point(2027, 6);
    p['cotisants'] = [for (var i = 0; i < 200; i++) ...p['cotisants'] as List];
    final octets = await pdfPointSamedi(p);
    expect(latin1.decode(octets.sublist(0, 4)), '%PDF');
  });

  test('le total des sanctions dit la part déjà payée, sans les annulées', () {
    Map<String, dynamic> sanction(String statut, [String? etat]) => {'montant': 300, 'statut': statut, 'etat': etat};

    expect(totalSanctions({'total_sanctions': 900,
      'sanctionnes': [sanction('paye'), sanction('paye'), sanction('en_attente'), sanction('en_attente', 'annulee')]}, 'F'),
        '900 F, dont 600 F payés');
    expect(totalSanctions({'total_sanctions': 300, 'sanctionnes': [sanction('en_attente')]}, 'F'), '300 F');
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/MembresPage.dart';

void main() {
  testWidgets('la fiche sépare les distributions par année avec un total chacune', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final membre = Membre(
        id: 7, numRegistre: 3, nom: 'Ancien Réinscrit', telephone: '97', profession: 'X',
        dateInscription: '04/01/2027', anneeRegistre: 2027);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: MembreProfilPage(
        membre: membre,
        chargerFiche: (_) async => {
          'membre': {
            'cotisations': [],
            'sanctions': [],
            'distributions': [
              {'id': 1, 'date_distribution': '16/01/2027', 'montant': 20000, 'signee': true},
              {'id': 2, 'date_distribution': '19/12/2026', 'montant': 150000, 'signee': true},
            ],
          },
        },
      ),
    ));
    await tester.pump();
    await tester.tap(find.textContaining('Distributions'));
    await tester.pumpAndSettle();

    expect(find.text('Année 2027'), findsOneWidget);
    expect(find.text('Année 2026'), findsOneWidget);
    expect(find.text('TOTAL REÇU 2027'), findsOneWidget);
    expect(find.text('TOTAL REÇU 2026'), findsOneWidget);
    expect(find.textContaining('170'), findsNothing, reason: 'pas de total mélangeant les années');
  });
}

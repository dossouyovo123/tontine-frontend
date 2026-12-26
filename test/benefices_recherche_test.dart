import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/BeneficePage.dart';
import 'package:tontine/admin/choix_membre.dart';

Map<String, dynamic> _b(int n, String nom) => {
      'membre': {'nom': nom, 'num_registre': n},
      'total_cotise': 520000, 'montant_benefice': 10000, 'benefice_net': 510000,
      'date_prelevement': '26/12/2026', 'notes': 'Prelevement fin de cycle 2026',
    };

void main() {
  test('la recherche ignore accents, casse et ordre des mots, ou prend le registre', () {
    expect(correspondRecherche('Blaïse Agossou', 3, 'agossou blaise'), isTrue);
    expect(correspondRecherche('Blaïse Agossou', 3, '3'), isTrue);
    expect(correspondRecherche('Blaïse Agossou', 3, 'kossi'), isFalse);
    expect(correspondRecherche('Blaïse Agossou', 3, ''), isTrue);
  });

  testWidgets('on cherche un membre parmi les prélèvements', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600); // police de test large : chaque lettre est un carré
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: BeneficePage(
        charger: (annee) async => {
          'benefices': [_b(87, 'YEDOMON Romaric'), _b(12, 'Kossi Mensah'), _b(3, 'Blaïse Agossou')],
          'total_benefices': 30000,
          'nb_membres': 3,
        },
      ),
    ));
    await tester.pump();
    await tester.pump();

    expect(tester.getTopLeft(find.text('TOTAL PRÉLEVÉ · ${DateTime.now().year}')).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
        reason: 'le bandeau est au-dessus de la recherche');

    await tester.enterText(find.byType(TextField), 'yedomon');
    await tester.pump();

    expect(find.text('YEDOMON Romaric'), findsOneWidget);
    expect(find.text('Kossi Mensah'), findsNothing);
    expect(find.text('1 sur 3'), findsOneWidget);
    expect(find.text('TOTAL PRÉLEVÉ · ${DateTime.now().year}'), findsNothing,
        reason: 'pendant la recherche, la place va aux résultats');

    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pump();
    expect(find.text('Kossi Mensah'), findsOneWidget);
    expect(find.text('TOTAL PRÉLEVÉ · ${DateTime.now().year}'), findsOneWidget);
  });
}

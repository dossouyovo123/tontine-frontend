import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/Soldes.dart';

String _f(int n) => NumberFormat('#,###', 'fr_FR').format(n);

void main() {
  testWidgets('la page des soldes montre les totaux et filtre les débiteurs', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: SoldesPage(
        charger: () async => {
          'membres': [
            {'id': 1, 'nom': 'Kossi', 'total_cotise_cfa': 20000, 'total_distributions_recues': 50000},
            {'id': 2, 'nom': 'Afi', 'total_cotise_cfa': 60000, 'total_distributions_recues': 10000},
          ],
          'total_du_vers_tontine': 30000,
          'total_credit_vers_mbr': 50000,
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('${_f(30000)} F'), findsOneWidget);
    expect(find.text('${_f(50000)} F'), findsOneWidget);
    expect(find.text('Kossi'), findsOneWidget);
    expect(find.text('Afi'), findsOneWidget);

    await tester.tap(find.text('Doivent à la tontine'));
    await tester.pumpAndSettle();

    expect(find.text('Kossi'), findsOneWidget);
    expect(find.text('Afi'), findsNothing);
  });

  test('le PDF des soldes se génère', () async {
    final octets = await pdfSoldes([
      {'num_registre': 1, 'nom': 'Kossi', 'total_cotise_cfa': 20000, 'total_distributions_recues': 50000},
    ]);
    expect(octets.length, greaterThan(1000));
  });
}

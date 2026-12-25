import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/signature_pad.dart';
import 'package:tontine/admin/RecuDistribution.dart';

void main() {
  testWidgets('le reçu exige la signature puis la renvoie', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    String? resultat;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                resultat = await signerRecu(context, nom: 'Kossi Mensah', montant: 50000, date: '06/03/2027'),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Je soussigné Kossi Mensah'), findsOneWidget);

    await tester.tap(find.text('Valider la remise'));
    await tester.pump();
    expect(find.text('Le membre doit signer avant de recevoir l\'argent.'), findsOneWidget);

    await tester.drag(find.byType(SignaturePad), const Offset(150, 40));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Valider la remise'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(resultat, startsWith('data:image/png;base64,'));
  });
}

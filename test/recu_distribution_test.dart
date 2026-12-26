import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/signature_pad.dart';
import 'package:tontine/admin/RecuDistribution.dart';

void main() {
  testWidgets('le reçu exige le NPI, les deux témoins et les trois signatures', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 5400); // toute la page visible
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    RecuSigne? resultat;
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
    expect(find.text('Le NPI compte 10 chiffres.'), findsNWidgets(3));
    expect(find.text('Le nom du témoin est obligatoire.'), findsNWidgets(2));
    expect(find.text('Le membre doit signer.'), findsOneWidget);
    expect(find.text('Le témoin doit signer.'), findsNWidgets(2));
    expect(find.textContaining('même nom de famille'), findsOneWidget, reason: 'rappel de l\'article 9');

    await tester.enterText(find.widgetWithText(TextField, 'NPI du membre'), '1234567890');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du premier témoin'), 'Afi Dossou');
    await tester.enterText(find.widgetWithText(TextField, 'NPI du premier témoin'), '1234567890');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du second témoin'), 'Koffi Dossou');
    await tester.enterText(find.widgetWithText(TextField, 'NPI du second témoin'), '0987654321');
    for (final pad in find.byType(SignaturePad).evaluate().toList()) {
      final finder = find.byWidget(pad.widget);
      await tester.ensureVisible(finder);
      await tester.drag(finder, const Offset(120, 30));
    }
    await tester.tap(find.text('Valider la remise'));
    await tester.pump();
    expect(find.text('Le témoin doit être une autre personne que le membre.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'NPI du premier témoin'), '0987654321');
    await tester.tap(find.text('Valider la remise'));
    await tester.pump();
    expect(find.text('Les deux témoins doivent être des personnes différentes.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'NPI du second témoin'), '1122334455');
    await tester.runAsync(() async {
      await tester.tap(find.text('Valider la remise'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    expect(resultat?.membreNpi, '1234567890');
    expect(resultat?.temoinNom, 'Afi Dossou');
    expect(resultat?.temoinNpi, '0987654321');
    expect(resultat?.signature, startsWith('data:image/png;base64,'));
    expect(resultat?.temoinSignature, startsWith('data:image/png;base64,'));
    expect(resultat?.temoin2Nom, 'Koffi Dossou');
    expect(resultat?.temoin2Npi, '1122334455');
    expect(resultat?.temoin2Signature, startsWith('data:image/png;base64,'));
  });
}

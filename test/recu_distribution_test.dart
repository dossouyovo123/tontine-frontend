import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/signature_pad.dart';
import 'package:tontine/admin/RecuDistribution.dart';

String _carte(String npi, String expiration) => 'NPI $npi\nDate d\'expiration $expiration';

void main() {
  testWidgets('le reçu exige le NPI, les deux témoins, les trois signatures et des cartes CIP conformes', (tester) async {
    final dossier = Directory.systemTemp.createTempSync('cip');
    addTearDown(() => dossier.deleteSync(recursive: true));
    // Chaque photo « prise » renvoie la carte suivante de la file.
    final cartes = [
      _carte('1234567890', '15/08/2030'),
      _carte('0987654321', '15/08/2030'),
      _carte('1122334455', '01/01/2020'), // second témoin : carte expirée
      _carte('1122334455', '15/08/2030'), // reprise de la photo
    ];
    final textes = <String, String>{};
    var n = 0;
    Future<String?> prendrePhoto() async {
      final f = File('${dossier.path}/photo${n++}.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);
      textes[f.path] = cartes.removeAt(0);
      return f.path;
    }

    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 9000); // toute la page visible
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    RecuSigne? resultat;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                resultat = await signerRecu(context,
                    nom: 'Kossi Mensah',
                    montant: 50000,
                    date: '06/03/2027',
                    prendrePhoto: prendrePhoto,
                    lireTexte: (chemin) async => textes[chemin]!),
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
    // Le second témoin est facultatif : vide, il ne bloque rien.
    expect(find.text('Le NPI compte 10 chiffres.'), findsNWidgets(2));
    expect(find.text('Le nom du témoin est obligatoire.'), findsOneWidget);
    expect(find.text('Le membre doit signer.'), findsOneWidget);
    expect(find.text('Le témoin doit signer.'), findsOneWidget);
    expect(find.textContaining('même nom de famille'), findsOneWidget, reason: 'rappel de l\'article 9');
    expect(find.text('Photographiez la carte CIP.'), findsNWidgets(2));
    expect(find.text('Deuxième témoin (facultatif)'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'NPI du membre'), '1234567890');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du premier témoin'), 'Afi Dossou');
    await tester.enterText(find.widgetWithText(TextField, 'NPI du premier témoin'), '1234567890');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du deuxième témoin'), 'Koffi Dossou');
    await tester.enterText(find.widgetWithText(TextField, 'NPI du deuxième témoin'), '0987654321');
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

    await tester.enterText(find.widgetWithText(TextField, 'NPI du deuxième témoin'), '1122334455');
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => tester.tap(find.text('Photographier sa carte CIP').first));
      await tester.pumpAndSettle();
    }
    expect(find.text('Carte vérifiée · valable jusqu\'au 15/08/2030'), findsNWidgets(2));
    expect(find.text('Carte expirée depuis le 01/01/2020.'), findsOneWidget);

    await tester.tap(find.text('Valider la remise'));
    await tester.pump();
    expect(resultat, isNull, reason: 'une carte expirée bloque la remise');

    await tester.runAsync(() => tester.tap(find.text('Reprendre la photo').last));
    await tester.pumpAndSettle();
    expect(find.text('Carte vérifiée · valable jusqu\'au 15/08/2030'), findsNWidgets(3));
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
    for (final cip in [resultat?.cipMembre, resultat?.cipTemoin, resultat?.cipTemoin2]) {
      expect(cip, startsWith('data:image/jpeg;base64,'));
    }
  });

  testWidgets('un seul témoin suffit ; un deuxième témoin commencé doit être complet', (tester) async {
    final dossier = Directory.systemTemp.createTempSync('cip');
    addTearDown(() => dossier.deleteSync(recursive: true));
    final cartes = [_carte('1234567890', '15/08/2030'), _carte('0987654321', '15/08/2030')];
    final textes = <String, String>{};
    var n = 0;
    Future<String?> prendrePhoto() async {
      final f = File('${dossier.path}/photo${n++}.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);
      textes[f.path] = cartes.removeAt(0);
      return f.path;
    }

    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    RecuSigne? resultat;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => resultat = await signerRecu(context,
                nom: 'Kossi Mensah',
                montant: 50000,
                date: '06/03/2027',
                prendrePhoto: prendrePhoto,
                lireTexte: (chemin) async => textes[chemin]!),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'NPI du membre'), '1234567890');
    await tester.enterText(find.widgetWithText(TextField, 'Nom du premier témoin'), 'Afi Dossou');
    await tester.enterText(find.widgetWithText(TextField, 'NPI du premier témoin'), '0987654321');
    final pads = find.byType(SignaturePad).evaluate().toList();
    for (final pad in pads.take(2)) {
      final finder = find.byWidget(pad.widget);
      await tester.ensureVisible(finder);
      await tester.drag(finder, const Offset(120, 30));
    }
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(() => tester.tap(find.text('Photographier sa carte CIP').first));
      await tester.pumpAndSettle();
    }

    // Un deuxième témoin à moitié rempli bloque : tout ou rien.
    await tester.enterText(find.widgetWithText(TextField, 'Nom du deuxième témoin'), 'Koffi Dossou');
    await tester.tap(find.text('Valider la remise'));
    await tester.pump();
    expect(resultat, isNull);
    expect(find.text('Le NPI compte 10 chiffres.'), findsOneWidget);
    expect(find.text('Le témoin doit signer.'), findsOneWidget);
    expect(find.text('Photographiez la carte CIP.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Nom du deuxième témoin'), '');
    await tester.runAsync(() async {
      await tester.tap(find.text('Valider la remise'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    expect(resultat?.temoinNom, 'Afi Dossou');
    expect(resultat?.cipTemoin, startsWith('data:image/jpeg;base64,'));
    expect(resultat?.temoin2Nom, isNull);
    expect(resultat?.temoin2Npi, isNull);
    expect(resultat?.temoin2Signature, isNull);
    expect(resultat?.cipTemoin2, isNull);
  });
}

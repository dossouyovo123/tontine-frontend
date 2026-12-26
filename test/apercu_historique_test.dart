import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/ui_kit.dart';

void main() {
  testWidgets('l\'aperçu montre les 5 dernières lignes et ouvre tout l\'historique', (tester) async {
    var ouvert = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ApercuHistorique(
            lignes: [for (var i = 1; i <= 7; i++) Text('ligne $i')],
            onVoirTout: () => ouvert = true,
          ),
        ),
      ),
    ));

    expect(find.text('ligne 5'), findsOneWidget);
    expect(find.text('ligne 6'), findsNothing);
    await tester.tap(find.text('Voir tout l\'historique (7)'));
    expect(ouvert, isTrue);
  });

  testWidgets('le lien vers l\'historique reste visible même avec peu de lignes', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ApercuHistorique(lignes: const [Text('a'), Text('b')], onVoirTout: () {})),
    ));
    expect(find.text('Voir tout l\'historique (2)'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/ui_kit.dart';


void main() {
  Future<List<String?>> monter(WidgetTester tester) async {
    final res = <String?>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => res.add(await showMotifDialog(context, title: 'Annuler ?')),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    return res;
  }

  testWidgets('un motif tout prêt se valide en deux touches', (tester) async {
    final res = await monter(tester);
    await tester.tap(find.text('Doublon'));
    await tester.pump();
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(res, ['Doublon']);
  });

  testWidgets('« Autre » exige un texte d\'au moins 3 caractères', (tester) async {
    final res = await monter(tester);
    await tester.tap(find.text('Autre…'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ab');
    await tester.tap(find.text('Valider'));
    await tester.pump();
    expect(find.text('Indiquez un motif d\'au moins 3 caractères.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Membre absent');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(res, ['Membre absent']);
  });
}

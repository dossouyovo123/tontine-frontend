import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/ui_kit.dart';


void main() {
  testWidgets('un succès affiche un titre, le message et se ferme seul', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Scaffold(body: Placeholder())));
    showAppSnack(tester.element(find.byType(Placeholder)), 'Kossi · 10 000 F encaissés');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('C\'est fait'), findsOneWidget);
    expect(find.text('Kossi · 10 000 F encaissés'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Kossi · 10 000 F encaissés'), findsNothing);
  });

  testWidgets('une erreur a son propre titre, et l\'action rappelle la fonction', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: const Scaffold(body: Placeholder())));
    var annule = false;
    showAppSnack(tester.element(find.byType(Placeholder)), 'Le serveur ne répond pas.', error: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Opération impossible'), findsOneWidget);

    showAppSnack(tester.element(find.byType(Placeholder)), 'Encaissement enregistré',
        actionLabel: 'Annuler', onAction: () => annule = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Opération impossible'), findsNothing, reason: 'une seule notification à la fois');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    expect(annule, isTrue);
    expect(find.text('Encaissement enregistré'), findsNothing);
  });
}

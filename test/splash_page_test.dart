import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/SplashPage.dart';

void main() {
  testWidgets('l\'écran d\'accueil montre le logo puis passe doucement à la suite', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SplashPage(suivante: (_) => const Scaffold(body: Text('Connexion'))),
    ));

    // Le logo est là dès la première image : il prend le relais du lancement Android.
    expect(find.byKey(const ValueKey('logo-tontine')), findsOneWidget);
    expect(find.text('J-solution'), findsOneWidget);
    // Au centre exact de l'écran, comme le logo du lancement Android.
    final ecran = tester.getCenter(find.byType(Scaffold));
    expect(tester.getCenter(find.byKey(const ValueKey('logo-tontine'))), ecran);
    expect(tester.getCenter(find.text('J-solution')).dx, ecran.dx);
    expect(find.text('Connexion'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('Connexion'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.byKey(const ValueKey('logo-tontine')), findsNothing);
  });

  testWidgets('une session encore valide ouvre directement l\'app', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SplashPage(
        suivante: (_) => const Scaffold(body: Text('Connexion')),
        reprise: () async => (_) => const Scaffold(body: Text('Accueil')),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 2200));
    await tester.pumpAndSettle();

    expect(find.text('Accueil'), findsOneWidget);
    expect(find.text('Connexion'), findsNothing);
  });

  testWidgets('sans session, on va à la connexion', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SplashPage(suivante: (_) => const Scaffold(body: Text('Connexion')), reprise: () async => null),
    ));
    await tester.pump(const Duration(milliseconds: 2200));
    await tester.pumpAndSettle();

    expect(find.text('Connexion'), findsOneWidget);
  });
}

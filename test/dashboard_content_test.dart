import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/DashboardContent.dart';

void main() {
  testWidgets('l\'accueil s\'affiche sans graphique, avec les tuiles', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final ouverts = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: DashboardContent(
          data: {
            'semaine_courante': 51,
            'membres': {'total': 40, 'actifs': 36},
            'cotisations_semaine': {'payes': 27, 'retard': 9, 'collecte': 45900},
            'totaux': {'cotisations': 2500000, 'distributions': 900000,
              'sanctions_encaisse': 12000, 'sanctions_en_attente': 8000},
            'depenses': {'total': 50000},
            'benefices': {'total': 120000},
            'evolution': [
              for (var s = 44; s <= 51; s++) {'semaine': s, 'montant': s * 1000},
            ],
          },
          nomAdmin: 'Jose Mario',
          caisseDuJour: 12000,
          semaine: 51,
          joursAvantSamedi: 1,
          actualisation: false,
          onActualiser: () async {},
          onOnglet: ouverts.add,
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Bonjour, Jose'), findsOneWidget);
    expect(find.text('75 %'), findsOneWidget);
    expect(find.text('Collecte · 8 semaines'), findsNothing);
    await tester.tap(find.text('Encaisser'));
    expect(ouverts, [2]);
  });

  testWidgets('après le dernier samedi, le prochain samedi est celui de la nouvelle tontine', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: DashboardContent(
          data: const {
            'semaine_courante': 52,
            'membres': {'total': 8, 'actifs': 8},
            'cotisations_semaine': {'payes': 8, 'retard': 0, 'collecte': 150200},
          },
          nomAdmin: 'Jose',
          caisseDuJour: null,
          semaine: 52,
          joursAvantSamedi: 4,
          actualisation: false,
          onActualiser: () async {},
          onOnglet: (_) {},
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('Nouvelle tontine dans 4 j'), findsOneWidget);
    expect(find.text('Samedi dans 4 j'), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/Core/ui_kit.dart';
import 'package:tontine/admin/DistributionsPage.dart';
import 'package:tontine/admin/Sanctions.dart';

Future<void> _monter(WidgetTester tester, Widget page) async {
  await initializeDateFormatting('fr_FR', null);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page));
  await tester.pump();
}

void main() {
  tearDown(() => ApiService().role = 'secondaire');

  testWidgets('le second admin voit les distributions sans pouvoir en faire', (tester) async {
    ApiService().role = 'secondaire';
    await _monter(tester, const DistributionsPage());
    expect(find.byTooltip('Historique des distributions'), findsOneWidget);
    expect(find.text('NOUVELLE DISTRIBUTION'), findsNothing);
  });

  testWidgets('l\'écran des distributions ne liste plus l\'historique, il est en haut', (tester) async {
    ApiService().role = 'principal';
    await _monter(tester, const DistributionsPage());
    expect(find.text('HISTORIQUE'), findsNothing);
    expect(find.byType(ApercuHistorique), findsNothing);
    expect(find.byTooltip('Historique des distributions'), findsOneWidget);
  });

  testWidgets('le principal garde le formulaire de distribution', (tester) async {
    ApiService().role = 'principal';
    await _monter(tester, const DistributionsPage());
    expect(find.text('NOUVELLE DISTRIBUTION'), findsOneWidget);
  });

  testWidgets('le second admin voit les sanctions sans pouvoir en appliquer', (tester) async {
    ApiService().role = 'secondaire';
    await _monter(tester, const SanctionsPage());
    expect(find.text('APPLIQUER UNE SANCTION'), findsNothing);
  });

  testWidgets('le principal garde le formulaire de sanction', (tester) async {
    ApiService().role = 'principal';
    await _monter(tester, const SanctionsPage());
    expect(find.text('APPLIQUER UNE SANCTION'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/MembresPage.dart';

Membre _m(int n, String nom) => Membre(
    id: n, numRegistre: n, nom: nom, telephone: '97', profession: 'Commerçant', dateInscription: '2027-01-02');

void main() {
  tearDown(() => TontineStore().membres = []);

  testWidgets('la recherche des membres est tolérante et laisse la place aux résultats', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    tester.view.physicalSize = const Size(1600, 3600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    TontineStore().membres = [_m(3, 'Blaïse Agossou'), _m(12, 'Kossi Mensah')];
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: MembresPage(aujourdhui: DateTime(2027, 3, 10))));
    await tester.pump();
    expect(find.text('TOTAL COTISÉ'), findsOneWidget);
    expect(tester.getTopLeft(find.text('TOTAL COTISÉ')).dy, lessThan(tester.getTopLeft(find.byType(TextField)).dy),
        reason: 'le bandeau est au-dessus de la recherche');
    expect(find.byTooltip('Nouveau membre'), findsOneWidget, reason: 'bouton d\'ajout en icône seule');
    expect(find.text('Nouveau membre'), findsNothing);

    await tester.enterText(find.byType(TextField), 'agossou blaise');
    await tester.pump();

    expect(find.text('Blaïse Agossou'), findsOneWidget);
    expect(find.text('Kossi Mensah'), findsNothing);
    expect(find.text('TOTAL COTISÉ'), findsNothing, reason: 'pendant la recherche, la place va aux résultats');

    await tester.tap(find.byTooltip('Effacer la recherche'));
    await tester.pump();
    expect(find.text('Kossi Mensah'), findsOneWidget);
    expect(find.text('TOTAL COTISÉ'), findsOneWidget);
  });
}

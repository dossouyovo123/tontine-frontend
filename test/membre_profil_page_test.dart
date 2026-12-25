import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:tontine/Core/Tontine_store.dart';
import 'package:tontine/Core/app_theme.dart';
import 'package:tontine/admin/MembresPage.dart';

void main() {
  testWidgets('la fiche membre s\'affiche sans erreur de mise en page', (tester) async {
    await initializeDateFormatting('fr_FR', null);
    final m = Membre.fromJson({
      'id': 1, 'num_registre': 1, 'nom': 'Jose Koffi', 'telephone': '95884076',
      'adresse': 'Cotonou', 'profession': 'Commerçant', 'is_active': true,
      'a_abandonne': false, 'date_inscription': '25/12/2026', 'semaines_cotisees': 3,
      'total_cotise_cfa': 5100, 'montant_cotisation': 1700, 'tontine_id': 1,
      'tontine': {'id': 1, 'nom': 'Tontine 1 700 F', 'categorie': 'petits', 'montant': 1700},
    });
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: MembreProfilPage(membre: m)));
    await tester.pump(const Duration(milliseconds: 500));
  });
}

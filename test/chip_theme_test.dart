import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/app_theme.dart';

Color? _couleur(WidgetTester tester, String texte) {
  final rich = tester.widget<RichText>(find.descendant(of: find.text(texte), matching: find.byType(RichText)));
  return rich.text.style?.color;
}

void main() {
  testWidgets('les puces non sélectionnées ont un texte lisible sur fond clair', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Wrap(children: [
          ActionChip(label: const Text('1 000 F'), onPressed: () {}),
          ChoiceChip(label: const Text('Tous'), selected: false, onSelected: (_) {}),
          ChoiceChip(label: const Text('Actif'), selected: true, onSelected: (_) {}),
        ]),
      ),
    ));

    expect(_couleur(tester, '1 000 F'), AppColors.text);
    expect(_couleur(tester, 'Tous'), AppColors.text);
    expect(_couleur(tester, 'Actif'), Colors.white);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/signature_pad.dart';

void main() {
  testWidgets('dessiner remplit la signature, effacer la vide', (tester) async {
    final ctrl = SignatureController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: SizedBox(width: 300, height: 160, child: SignaturePad(controller: ctrl)))),
    ));
    expect(ctrl.isEmpty, isTrue);

    await tester.drag(find.byType(SignaturePad), const Offset(120, 30));
    await tester.pump();
    expect(ctrl.isEmpty, isFalse);

    ctrl.clear();
    expect(ctrl.isEmpty, isTrue);
  });

  test('la signature s\'exporte en PNG base64', () async {
    final ctrl = SignatureController()
      ..ajouterTrait([const Offset(10, 10), const Offset(80, 40), const Offset(150, 20)]);

    final dataUrl = await ctrl.versPng(const Size(300, 160));

    expect(dataUrl, startsWith('data:image/png;base64,'));
    final png = base64Decode(dataUrl!.substring(22));
    expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
  });

  test('une signature vide ne s\'exporte pas', () async {
    expect(await SignatureController().versPng(const Size(300, 160)), isNull);
  });

  testWidgets('dans une page qui défile, un trait vertical dessine au lieu de faire défiler', (tester) async {
    final ctrl = SignatureController();
    final defilement = ScrollController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(controller: defilement, children: [
          const SizedBox(height: 300),
          SizedBox(height: 170, child: SignaturePad(controller: ctrl)),
          const SizedBox(height: 1200),
        ]),
      ),
    ));

    await tester.drag(find.byType(SignaturePad), const Offset(0, -80));
    await tester.pump();

    expect(ctrl.isEmpty, isFalse);
    expect(defilement.offset, 0);
  });
}

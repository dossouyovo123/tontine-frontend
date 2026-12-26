import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/ui_kit.dart';

void main() {
  testWidgets('revenir sur une page ne rouvre pas le clavier de sa recherche', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [FermeClavierObserver()],
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(children: [
            TextField(focusNode: focus),
            TextButton(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const Scaffold(body: Text('détail')))),
              child: const Text('ouvrir'),
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focus.hasFocus, isTrue);

    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    expect(focus.hasFocus, isFalse);
  });
}

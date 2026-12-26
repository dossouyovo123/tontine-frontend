import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/admin/RecuDistribution.dart';

void main() {
  test('le reçu cite les articles 14 et 15 du règlement', () {
    expect(phraseRecu('Kossi'), contains('les articles 14 et 15 du règlement'));
  });

  test('le reçu recueille l\'accord pour garder les photos des cartes CIP', () {
    expect(
        phraseRecu('Kossi'),
        contains('J\'accepte, ainsi que mes deux témoins, que la photo de nos cartes CIP soit conservée '
            'comme preuve de la remise jusqu\'à un an après la fin de la tontine.'));
  });
}

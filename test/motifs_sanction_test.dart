import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/admin/Sanctions.dart';

void main() {
  test('les pénalités manuelles suivent le règlement (art. 13 et NB)', () {
    int montant(String cle) => motifsSanction.firstWhere((m) => m['api_key'] == cle)['montant'] as int;

    expect(montant('absence_non_justifiee'), 500);
    expect(montant('retard_cotisation'), 300);
    expect(montant('livret_perdu'), 2000);
  });
}

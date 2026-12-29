import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/admin/Sanctions.dart';

void main() {
  test('seule la pénalité « livret perdu » se saisit à la main, les retards sont automatiques', () {
    expect(motifsSanction.map((m) => m['api_key']), ['livret_perdu']);
    expect(motifsSanction.single['montant'], 2000);
  });
}

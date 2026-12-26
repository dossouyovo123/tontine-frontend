import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/admin/RecuDistribution.dart';

void main() {
  test('le reçu cite les articles 14 et 15 du règlement', () {
    expect(phraseRecu('Kossi'), contains('les articles 14 et 15 du règlement'));
  });
}

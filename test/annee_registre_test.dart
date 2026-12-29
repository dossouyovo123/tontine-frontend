import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('après le samedi de la semaine 52, on inscrit déjà au registre suivant', () {
    expect(anneeRegistre(DateTime(2026, 12, 26, 18)), 2026); // samedi de la semaine 52
    expect(anneeRegistre(DateTime(2026, 12, 27, 9)), 2027);
    expect(anneeRegistre(DateTime(2027, 1, 4)), 2027);
    expect(anneeRegistre(DateTime(2027, 12, 25, 12)), 2027);
    expect(anneeRegistre(DateTime(2027, 12, 26)), 2028);
  });

  test('le membre connaît son registre et s\'il peut être réinscrit', () {
    final m = Membre.fromJson({
      'id': 1, 'num_registre': 4, 'nom': 'Afi', 'date_inscription': '07/03/2026',
      'annee_registre': 2026, 'peut_reinscrire': true,
    });
    expect(m.anneeRegistre, 2026);
    expect(m.peutReinscrire, isTrue);
  });
}

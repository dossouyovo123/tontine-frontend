import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

Membre _journalier() => Membre.fromJson({
      'id': 5, 'num_registre': 5, 'nom': 'Ada', 'montant_cotisation': 10200,
      'montant_journalier': 1700, 'frequence': 'journalier',
    });

void main() {
  test('un journalier a une mise de semaine de 6 jours', () {
    final m = _journalier();
    expect(m.estJournalier, isTrue);
    expect(m.montantJournalier, 1700);
    expect(m.montantCotisation, 10200);
  });

  test('par défaut on encaisse un jour, sinon le reste de la semaine', () {
    final store = TontineStore()..reset();
    final m = _journalier();

    expect(store.resteSemaine(m, 1), 10200);
    expect(store.resteAPayer(m, 1), 1700); // un jour

    store.versesPartiels[5] = {1: 1700}; // un jour déjà payé
    expect(store.resteSemaine(m, 1), 8500);
    expect(store.resteAPayer(m, 1), 1700); // encore un jour

    store.versesPartiels[5] = {1: 9000}; // moins d'un jour restant
    expect(store.resteAPayer(m, 1), 1200); // le reste de la semaine
  });
}

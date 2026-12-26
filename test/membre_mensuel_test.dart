import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

Membre _membre(String? frequence) => Membre.fromJson({
      'id': 4, 'num_registre': 4, 'nom': 'Afi', 'montant_cotisation': 10000,
      if (frequence != null) 'frequence': frequence,
    });

void main() {
  test('un membre est hebdomadaire sauf s\'il est inscrit au mois', () {
    expect(_membre(null).estMensuel, isFalse);
    expect(_membre('mensuel').estMensuel, isTrue);
  });

  test('un salarié doit le reste de son mois, les autres le reste de la semaine', () {
    final store = TontineStore()..reset();
    store.restesDuMois[4] = 50000;
    store.versesPartiels[4] = {1: 3000};

    expect(store.resteAPayer(_membre('mensuel'), 1), 50000);
    expect(store.resteAPayer(_membre('hebdo'), 1), 7000);
  });
}

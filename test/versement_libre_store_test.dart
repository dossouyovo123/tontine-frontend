import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('un versement sur plusieurs semaines met à jour chaque semaine et l\'avance', () {
    final store = TontineStore()..reset();
    store.appliquerVersement(7, 6, {
      'id': 60, 'num_semaine': 6, 'statut': 'paye', 'montant': 10000,
      'repartition': [
        {'id': 60, 'num_semaine': 6, 'statut': 'paye', 'montant': 10000},
        {'id': 70, 'num_semaine': 7, 'statut': 'paye', 'montant': 10000},
        {'id': 80, 'num_semaine': 8, 'statut': 'partiel', 'montant': 5000},
      ],
      'membre': {'semaines_cotisees': 2, 'total_cotise_cfa': 25000},
    });

    expect(store.cotisationsParMembre[7], {6: 'paye', 7: 'paye', 8: 'partiel'});
    expect(store.montantPartiel(7, 8), 5000);
    expect(store.getCotisationId(7, 7), 70);
    expect(store.avanceJusquA(7), 7);
  });

  test('l\'annulation d\'un lot remet toutes ses semaines à zéro', () {
    final store = TontineStore()..reset();
    store.appliquerVersement(7, 6, {
      'repartition': [
        {'id': 60, 'num_semaine': 6, 'statut': 'paye', 'montant': 10000},
        {'id': 70, 'num_semaine': 7, 'statut': 'paye', 'montant': 10000},
      ],
    });
    store.appliquerVersement(7, 6, {
      'statut': 'impaye',
      'repartition': [
        {'id': 60, 'num_semaine': 6, 'statut': 'impaye', 'montant': 0},
        {'id': 70, 'num_semaine': 7, 'statut': 'impaye', 'montant': 0},
      ],
    });

    expect(store.cotisationsParMembre[7], {6: 'impaye', 7: 'impaye'});
    expect(store.avanceJusquA(7), isNull);
  });

  test('une semaine d\'avant l\'inscription n\'est pas due', () {
    final store = TontineStore()..reset();
    store.cotisationsParMembre[8] = {51: 'non_du', 52: 'paye'};

    expect(store.estDuSemaine(8, 51), isFalse);
    expect(store.estDuSemaine(8, 52), isTrue);
    expect(store.estDuSemaine(9, 51), isTrue);
  });

  test('un membre absent de la semaine du serveur (pas inscrit cette année) n\'est pas à encaisser', () {
    final store = TontineStore()..reset();
    store.membres = [
      Membre(id: 1, numRegistre: 1, nom: 'Afi', telephone: '97', profession: 'X', dateInscription: '07/03/2026'),
      Membre(id: 10, numRegistre: 1, nom: 'José', telephone: '97', profession: 'X', dateInscription: '29/12/2026'),
    ];

    store.appliquerSemaine(52, [
      {'membre_id': 1, 'statut': 'impaye'},
    ]);

    expect(store.estDuSemaine(1, 52), isTrue);
    expect(store.estDuSemaine(10, 52), isFalse);
    store.membres = [];
  });

  test('les retards de la semaine sont gardés et se vident quand ils sont payés', () {
    final store = TontineStore()..reset();
    store.appliquerSemaine(52, [
      {'membre_id': 7, 'statut': 'impaye', 'retards': [18, 23, 24], 'retards_restes': [5000, 5000, 5000]},
      {'membre_id': 8, 'statut': 'impaye', 'retards': []},
    ]);
    expect(store.retardsDe(7).keys, [18, 23, 24]);
    expect(store.retardsDe(8), isEmpty);

    store.appliquerVersement(7, 52, {
      'repartition': [
        {'id': 1, 'num_semaine': 24, 'statut': 'paye', 'montant': 5000, 'reste': 0},
        {'id': 2, 'num_semaine': 23, 'statut': 'partiel', 'montant': 2000, 'reste': 3000},
      ],
    });
    expect(store.retardsDe(7), {18: 5000, 23: 3000});
  });
}

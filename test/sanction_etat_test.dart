import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/Tontine_store.dart';

void main() {
  test('une sanction mise de côté ou annulée ne compte pas, sauf si elle est payée', () {
    expect(sanctionComptee({'statut': 'en_attente', 'etat': null}), isTrue);
    expect(sanctionComptee({'statut': 'en_attente', 'etat': 'mise_de_cote'}), isFalse);
    expect(sanctionComptee({'statut': 'en_attente', 'etat': 'annulee'}), isFalse);
    expect(sanctionComptee({'statut': 'paye', 'etat': null}), isTrue);
  });

  test('libellé et statut d\'une sanction', () {
    expect(libelleSanction({'statut': 'paye'}), 'Payée');
    expect(libelleSanction({'statut': 'en_attente'}), 'En attente');
    expect(libelleSanction({'statut': 'en_attente', 'etat': 'mise_de_cote'}), 'Mise de côté');
    expect(libelleSanction({'statut': 'en_attente', 'etat': 'annulee'}), 'Annulée (abandon)');
  });
}

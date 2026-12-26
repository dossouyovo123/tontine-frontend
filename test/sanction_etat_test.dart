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

  test('la synthèse des sanctions ne compte que l\'année demandée', () {
    final sanctions = [
      {'statut': 'paye', 'montant': 500, 'date_sanction': '20/12/2026', 'etat': null},
      {'statut': 'en_attente', 'montant': 2000, 'date_sanction': '07/11/2026', 'etat': null},
      {'statut': 'paye', 'montant': 300, 'date_sanction': '06/02/2027', 'etat': null},
      {'statut': 'en_attente', 'montant': 500, 'date_sanction': '13/02/2027', 'etat': null},
      {'statut': 'en_attente', 'montant': 300, 'date_sanction': '13/02/2027', 'etat': 'annulee'},
    ];
    expect(totauxSanctions(sanctions, 2027), (encaisse: 300, attente: 500));
    expect(totauxSanctions(sanctions, 2026), (encaisse: 500, attente: 2000));
  });
}

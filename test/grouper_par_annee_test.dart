import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/admin/MembresPage.dart';

void main() {
  test('groupe les lignes par année, la plus récente d\'abord', () {
    final groupes = grouperParAnnee([
      {'date_distribution': '12/12/2026', 'montant': 100},
      {'date_distribution': '09/01/2027', 'montant': 200},
      {'date_distribution': '05/12/2026', 'montant': 300},
    ], 'date_distribution');

    expect(groupes.keys.toList(), [2027, 2026]);
    expect(groupes[2027]!.map((d) => d['montant']), [200]);
    expect(groupes[2026]!.map((d) => d['montant']), [100, 300]);
  });

  test('une date illisible ne fait pas planter le regroupement', () {
    final groupes = grouperParAnnee([
      {'date_sanction': null, 'montant': 1},
    ], 'date_sanction');

    expect(groupes.values.single.single['montant'], 1);
  });

  test('le dossier PDF ne garde que l\'année demandée', () {
    final lignes = [
      {'date_sanction': '26/12/2026', 'montant': 300},
      {'date_sanction': '03/01/2027', 'montant': 2000},
    ];

    expect(lignesDeLAnnee(lignes, 'date_sanction', 2027).map((s) => s['montant']), [2000]);
    expect(lignesDeLAnnee(lignes, 'date_sanction', 2028), isEmpty);
  });
}

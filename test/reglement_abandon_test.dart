import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:tontine/admin/MembresPage.dart';

String _f(int n) => NumberFormat('#,###', 'fr_FR').format(n);

void main() {
  test('le règlement d\'abandon détaille le partage', () {
    final lignes = lignesReglementAbandon({
      'cotise': 50000, 'prelevement': 10000, 'distributions': 15000, 'reste': 25000,
      'part_tontinier': 12500, 'part_membre': 12500, 'perd_tout': false, 'a_rendre_le': '25/12/2027',
    });

    expect(lignes, [
      'Cotisé sur le cycle : ${_f(50000)} CFA',
      'Prélèvement : ${_f(10000)} CFA',
      'Distributions reçues : ${_f(15000)} CFA',
      'Reste : ${_f(25000)} CFA, partagé en deux',
      'Part du tontinier : ${_f(12500)} CFA',
      'Part rendue au membre : ${_f(12500)} CFA, le 25/12/2027',
    ]);
  });

  test('sous 50 000 F cotisés, le membre perd tout', () {
    final lignes = lignesReglementAbandon({
      'cotise': 40000, 'prelevement': 10000, 'distributions': 0, 'reste': 30000,
      'part_tontinier': 30000, 'part_membre': 0, 'perd_tout': true, 'a_rendre_le': '25/12/2027',
    });

    expect(lignes.last, 'Moins de ${_f(50000)} CFA cotisés : le membre perd tout (${_f(30000)} CFA gardés par la tontine)');
  });
}

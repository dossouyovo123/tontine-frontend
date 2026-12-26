import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:tontine/admin/MembresPage.dart';

String _f(int n) => NumberFormat('#,###', 'fr_FR').format(n);

void main() {
  test('le règlement d\'abandon détaille le partage', () {
    final lignes = lignesReglementAbandon({
      'cotise': 50000, 'prelevement': 10000, 'distributions': 16000, 'reste': 24000,
      'part_caisse': 8000, 'part_membre': 16000, 'perd_tout': false, 'a_rendre_le': '25/01/2028',
    });

    expect(lignes, [
      'Cotisé sur le cycle : ${_f(50000)} CFA',
      'Prélèvement : ${_f(10000)} CFA',
      'Distributions reçues : ${_f(16000)} CFA',
      'Reste : ${_f(24000)} CFA, partagé en trois (règlement, art. 12)',
      'Part de la caisse (1/3) : ${_f(8000)} CFA',
      'Part rendue au membre (2/3) : ${_f(16000)} CFA, le 25/01/2028',
    ]);
  });

  test('sous 50 000 F cotisés, le membre perd tout', () {
    final lignes = lignesReglementAbandon({
      'cotise': 40000, 'prelevement': 10000, 'distributions': 0, 'reste': 30000,
      'part_caisse': 30000, 'part_membre': 0, 'perd_tout': true, 'a_rendre_le': '25/01/2028',
    });

    expect(lignes.last, 'Moins de ${_f(50000)} CFA cotisés : le membre perd tout (${_f(30000)} CFA gardés par la caisse)');
  });
}

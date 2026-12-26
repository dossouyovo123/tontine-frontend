import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:tontine/admin/Soldes.dart';

String _f(int n) => NumberFormat('#,###', 'fr_FR').format(n);

void main() {
  test('le solde dit qui doit à qui', () {
    expect(libelleSolde(const Solde(cotise: 50000, recu: 20000)), 'La tontine lui doit ${_f(30000)} F');
    expect(libelleSolde(const Solde(cotise: 20000, recu: 50000)), 'Doit ${_f(30000)} F à la tontine');
    expect(libelleSolde(const Solde(cotise: 20000, recu: 20000)), 'Solde équilibré');
  });

  test('le solde se lit dans la réponse du serveur', () {
    final s = Solde.fromJson({'total_cotise_cfa': 15000, 'total_distributions_recues': 20000});
    expect(s.doitALaTontine, isTrue);
    expect(s.ecart, 5000);
  });

  test('une distribution qui fait passer le membre en dette déclenche une alerte', () {
    const s = Solde(cotise: 50000, recu: 20000);
    expect(alerteDistribution(s, 30000, 'Kossi'), isNull);
    expect(alerteDistribution(s, 40000, 'Kossi'),
        'Après cette distribution, Kossi devra ${_f(10000)} F à la tontine.');
  });

  test('le prélèvement revient au tontinier : il est retiré du solde', () {
    final s = Solde.fromJson({'total_cotise_cfa': 12000, 'total_preleve': 12000, 'total_distributions_recues': 10000});
    expect(libelleSolde(s), 'Doit ${_f(10000)} F à la tontine');
    expect(texteSoldePdf(s),
        'Solde distributions : cotisé ${_f(12000)} CFA, prélevé ${_f(12000)} CFA, reçu ${_f(10000)} CFA. Doit ${_f(10000)} CFA à la tontine.');
  });

  test('le solde lu est celui de la tontine de l\'année, pas le cumul', () {
    final s = Solde.fromJson({
      'total_cotise_cfa': 540000, 'total_preleve': 20000, 'total_distributions_recues': 510000,
      'solde': {'annee': 2027, 'cotise': 20000, 'preleve': 10000, 'recu': 0, 'net': 10000},
    });
    expect(s.annee, 2027);
    expect(s.net, 10000);
    expect(texteSoldePdf(s),
        'Solde tontine 2027 : cotisé ${_f(20000)} CFA, prélevé ${_f(10000)} CFA, reçu 0 CFA. La tontine lui doit ${_f(10000)} CFA.');
  });
}

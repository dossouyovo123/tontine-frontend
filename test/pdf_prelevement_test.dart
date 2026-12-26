import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:tontine/admin/MembresPage.dart';

void main() {
  test('le PDF du membre résume son prélèvement', () {
    final montant = NumberFormat('#,###', 'fr_FR').format(10000);
    expect(textePrelevementPdf({'montant': 10000, 'date': '09/01/2027'}),
        'Prélèvement de l\'année effectué : $montant CFA le 09/01/2027');
    expect(textePrelevementPdf(null), 'Prélèvement de l\'année : pas encore effectué');
  });
}

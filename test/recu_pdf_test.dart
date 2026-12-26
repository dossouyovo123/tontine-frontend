import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:tontine/admin/RecuDistribution.dart';

// PNG 1x1 valide.
const _png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

void main() {
  test('le reçu PDF intègre la phrase et l\'image de signature', () async {
    final doc = pw.Document(compress: false)
      ..addPage(pw.Page(
        build: (_) => pdfRecuDistribution({
          'montant': 50000,
          'date_distribution': '06/03/2027',
          'membre': {'nom': 'Kossi Mensah'},
          'recu': phraseRecu('Kossi Mensah'),
          'signee': true,
          'signee_le': '06/03/2027 11:00',
          'remis_par': 'Principal',
          'signature': _png,
          'membre_npi': '1234567890',
          'temoin': {'nom': 'Afi Dossou', 'npi': '0987654321'},
          'temoin_signature': _png,
          'temoin2': {'nom': 'Koffi Dossou', 'npi': '1122334455'},
          'temoin2_signature': _png,
        }),
      ));

    final octets = await doc.save();

    expect(octets.length, greaterThan(1000));
    expect('/Subtype/Image'.allMatches(String.fromCharCodes(octets)).length, 6, reason: 'trois images (membre, deux témoins), chacune avec son masque de transparence');
  });
}

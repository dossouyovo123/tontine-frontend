import 'package:flutter_test/flutter_test.dart';
import 'package:tontine/Core/carte_cip.dart';

final _aujourdhui = DateTime(2027, 3, 6);

const _carte = '''
REPUBLIQUE DU BENIN
CERTIFICAT D'IDENTIFICATION PERSONNELLE
NPI 1234567890
Nom MENSAH
Prénoms KOSSI
Date de naissance 12/05/1990
Date d'expiration 15/08/2029
''';

void main() {
  test('une carte lisible, au bon NPI et non expirée est valide', () {
    final v = verifierCip(_carte, '1234567890', _aujourdhui);
    expect(v.etat, EtatCip.valide);
    expect(v.message, 'Carte vérifiée · valable jusqu\'au 15/08/2029');
  });

  test('le NPI peut être lu avec des espaces', () {
    expect(verifierCip(_carte.replaceFirst('1234567890', '12345 67890'), '1234567890', _aujourdhui).etat, EtatCip.valide);
  });

  test('un autre NPI sur la carte est refusé', () {
    final v = verifierCip(_carte, '1111111111', _aujourdhui);
    expect(v.etat, EtatCip.npiDifferent);
    expect(v.message, 'Le NPI de la carte (1234567890) ne correspond pas au NPI saisi.');
  });

  test('une carte expirée est refusée', () {
    final v = verifierCip(_carte.replaceFirst('15/08/2029', '01/01/2027'), '1234567890', _aujourdhui);
    expect(v.etat, EtatCip.expiree);
    expect(v.message, 'Carte expirée depuis le 01/01/2027.');
  });

  test('sans NPI lisible, la carte est illisible', () {
    expect(verifierCip('photo floue', '1234567890', _aujourdhui).etat, EtatCip.illisible);
  });

  test('sans date d\'expiration lisible, on ne devine pas : illisible', () {
    final sansExpiration = _carte.replaceFirst("Date d'expiration 15/08/2029", '');
    expect(verifierCip(sansExpiration, '1234567890', _aujourdhui).etat, EtatCip.illisible);
  });

  test('la date d\'expiration peut être sur la ligne suivante, avec des points', () {
    final texte = _carte.replaceFirst("Date d'expiration 15/08/2029", "DATE D'EXPIRATION\n15.08.2029");
    expect(verifierCip(texte, '1234567890', _aujourdhui).etat, EtatCip.valide);
  });
}

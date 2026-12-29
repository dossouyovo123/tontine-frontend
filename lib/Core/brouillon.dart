import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Brouillon d'un formulaire, gardé sur le téléphone : on le retrouve après avoir quitté l'app ou la page.
/// On l'efface une fois le formulaire enregistré ou annulé.
class Brouillon {
  final String cle;
  const Brouillon(this.cle);

  String get _cle => 'brouillon_$cle';

  Future<Map<String, dynamic>?> lire() async {
    final brut = (await SharedPreferences.getInstance()).getString(_cle);
    if (brut == null) return null;
    try {
      return jsonDecode(brut) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> ecrire(Map<String, dynamic> valeurs) async =>
      (await SharedPreferences.getInstance()).setString(_cle, jsonEncode(valeurs));

  Future<void> effacer() async => (await SharedPreferences.getInstance()).remove(_cle);
}

import 'dart:convert';
import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

enum EtatCip { valide, illisible, npiDifferent, expiree }

class VerificationCip {
  final EtatCip etat;
  final String message;
  const VerificationCip(this.etat, this.message);

  bool get valide => etat == EtatCip.valide;
}

final _dateFr = DateFormat('dd/MM/yyyy');
final _date = RegExp(r'(\d{2})[./\- ](\d{2})[./\- ](\d{4})');
const _illisible = VerificationCip(
    EtatCip.illisible, 'Carte illisible : reprenez la photo bien à plat, sans reflet, en cadrant toute la carte.');

/// Compare le texte lu sur la carte CIP au NPI saisi, et lit la date d'expiration.
/// Faute de libellé « expiration » lisible, on ne devine pas : la carte est déclarée illisible.
VerificationCip verifierCip(String texteLu, String npiSaisi, DateTime aujourdhui) {
  final lignes = texteLu.split('\n');

  final npiLus = {
    for (final l in lignes)
      for (final m in RegExp(r'(?<!\d)\d{10}(?!\d)').allMatches(l.replaceAll(RegExp(r'\s'), ''))) m.group(0)!,
  };
  if (npiLus.isEmpty) return _illisible;
  if (!npiLus.contains(npiSaisi)) {
    return VerificationCip(
        EtatCip.npiDifferent, 'Le NPI de la carte (${npiLus.first}) ne correspond pas au NPI saisi.');
  }

  DateTime? expiration;
  for (var i = 0; i < lignes.length && expiration == null; i++) {
    if (!lignes[i].toLowerCase().contains('expir')) continue;
    expiration = _lireDate(lignes[i]) ?? (i + 1 < lignes.length ? _lireDate(lignes[i + 1]) : null);
  }
  if (expiration == null) return _illisible;

  final jour = DateTime(aujourdhui.year, aujourdhui.month, aujourdhui.day);
  if (expiration.isBefore(jour)) {
    return VerificationCip(EtatCip.expiree, 'Carte expirée depuis le ${_dateFr.format(expiration)}.');
  }
  return VerificationCip(EtatCip.valide, 'Carte vérifiée · valable jusqu\'au ${_dateFr.format(expiration)}');
}

DateTime? _lireDate(String ligne) {
  final m = _date.firstMatch(ligne);
  if (m == null) return null;
  final j = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), a = int.parse(m.group(3)!);
  final d = DateTime(a, mo, j);
  return d.day == j && d.month == mo ? d : null;
}

/// Ouvre l'appareil photo ; renvoie le chemin de l'image ou null si on annule.
typedef PrendrePhoto = Future<String?> Function();

/// Lit le texte d'une image.
typedef LireTexte = Future<String> Function(String chemin);

Future<String?> prendrePhotoCamera() async =>
    (await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 80))?.path;

/// Reconnaissance de texte sur le téléphone, hors ligne : l'image ne part vers aucun service tiers.
Future<String> lireTexteSurTelephone(String chemin) async {
  final lecteur = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    return (await lecteur.processImage(InputImage.fromFilePath(chemin))).text;
  } finally {
    await lecteur.close();
  }
}

/// Photo prête à envoyer (JPEG en data URL), ou null si le fichier n'est pas un JPEG.
Future<String?> photoEnDataUrl(String chemin) async {
  final octets = await File(chemin).readAsBytes();
  if (octets.length < 3 || octets[0] != 0xFF || octets[1] != 0xD8 || octets[2] != 0xFF) return null;
  return 'data:image/jpeg;base64,${base64Encode(octets)}';
}

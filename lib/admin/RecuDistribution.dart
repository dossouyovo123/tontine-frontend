import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/carte_cip.dart';
import '../Core/signature_pad.dart';
import '../Core/ui_kit.dart';

/// Phrase du reçu, identique à celle enregistrée par le serveur.
String phraseRecu(String nom) =>
    'Je soussigné $nom, reconnait avoir ramassé en tranche. '
    'Je m\'engage à respecter les articles 14 et 15 du règlement de l\'association. '
    'J\'accepte, ainsi que mes témoins, que la photo de nos cartes CIP soit conservée comme preuve de la remise '
    'jusqu\'à un an après la fin de la tontine. '
    'Le présent document lui est délivré pour servir et valoir ce que de droit.';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Ce que la remise produit : NPI du membre, un ou deux témoins et les signatures (PNG en data URL).
/// Le deuxième témoin est facultatif (demande du chef) : ses champs sont alors null.
class RecuSigne {
  final String signature, membreNpi, temoinNom, temoinNpi, temoinSignature;
  final String? temoin2Nom, temoin2Npi, temoin2Signature;
  final String cipMembre, cipTemoin;
  final String? cipTemoin2;
  const RecuSigne({
    required this.signature,
    required this.membreNpi,
    required this.temoinNom,
    required this.temoinNpi,
    required this.temoinSignature,
    this.temoin2Nom,
    this.temoin2Npi,
    this.temoin2Signature,
    required this.cipMembre,
    required this.cipTemoin,
    this.cipTemoin2,
  });
}

/// Page plein écran : le membre puis son ou ses témoins signent sous la phrase du reçu et
/// photographient leur carte CIP ; null si on revient en arrière.
Future<RecuSigne?> signerRecu(BuildContext context,
        {required String nom,
        required int montant,
        required String date,
        PrendrePhoto prendrePhoto = prendrePhotoCamera,
        LireTexte lireTexte = lireTexteSurTelephone}) =>
    Navigator.push<RecuSigne>(
      context,
      MaterialPageRoute(
          builder: (_) => _SignerRecu(
              nom: nom, montant: montant, date: date, prendrePhoto: prendrePhoto, lireTexte: lireTexte)),
    );

/// Photo de carte CIP prise pour une personne, et le texte lu dessus.
class _Cip {
  String? chemin, texte;
  bool lecture = false;
}

class _SignerRecu extends StatefulWidget {
  final String nom;
  final int montant;
  final String date;
  final PrendrePhoto prendrePhoto;
  final LireTexte lireTexte;
  const _SignerRecu(
      {required this.nom,
      required this.montant,
      required this.date,
      required this.prendrePhoto,
      required this.lireTexte});

  @override
  State<_SignerRecu> createState() => _SignerRecuState();
}

class _SignerRecuState extends State<_SignerRecu> {
  final _signature = SignatureController();
  final _signatureTemoin = SignatureController();
  final _signatureTemoin2 = SignatureController();
  final _npi = TextEditingController();
  final _temoinNom = TextEditingController();
  final _temoinNpi = TextEditingController();
  final _temoin2Nom = TextEditingController();
  final _temoin2Npi = TextEditingController();
  final _cip = {'cip': _Cip(), 'temoinCip': _Cip(), 'temoin2Cip': _Cip()};
  final _erreurs = <String, String>{};
  bool _enCours = false;
  Size _taillePad = const Size(320, 170);

  static final _npiValide = RegExp(r'^\d{10}$');

  @override
  void dispose() {
    for (final c in [_signature, _signatureTemoin, _signatureTemoin2]) {
      c.dispose();
    }
    for (final c in [_npi, _temoinNom, _temoinNpi, _temoin2Nom, _temoin2Npi]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _valider() async {
    FocusScope.of(context).unfocus();
    final npi = _npi.text.trim(), temoinNpi = _temoinNpi.text.trim(), temoin2Npi = _temoin2Npi.text.trim();
    // Deuxième témoin : facultatif, mais complet dès qu'on a commencé à le remplir.
    final avecTemoin2 = _temoin2Nom.text.trim().isNotEmpty ||
        temoin2Npi.isNotEmpty ||
        !_signatureTemoin2.isEmpty ||
        _cip['temoin2Cip']!.chemin != null;
    final erreurs = <String, String>{
      if (!_npiValide.hasMatch(npi)) 'npi': 'Le NPI compte 10 chiffres.',
      if (_signature.isEmpty) 'signature': 'Le membre doit signer.',
      if (_temoinNom.text.trim().isEmpty) 'temoinNom': 'Le nom du témoin est obligatoire.',
      if (!_npiValide.hasMatch(temoinNpi))
        'temoinNpi': 'Le NPI compte 10 chiffres.'
      else if (temoinNpi == npi)
        'temoinNpi': 'Le témoin doit être une autre personne que le membre.',
      if (_signatureTemoin.isEmpty) 'temoinSignature': 'Le témoin doit signer.',
      if (avecTemoin2) ...{
        if (_temoin2Nom.text.trim().isEmpty) 'temoin2Nom': 'Le nom du témoin est obligatoire.',
        if (!_npiValide.hasMatch(temoin2Npi))
          'temoin2Npi': 'Le NPI compte 10 chiffres.'
        else if (temoin2Npi == npi)
          'temoin2Npi': 'Le témoin doit être une autre personne que le membre.'
        else if (temoin2Npi == temoinNpi)
          'temoin2Npi': 'Les deux témoins doivent être des personnes différentes.',
        if (_signatureTemoin2.isEmpty) 'temoin2Signature': 'Le témoin doit signer.',
      },
      for (final (cle, npiSaisi) in [
        ('cip', npi),
        ('temoinCip', temoinNpi),
        if (avecTemoin2) ('temoin2Cip', temoin2Npi),
      ])
        if (_erreurCip(cle, npiSaisi) case final erreur?) cle: erreur,
    };
    setState(() => _erreurs
      ..clear()
      ..addAll(erreurs));
    if (erreurs.isNotEmpty) return;

    setState(() => _enCours = true);
    final png = await _signature.versPng(_taillePad);
    final pngTemoin = await _signatureTemoin.versPng(_taillePad);
    final pngTemoin2 = avecTemoin2 ? await _signatureTemoin2.versPng(_taillePad) : null;
    final cips = [
      for (final cle in ['cip', 'temoinCip', if (avecTemoin2) 'temoin2Cip']) await photoEnDataUrl(_cip[cle]!.chemin!)
    ];
    if (!mounted) return;
    if (cips.contains(null)) {
      setState(() {
        _enCours = false;
        _erreurs['cip'] = 'Photo illisible, reprenez-la.';
      });
      return;
    }
    Navigator.pop(
        context,
        RecuSigne(
          signature: png!,
          membreNpi: npi,
          temoinNom: _temoinNom.text.trim(),
          temoinNpi: temoinNpi,
          temoinSignature: pngTemoin!,
          temoin2Nom: avecTemoin2 ? _temoin2Nom.text.trim() : null,
          temoin2Npi: avecTemoin2 ? temoin2Npi : null,
          temoin2Signature: pngTemoin2,
          cipMembre: cips[0]!,
          cipTemoin: cips[1]!,
          cipTemoin2: avecTemoin2 ? cips[2] : null,
        ));
  }

  VerificationCip? _verification(String cle, String npi) {
    final c = _cip[cle]!;
    return c.texte == null ? null : verifierCip(c.texte!, npi, DateTime.now());
  }

  String? _erreurCip(String cle, String npi) {
    if (_cip[cle]!.chemin == null) return 'Photographiez la carte CIP.';
    final v = _verification(cle, npi);
    return v == null || v.valide ? null : v.message;
  }

  Future<void> _photographier(String cle) async {
    final c = _cip[cle]!;
    final chemin = await widget.prendrePhoto();
    if (chemin == null || !mounted) return;
    setState(() {
      c.lecture = true;
      _erreurs.remove(cle);
    });
    String texte;
    try {
      texte = await widget.lireTexte(chemin);
    } catch (_) {
      texte = '';
    }
    if (!mounted) return;
    setState(() {
      c
        ..chemin = chemin
        ..texte = texte
        ..lecture = false;
    });
  }

  Widget _carteCip(String cle, TextEditingController npi) {
    final c = _cip[cle]!;
    final v = _verification(cle, npi.text.trim());
    final couleur = v == null ? AppColors.textMuted : (v.valide ? AppColors.success : AppColors.danger);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        if (c.chemin != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(File(c.chemin!),
                width: 64,
                height: 42,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                    width: 64, height: 42, color: AppColors.background, child: const Icon(Icons.badge_outlined))),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _enCours || c.lecture ? null : () => _photographier(cle),
            icon: c.lecture
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.photo_camera_outlined, size: 18),
            label: Text(c.chemin == null ? 'Photographier sa carte CIP' : 'Reprendre la photo'),
          ),
        ),
      ]),
      if (v != null) ...[
        const SizedBox(height: 6),
        Row(children: [
          Icon(v.valide ? Icons.verified_outlined : Icons.error_outline_rounded, size: 16, color: couleur),
          const SizedBox(width: 6),
          Expanded(child: Text(v.message, style: TextStyle(color: couleur, fontSize: 12.5))),
        ]),
      ] else if (_erreurs[cle] != null) ...[
        const SizedBox(height: 6),
        Text(_erreurs[cle]!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
      ],
    ]);
  }

  Widget _npiChamp(TextEditingController ctrl, String label, String cle, {bool dernier = false}) => TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        maxLength: 10,
        textInputAction: dernier ? TextInputAction.done : TextInputAction.next,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
            labelText: label, prefixIcon: const Icon(Icons.badge_outlined, size: 20), errorText: _erreurs[cle], counterText: ''),
      );

  Widget _pad(SignatureController ctrl, String titre, String cle) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(titre,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
            ),
            TextButton.icon(
              onPressed: _enCours ? null : ctrl.clear,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Effacer'),
            ),
          ]),
          LayoutBuilder(builder: (context, c) {
            _taillePad = Size(c.maxWidth, 170);
            return SizedBox(height: 170, child: SignaturePad(controller: ctrl));
          }),
          if (_erreurs[cle] != null) ...[
            const SizedBox(height: 6),
            Text(_erreurs[cle]!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
          ],
        ],
      );

  List<Widget> _temoin(String rang, TextEditingController nom, TextEditingController npi,
          SignatureController signature, String cle) =>
      [
        TextField(
          controller: nom,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
              labelText: 'Nom du $rang témoin',
              prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
              errorText: _erreurs['${cle}Nom']),
        ),
        const SizedBox(height: 12),
        _npiChamp(npi, 'NPI du $rang témoin', '${cle}Npi', dernier: true),
        const SizedBox(height: 8),
        _carteCip('${cle}Cip', npi),
        const SizedBox(height: 12),
        _pad(signature, 'Signature du $rang témoin', '${cle}Signature'),
      ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: 'Reçu à signer',
          subtitle: '${widget.nom} · ${_fmt.format(widget.montant)} F CFA · le ${widget.date}',
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _Phrase(phraseRecu(widget.nom)),
            const SizedBox(height: 16),
            _npiChamp(_npi, 'NPI du membre', 'npi'),
            const SizedBox(height: 8),
            _carteCip('cip', _npi),
            const SizedBox(height: 12),
            _pad(_signature, 'Signature du membre', 'signature'),
            const SizedBox(height: 24),
            const Text('Témoins',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
            const SizedBox(height: 2),
            const Text(
                'Des témoins portant le même nom de famille que le membre (règlement, art. 9). '
                'Un seul suffit. Ils répondent de la remise en cas de décès du membre ou de litige.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: 12),
            ..._temoin('premier', _temoinNom, _temoinNpi, _signatureTemoin, 'temoin'),
            const SizedBox(height: 20),
            const Text('Deuxième témoin (facultatif)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
            const SizedBox(height: 8),
            ..._temoin('deuxième', _temoin2Nom, _temoin2Npi, _signatureTemoin2, 'temoin2'),
            const SizedBox(height: 16),
            const Text('Les cartes CIP doivent être lisibles et non expirées ; le NPI lu doit être celui saisi.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _enCours ? null : _valider,
              icon: const Icon(Icons.draw_rounded),
              label: const Text('Valider la remise'),
            ),
          ),
        ),
      );
}

class _Phrase extends StatelessWidget {
  final String texte;
  const _Phrase(this.texte);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(texte,
            style: const TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.text, fontStyle: FontStyle.italic)),
      );
}

/// Affiche le reçu d'une distribution : phrase, signature, qui a remis l'argent et quand.
Future<void> voirRecu(BuildContext context, int distributionId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FutureBuilder<Map<String, dynamic>>(
        future: ApiService().getDistribution(distributionId),
        builder: (context, snap) {
          final d = snap.data;
          // Trois signatures : le reçu peut dépasser la hauteur de l'écran.
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: snap.hasError
                ? const EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Reçu indisponible',
                    message: 'Impossible de charger le reçu.')
                : d == null
                    ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
                    : _Recu(d),
          );
        },
      ),
    );

class _Recu extends StatelessWidget {
  final Map<String, dynamic> d;
  const _Recu(this.d);

  @override
  Widget build(BuildContext context) {
    final nom = (d['membre']?['nom'] ?? '').toString();
    final signature = d['signature'] as String?;
    final signee = d['signee'] == true && signature != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        const Expanded(
          child: Text('Reçu de distribution',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
        ),
        StatusPill(
            label: signee ? 'Signée' : 'Non signée',
            color: signee ? AppColors.success : AppColors.warning),
      ]),
      const SizedBox(height: 4),
      Text('$nom · ${_fmt.format(d['montant'] ?? 0)} F CFA · le ${d['date_distribution'] ?? ''}',
          style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
      const SizedBox(height: 16),
      _Phrase((d['recu'] as String?) ?? phraseRecu(nom)),
      const SizedBox(height: 16),
      if (signee) ...[
        Container(
          height: 150,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(base64Decode(signature.substring(22)), fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 10),
        Text(
            [
              if (d['signee_le'] != null) 'Signé le ${d['signee_le']}',
              if (d['remis_par'] != null) 'remis par ${d['remis_par']}',
            ].join(' · '),
            style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
      ] else
        const Text('Distribution enregistrée avant la signature électronique.',
            style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
      if (d['membre_npi'] != null) ...[
        const SizedBox(height: 6),
        Text('NPI du membre : ${d['membre_npi']}', style: const TextStyle(fontSize: 12.5, color: AppColors.text)),
      ],
      for (final cle in ['temoin', 'temoin2'])
        if (d[cle] is Map) ...[
          const SizedBox(height: 16),
          Text('Témoin : ${d[cle]['nom']} · NPI ${d[cle]['npi']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
          if (d['${cle}_signature'] is String) ...[
            const SizedBox(height: 8),
            Container(
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(base64Decode((d['${cle}_signature'] as String).substring(22)), fit: BoxFit.contain),
              ),
            ),
          ],
        ],
      // Envoyées par le serveur au seul admin principal ; jamais dans le PDF partagé.
      if (d['cip'] is Map) ...[
        const SizedBox(height: 20),
        const Text('Cartes CIP',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
        for (final (cle, titre) in [('membre', 'Membre'), ('temoin', 'Premier témoin'), ('temoin2', 'Deuxième témoin')])
          if (d['cip'][cle] is String) ...[
            const SizedBox(height: 10),
            Text(titre, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(base64Decode((d['cip'][cle] as String).substring(23)), fit: BoxFit.contain),
            ),
          ],
      ],
      if ((d['note'] as String?)?.isNotEmpty ?? false) ...[
        const SizedBox(height: 12),
        Text('Note : ${d['note']}', style: const TextStyle(fontSize: 13, color: AppColors.text)),
      ],
    ]);
  }
}


/// Bloc « reçu » pour le PDF : phrase, puis les signatures du membre et de ses témoins
/// côte à côte sur une seule rangée, pour que le reçu tienne sur une page.
pw.Widget pdfRecuDistribution(Map<String, dynamic> d) {
  final nom = (d['membre']?['nom'] ?? '').toString();
  final signature = d['signature'] as String?;

  pw.Widget case_(String? png, List<String> lignes) => pw.Expanded(
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            height: 56,
            decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600))),
            child: png != null && png.startsWith('data:image/png;base64,')
                ? pw.Image(pw.MemoryImage(base64Decode(png.substring(22))), fit: pw.BoxFit.contain)
                : null,
          ),
          pw.SizedBox(height: 3),
          for (final l in lignes) pw.Text(l, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
        ]),
      );

  final signee = signature != null && signature.startsWith('data:image/png;base64,');
  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 10),
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Reçu du ${d['date_distribution'] ?? ''} · ${_fmt.format(d['montant'] ?? 0)} F CFA',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.Text((d['recu'] as String?) ?? phraseRecu(nom),
          style: pw.TextStyle(fontSize: 10, fontStyle: pw.FontStyle.italic, lineSpacing: 2)),
      pw.SizedBox(height: 10),
      if (signee)
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          case_(signature, [
            'Membre : $nom',
            if (d['membre_npi'] != null) 'NPI ${d['membre_npi']}',
          ]),
          for (final cle in ['temoin', 'temoin2'])
            if (d[cle] is Map) ...[
              pw.SizedBox(width: 12),
              case_(d['${cle}_signature'] as String?, ['Témoin : ${d[cle]['nom']}', 'NPI ${d[cle]['npi']}']),
            ],
        ])
      else
        pw.Text('Non signée (distribution enregistrée avant la signature électronique).',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      if (signee && (d['signee_le'] != null || d['remis_par'] != null)) ...[
        pw.SizedBox(height: 6),
        pw.Text(
            [
              if (d['signee_le'] != null) 'Signé le ${d['signee_le']}',
              if (d['remis_par'] != null) 'remis par ${d['remis_par']}',
            ].join(' · '),
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ]),
  );
}

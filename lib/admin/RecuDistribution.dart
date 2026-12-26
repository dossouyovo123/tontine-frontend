import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/signature_pad.dart';
import '../Core/ui_kit.dart';

/// Phrase du reçu, identique à celle enregistrée par le serveur.
String phraseRecu(String nom) =>
    'Je soussigné $nom, reconnait avoir ramassé en tranche. '
    'Je m\'engage à respecter les articles 14 et 15 du règlement de l\'association. '
    'Le présent document lui est délivré pour servir et valoir ce que de droit.';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Ce que la remise produit : NPI du membre, deux témoins (art. 9) et les trois signatures (PNG en data URL).
class RecuSigne {
  final String signature, membreNpi, temoinNom, temoinNpi, temoinSignature, temoin2Nom, temoin2Npi, temoin2Signature;
  const RecuSigne({
    required this.signature,
    required this.membreNpi,
    required this.temoinNom,
    required this.temoinNpi,
    required this.temoinSignature,
    required this.temoin2Nom,
    required this.temoin2Npi,
    required this.temoin2Signature,
  });
}

/// Page plein écran : le membre puis les deux témoins signent sous la phrase du reçu ; null si on revient en arrière.
Future<RecuSigne?> signerRecu(BuildContext context,
        {required String nom, required int montant, required String date}) =>
    Navigator.push<RecuSigne>(
      context,
      MaterialPageRoute(builder: (_) => _SignerRecu(nom: nom, montant: montant, date: date)),
    );

class _SignerRecu extends StatefulWidget {
  final String nom;
  final int montant;
  final String date;
  const _SignerRecu({required this.nom, required this.montant, required this.date});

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
    final erreurs = <String, String>{
      if (!_npiValide.hasMatch(npi)) 'npi': 'Le NPI compte 10 chiffres.',
      if (_signature.isEmpty) 'signature': 'Le membre doit signer.',
      if (_temoinNom.text.trim().isEmpty) 'temoinNom': 'Le nom du témoin est obligatoire.',
      if (!_npiValide.hasMatch(temoinNpi))
        'temoinNpi': 'Le NPI compte 10 chiffres.'
      else if (temoinNpi == npi)
        'temoinNpi': 'Le témoin doit être une autre personne que le membre.',
      if (_signatureTemoin.isEmpty) 'temoinSignature': 'Le témoin doit signer.',
      if (_temoin2Nom.text.trim().isEmpty) 'temoin2Nom': 'Le nom du témoin est obligatoire.',
      if (!_npiValide.hasMatch(temoin2Npi))
        'temoin2Npi': 'Le NPI compte 10 chiffres.'
      else if (temoin2Npi == npi)
        'temoin2Npi': 'Le témoin doit être une autre personne que le membre.'
      else if (temoin2Npi == temoinNpi)
        'temoin2Npi': 'Les deux témoins doivent être des personnes différentes.',
      if (_signatureTemoin2.isEmpty) 'temoin2Signature': 'Le témoin doit signer.',
    };
    setState(() => _erreurs
      ..clear()
      ..addAll(erreurs));
    if (erreurs.isNotEmpty) return;

    setState(() => _enCours = true);
    final png = await _signature.versPng(_taillePad);
    final pngTemoin = await _signatureTemoin.versPng(_taillePad);
    final pngTemoin2 = await _signatureTemoin2.versPng(_taillePad);
    if (!mounted) return;
    Navigator.pop(
        context,
        RecuSigne(
          signature: png!,
          membreNpi: npi,
          temoinNom: _temoinNom.text.trim(),
          temoinNpi: temoinNpi,
          temoinSignature: pngTemoin!,
          temoin2Nom: _temoin2Nom.text.trim(),
          temoin2Npi: temoin2Npi,
          temoin2Signature: pngTemoin2!,
        ));
  }

  Widget _npiChamp(TextEditingController ctrl, String label, String cle, {bool dernier = false}) => TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        maxLength: 10,
        textInputAction: dernier ? TextInputAction.done : TextInputAction.next,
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
            _pad(_signature, 'Signature du membre', 'signature'),
            const SizedBox(height: 24),
            const Text('Témoins',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
            const SizedBox(height: 2),
            const Text(
                'Deux témoins portant le même nom de famille que le membre (règlement, art. 9). '
                'Ils répondent de la remise en cas de décès du membre ou de litige.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
            const SizedBox(height: 12),
            ..._temoin('premier', _temoinNom, _temoinNpi, _signatureTemoin, 'temoin'),
            const SizedBox(height: 20),
            ..._temoin('second', _temoin2Nom, _temoin2Npi, _signatureTemoin2, 'temoin2'),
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
      if ((d['note'] as String?)?.isNotEmpty ?? false) ...[
        const SizedBox(height: 12),
        Text('Note : ${d['note']}', style: const TextStyle(fontSize: 13, color: AppColors.text)),
      ],
    ]);
  }
}


/// Bloc « reçu » pour le PDF : phrase, signature du membre, date et admin qui a remis l'argent.
pw.Widget pdfRecuDistribution(Map<String, dynamic> d) {
  final nom = (d['membre']?['nom'] ?? '').toString();
  final signature = d['signature'] as String?;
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
      pw.SizedBox(height: 8),
      if (signature != null && signature.startsWith('data:image/png;base64,'))
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Container(
            width: 180,
            height: 70,
            decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600))),
            child: pw.Image(pw.MemoryImage(base64Decode(signature.substring(22))), fit: pw.BoxFit.contain),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Text(
                [
                  'Signature de $nom',
                  if (d['signee_le'] != null) 'le ${d['signee_le']}',
                  if (d['remis_par'] != null) 'remis par ${d['remis_par']}',
                ].join(' · '),
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ),
        ])
      else
        pw.Text('Non signée (distribution enregistrée avant la signature électronique).',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      if (d['membre_npi'] != null) ...[
        pw.SizedBox(height: 4),
        pw.Text('NPI du membre : ${d['membre_npi']}', style: const pw.TextStyle(fontSize: 9)),
      ],
      for (final cle in ['temoin', 'temoin2'])
        if (d[cle] is Map) ...[
          pw.SizedBox(height: 8),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            if ((d['${cle}_signature'] as String?)?.startsWith('data:image/png;base64,') ?? false)
              pw.Container(
                width: 180,
                height: 70,
                decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey600))),
                child: pw.Image(pw.MemoryImage(base64Decode((d['${cle}_signature'] as String).substring(22))),
                    fit: pw.BoxFit.contain),
              ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Text('Témoin : ${d[cle]['nom']} · NPI ${d[cle]['npi']}',
                  style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            ),
          ]),
        ],
    ]),
  );
}

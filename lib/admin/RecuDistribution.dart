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
    'Je m\'engage à respecter les articles 13 et 14 du règlement de l\'association. '
    'Le présent document lui est délivré pour servir et valoir ce que de droit.';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Fait signer le membre sous la phrase du reçu ; renvoie la signature (PNG en data URL) ou null.
Future<String?> signerRecu(BuildContext context,
        {required String nom, required int montant, required String date}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      builder: (_) => _SignerRecu(nom: nom, montant: montant, date: date),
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
  String? _erreur;
  bool _enCours = false;

  @override
  void dispose() {
    _signature.dispose();
    super.dispose();
  }

  Future<void> _valider(Size taille) async {
    if (_signature.isEmpty) {
      setState(() => _erreur = 'Le membre doit signer avant de recevoir l\'argent.');
      return;
    }
    setState(() => _enCours = true);
    final png = await _signature.versPng(taille);
    if (mounted) Navigator.pop(context, png);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 18),
          const Text('Reçu à signer',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
          const SizedBox(height: 4),
          Text('${widget.nom} · ${_fmt.format(widget.montant)} F CFA · le ${widget.date}',
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          const SizedBox(height: 16),
          _Phrase(phraseRecu(widget.nom)),
          const SizedBox(height: 16),
          const Text('Signature du membre',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, c) {
            final taille = Size(c.maxWidth, 170);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: taille.height, child: SignaturePad(controller: _signature)),
              if (_erreur != null) ...[
                const SizedBox(height: 8),
                Text(_erreur!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
              ],
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                    onPressed: _enCours ? null : _signature.clear,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Effacer'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                    onPressed: _enCours ? null : () => _valider(taille),
                    icon: const Icon(Icons.draw_rounded),
                    label: const Text('Valider la remise'),
                  ),
                ),
              ]),
            ]);
          }),
        ]),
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
          return Padding(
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
    ]),
  );
}

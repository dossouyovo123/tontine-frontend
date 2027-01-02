import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

final _fmt = NumberFormat('#,###', 'fr_FR');

DateTime _samedi(int annee, int semaine) {
  final jan1 = DateTime(annee, 1, 1);
  return DateTime(annee, 1, 1 + (DateTime.saturday - jan1.weekday + 7) % 7 + (semaine - 1) * 7);
}

({int annee, int semaine}) _semaineDe(DateTime jour) {
  final jours = DateTime(jour.year, jour.month, jour.day).difference(_samedi(jour.year, 1)).inDays;
  return (annee: jour.year, semaine: jours < 0 ? 1 : (jours ~/ 7 + 1).clamp(1, kTotalSemaines));
}

String _dateLongue(int annee, int semaine) =>
    'Samedi ${DateFormat('d MMMM yyyy', 'fr_FR').format(_samedi(annee, semaine))}';

List<Map<String, dynamic>> _liste(Map<String, dynamic> point, String cle) =>
    ((point[cle] as List?) ?? const []).cast<Map<String, dynamic>>();

/// Ce que l'argent du samedi a payé : la semaine du jour d'abord, puis les retards, puis l'avance.
String detailCotisant(Map<String, dynamic> c, int annee, int semaine) {
  final semaines = _liste(c, 'semaines');
  if (semaines.isEmpty) {
    final le = c['paye_le'] as String?;
    if (le == null) return 'Semaine $semaine payée';
    final avance = DateFormat('dd/MM/yyyy').parse(le).isBefore(_samedi(annee, semaine));
    return avance ? 'Payé d\'avance le $le' : 'Payé plus tard, le $le';
  }
  return 'A payé ${[
    for (final s in semaines)
      s['num_semaine'] == semaine
          ? '${c['statut'] == 'partiel' ? 'une partie de ' : ''}la semaine $semaine'
          : 'la semaine ${s['num_semaine']} (${(s['num_semaine'] as int) < semaine ? 'retard' : 'avance'})',
  ].join(' · ')}';
}

/// Total des sanctions du samedi et part déjà payée (les annulées et mises de côté ne comptent pas).
String totalSanctions(Map<String, dynamic> point, String devise) {
  final payees = _liste(point, 'sanctionnes')
      .where((s) => s['etat'] == null && s['statut'] == 'paye')
      .fold<int>(0, (t, s) => t + (s['montant'] as int? ?? 0));
  final total = '${_fmt.format(point['total_sanctions'] ?? 0)} $devise';
  return payees > 0 ? '$total, dont ${_fmt.format(payees)} $devise payés' : total;
}

String _motif(Map<String, dynamic> s) {
  final m = '${s['motif'] ?? ''}'.replaceAll('_', ' ');
  return m.isEmpty ? m : m[0].toUpperCase() + m.substring(1);
}

enum _Liste { cotisants, sanctionnes, absents }

/// Point d'un samedi : qui a cotisé, qui a été sanctionné, qui manque.
class PointSamediPage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(int annee, int semaine)? charger;
  final DateTime? aujourdhui;
  const PointSamediPage({super.key, this.charger, this.aujourdhui});

  @override
  State<PointSamediPage> createState() => _PointSamediPageState();
}

class _PointSamediPageState extends State<PointSamediPage> {
  late final _courante = _semaineDe(widget.aujourdhui ?? DateTime.now());
  late var _choisie = _courante;
  Map<String, dynamic>? _point;
  String? _erreur;
  _Liste _onglet = _Liste.cotisants;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final demandee = _choisie;
    setState(() {
      _point = null;
      _erreur = null;
    });
    Map<String, dynamic>? point;
    String? erreur;
    try {
      point = await (widget.charger ?? ApiService().getPointSamedi)(demandee.annee, demandee.semaine);
    } on ApiException catch (e) {
      erreur = e.message;
    } catch (_) {
      erreur = 'Impossible de joindre le serveur.';
    }
    // Une réponse lente ne doit pas remplacer celle du samedi choisi depuis.
    if (!mounted || demandee != _choisie) return;
    setState(() {
      _point = point;
      _erreur = erreur;
    });
  }

  void _deplacer(int pas) {
    final s = _choisie.semaine + pas;
    _choisie = s < 1
        ? (annee: _choisie.annee - 1, semaine: kTotalSemaines)
        : s > kTotalSemaines
            ? (annee: _choisie.annee + 1, semaine: 1)
            : (annee: _choisie.annee, semaine: s);
    _charger();
  }

  Future<void> _exporter() async {
    try {
      await Printing.sharePdf(
          bytes: await pdfPointSamedi(_point!),
          filename: 'point-samedi-${DateFormat('dd-MM-yyyy').format(_samedi(_choisie.annee, _choisie.semaine))}.pdf');
    } catch (_) {
      if (mounted) showAppSnack(context, 'Export impossible.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = _point;
    return Scaffold(
      appBar: AppTopBar(
        title: 'Point du samedi',
        subtitle: 'Cotisations et sanctions',
        actions: [
          if (point != null)
            AppBarAction(icon: Icons.picture_as_pdf_outlined, tooltip: 'Exporter en PDF', onPressed: _exporter),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverToBoxAdapter(child: _choixSamedi()),
            ),
            if (_erreur != null)
              SliverToBoxAdapter(
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Chargement impossible',
                  message: _erreur,
                  actionLabel: 'Réessayer',
                  onAction: _charger,
                ),
              )
            else if (point == null)
              const SliverToBoxAdapter(
                child: Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator())),
              )
            else
              ..._contenu(point),
          ],
        ),
      ),
    );
  }

  Widget _choixSamedi() => Row(children: [
        IconButton(
          tooltip: 'Samedi précédent',
          onPressed: _choisie == (annee: 2026, semaine: 1) ? null : () => _deplacer(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Column(children: [
            Text(_dateLongue(_choisie.annee, _choisie.semaine),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            Text('Semaine ${_choisie.semaine}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
        ),
        IconButton(
          tooltip: 'Samedi suivant',
          onPressed: _choisie == _courante ? null : () => _deplacer(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]);

  List<Widget> _contenu(Map<String, dynamic> point) {
    final cotisants = _liste(point, 'cotisants');
    final sanctionnes = _liste(point, 'sanctionnes');
    final absents = _liste(point, 'non_cotisants');
    final calculees = point['sanctions_calculees'] == true;

    final (lignes, vide, message) = switch (_onglet) {
      _Liste.cotisants => ([for (final c in cotisants) _cotisant(c)], 'Aucune cotisation', null),
      _Liste.sanctionnes => (
          [for (final s in sanctionnes) _sanction(s)],
          calculees ? 'Aucune sanction' : 'Sanctions pas encore calculées',
          calculees ? null : 'Elles tombent le dimanche à 8 h.',
        ),
      _Liste.absents => ([for (final a in absents) _absent(a)], 'Tout le monde a cotisé', null),
    };

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        sliver: SliverToBoxAdapter(
          child: HeroCard(
            label: 'Total encaissé',
            value: '${_fmt.format(point['total_cotise'] ?? 0)} F',
            caption: calculees
                ? 'Sanctions : ${totalSanctions(point, 'F')}'
                : 'Sanctions calculées le dimanche à 8 h',
            icon: Icons.event_available_rounded,
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(children: [
            for (final (onglet, libelle) in [
              (_Liste.cotisants, 'Ont cotisé  ${cotisants.length}'),
              (_Liste.sanctionnes, 'Sanctionnés  ${sanctionnes.length}'),
              (_Liste.absents, 'Pas cotisé  ${absents.length}'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(libelle),
                  selected: _onglet == onglet,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _onglet = onglet),
                ),
              ),
          ]),
        ),
      ),
      if (lignes.isEmpty)
        SliverToBoxAdapter(child: EmptyState(icon: Icons.inbox_outlined, title: vide, message: message))
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: SliverList.separated(
            itemCount: lignes.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) => lignes[i],
          ),
        ),
    ];
  }

  Widget _cotisant(Map<String, dynamic> c) => _ligne(
        c,
        detailCotisant(c, _choisie.annee, _choisie.semaine),
        (c['montant'] as int? ?? 0) > 0 ? '${_fmt.format(c['montant'])} F' : null,
        switch (c['statut']) {
          'paye' => const StatusPill(label: 'Payé', color: AppColors.success),
          'partiel' => const StatusPill(label: 'Partiel', color: AppColors.warning),
          _ => StatusPill(label: 'S${_choisie.semaine} à payer', color: AppColors.danger),
        },
      );

  Widget _sanction(Map<String, dynamic> s) => _ligne(
        s,
        _motif(s),
        '${_fmt.format(s['montant'] ?? 0)} F',
        StatusPill(
            label: libelleSanction(s),
            color: s['statut'] == 'paye'
                ? AppColors.success
                : sanctionComptee(s) ? AppColors.warning : AppColors.textMuted),
      );

  Widget _absent(Map<String, dynamic> a) => _ligne(
        a,
        a['frequence'] == 'mensuel' ? 'Paie au mois' : a['frequence'] == 'journalier' ? 'Paie au jour' : 'Reste à payer',
        '${_fmt.format(a['reste'] ?? 0)} F',
        null,
      );

  Widget _ligne(Map<String, dynamic> m, String detail, String? montant, Widget? pastille) => AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        child: Row(children: [
          InitialsAvatar(name: '${m['nom'] ?? ''}', size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text('${m['nom'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
                ),
                Text('  #${m['num_registre']}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ]),
              const SizedBox(height: 2),
              Text(detail, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (montant != null)
              Text(montant, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            if (montant != null && pastille != null) const SizedBox(height: 4),
            if (pastille != null) pastille,
          ]),
        ]),
      );
}

/// PDF du point : totaux, puis les trois listes.
Future<Uint8List> pdfPointSamedi(Map<String, dynamic> point) async {
  final semaine = point['semaine'] as int;
  final cotisants = _liste(point, 'cotisants');
  final sanctionnes = _liste(point, 'sanctionnes');
  final absents = _liste(point, 'non_cotisants');
  final calculees = point['sanctions_calculees'] == true;

  List<pw.Widget> section(String titre, String vide, List<String> entetes, List<List<String>> lignes) => [
        pw.SizedBox(height: 16),
        pw.Text('$titre (${lignes.length})', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        if (lignes.isEmpty)
          pw.Text(vide, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700))
        else
          pw.TableHelper.fromTextArray(
            headers: entetes,
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF12305A)),
            cellStyle: const pw.TextStyle(fontSize: 9),
            columnWidths: {
              0: const pw.FixedColumnWidth(34),
              1: const pw.FlexColumnWidth(3),
              2: const pw.FlexColumnWidth(4),
              3: const pw.FixedColumnWidth(80),
            },
            cellAlignments: {3: pw.Alignment.centerRight},
            data: lignes,
          ),
      ];

  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    maxPages: 100,
    footer: (ctx) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ),
    build: (_) => [
      pw.Text('POINT DU SAMEDI', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      pw.Text('${_dateLongue(point['annee'] as int, semaine)} · Semaine $semaine',
          style: const pw.TextStyle(fontSize: 11)),
      pw.SizedBox(height: 10),
      pw.Text(
          'Total encaissé : ${_fmt.format(point['total_cotise'] ?? 0)} CFA     '
          '${calculees ? 'Total sanctions : ${totalSanctions(point, 'CFA')}' : 'Sanctions pas encore calculées'}',
          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      ...section('ONT COTISÉ', 'Aucune cotisation.', ['N°', 'Membre', 'Détail', 'Montant'], [
        for (final c in cotisants)
          ['${c['num_registre']}', '${c['nom']}', detailCotisant(c, point['annee'] as int, semaine), '${_fmt.format(c['montant'] ?? 0)} CFA'],
      ]),
      ...section('SANCTIONNÉS', calculees ? 'Aucune sanction.' : 'Les sanctions tombent le dimanche à 8 h.',
          ['N°', 'Membre', 'Motif', 'Montant'], [
        for (final s in sanctionnes)
          ['${s['num_registre']}', '${s['nom']}', '${_motif(s)} · ${libelleSanction(s)}', '${_fmt.format(s['montant'] ?? 0)} CFA'],
      ]),
      ...section('N\'ONT PAS COTISÉ', 'Tout le monde a cotisé.', ['N°', 'Membre', 'Détail', 'Reste à payer'], [
        for (final a in absents)
          [
            '${a['num_registre']}', '${a['nom']}',
            a['frequence'] == 'mensuel' ? 'Paie au mois' : a['frequence'] == 'journalier' ? 'Paie au jour' : 'Paie à la semaine',
            '${_fmt.format(a['reste'] ?? 0)} CFA',
          ],
      ]),
      pw.SizedBox(height: 12),
      pw.Text('Édité le ${DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
    ],
  ));
  return doc.save();
}

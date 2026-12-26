import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'MembresPage.dart';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Cotisé, moins le prélèvement (qui revient au tontinier), face aux distributions reçues,
/// pour une tontine annuelle : chaque cycle se règle à part.
class Solde {
  final int cotise, preleve, recu;
  final int? annee;
  const Solde({required this.cotise, this.preleve = 0, required this.recu, this.annee});

  factory Solde.fromJson(Map j) {
    // Le serveur donne le solde de l'année dans « solde » ; les anciennes réponses n'ont que les cumuls.
    if (j['solde'] case final Map c) {
      return Solde(
        cotise: (c['cotise'] as num?)?.toInt() ?? 0,
        preleve: (c['preleve'] as num?)?.toInt() ?? 0,
        recu: (c['recu'] as num?)?.toInt() ?? 0,
        annee: (c['annee'] as num?)?.toInt(),
      );
    }
    return Solde(
      cotise: (j['total_cotise_cfa'] as num?)?.toInt() ?? 0,
      preleve: (j['total_preleve'] as num?)?.toInt() ?? 0,
      recu: (j['total_distributions_recues'] as num?)?.toInt() ?? 0,
    );
  }

  /// Ce qui revient au membre avant distributions.
  int get aLui => cotise - preleve;
  int get net => aLui - recu;
  int get ecart => net.abs();
  bool get doitALaTontine => net < 0;
  bool get equilibre => net == 0;

  /// Part de ce qui lui revient déjà reçue, plafonnée à 1 pour la jauge.
  double get partRecue => aLui <= 0 ? (recu > 0 ? 1 : 0) : (recu / aLui).clamp(0.0, 1.0);

  Solde apres(int distribution) => Solde(cotise: cotise, preleve: preleve, recu: recu + distribution, annee: annee);
}

String libelleSolde(Solde s) => s.equilibre
    ? 'Solde équilibré'
    : s.doitALaTontine
        ? 'Doit ${_fmt.format(s.ecart)} F à la tontine'
        : 'La tontine lui doit ${_fmt.format(s.ecart)} F';

/// Alerte quand la distribution fait passer le membre en dette envers la tontine.
String? alerteDistribution(Solde s, int montant, String nom) {
  final apres = s.apres(montant);
  if (!apres.doitALaTontine) return null;
  return 'Après cette distribution, $nom devra ${_fmt.format(apres.ecart)} F à la tontine.';
}

Color couleurSolde(Solde s) =>
    s.equilibre ? AppColors.textMuted : (s.doitALaTontine ? AppColors.danger : AppColors.success);

/// Carte « Solde » : montant dû mis en avant, jauge reçu / cotisé, puis les deux chiffres.
class CarteSolde extends StatelessWidget {
  final Solde solde;
  final String? alerte;
  const CarteSolde({super.key, required this.solde, this.alerte});

  @override
  Widget build(BuildContext context) {
    final couleur = couleurSolde(solde);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: couleur.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(11)),
            child: Icon(
                solde.doitALaTontine ? Icons.south_west_rounded : Icons.north_east_rounded,
                size: 18,
                color: couleur),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(solde.annee != null ? 'SOLDE TONTINE ${solde.annee}' : 'SOLDE DISTRIBUTIONS',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: AppColors.textMuted)),
          ),
        ]),
        const SizedBox(height: 12),
        Text(libelleSolde(solde),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: couleur, letterSpacing: -0.3)),
        const SizedBox(height: 12),
        _Jauge(part: solde.partRecue, couleur: solde.doitALaTontine ? AppColors.danger : AppColors.navy),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _Chiffre(libelle: 'Cotisé', valeur: solde.cotise, couleur: AppColors.navy)),
          Container(width: 1, height: 30, color: AppColors.border),
          Expanded(child: _Chiffre(libelle: 'Prélevé', valeur: solde.preleve, couleur: AppColors.textMuted, aDroite: true)),
          Container(width: 1, height: 30, color: AppColors.border),
          Expanded(child: _Chiffre(libelle: 'Reçu', valeur: solde.recu, couleur: AppColors.gold, aDroite: true)),
        ]),
        if (alerte != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(alerte!,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.danger)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Jauge extends StatelessWidget {
  final double part;
  final Color couleur;
  const _Jauge({required this.part, required this.couleur});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: SizedBox(
          height: 8,
          child: Stack(children: [
            Container(color: AppColors.background),
            FractionallySizedBox(
              widthFactor: part,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [couleur.withValues(alpha: 0.75), couleur]),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ]),
        ),
      );
}

class _Chiffre extends StatelessWidget {
  final String libelle;
  final int valeur;
  final Color couleur;
  final bool aDroite;
  const _Chiffre({required this.libelle, required this.valeur, required this.couleur, this.aDroite = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(left: aDroite ? 14 : 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: couleur, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(libelle, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ]),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text('${_fmt.format(valeur)} F',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
          ),
        ]),
      );
}

enum FiltreSolde { tous, doivent, aRendre }

/// Tous les membres actifs : qui doit à la tontine, à qui la tontine doit, avec export PDF.
class SoldesPage extends StatefulWidget {
  /// Remplaçable dans les tests ; par défaut, l'API.
  final Future<Map<String, dynamic>> Function(int annee)? charger;
  const SoldesPage({super.key, this.charger});

  @override
  State<SoldesPage> createState() => _SoldesPageState();
}

class _SoldesPageState extends State<SoldesPage> {
  int _annee = DateTime.now().year;
  late Future<Map<String, dynamic>> _donnees = _charger();
  FiltreSolde _filtre = FiltreSolde.tous;
  String _recherche = '';

  Future<Map<String, dynamic>> _charger() =>
      (widget.charger ?? (a) => ApiService().getSoldes(annee: a))(_annee);

  void _changerAnnee(int annee) => setState(() {
        _annee = annee;
        _donnees = _charger();
      });

  List<Map<String, dynamic>> _visibles(List<Map<String, dynamic>> membres) {
    final q = _recherche.trim().toLowerCase();
    return membres.where((m) {
      final s = Solde.fromJson(m);
      if (_filtre == FiltreSolde.doivent && !s.doitALaTontine) return false;
      if (_filtre == FiltreSolde.aRendre && (s.doitALaTontine || s.equilibre)) return false;
      return q.isEmpty || (m['nom'] ?? '').toString().toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _exporter(List<Map<String, dynamic>> membres) async {
    try {
      final octets = await pdfSoldes(membres, annee: _annee);
      await Printing.sharePdf(
          bytes: octets, filename: 'soldes-${DateFormat('dd-MM-yyyy').format(DateTime.now())}.pdf');
    } catch (e) {
      if (mounted) showAppSnack(context, 'Export impossible : $e', error: true);
    }
  }

  void _ouvrirMembre(Map<String, dynamic> m) {
    final membre = TontineStore().membres.where((x) => x.id == m['id']).firstOrNull;
    if (membre == null) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => MembreProfilPage(membre: membre)));
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: FutureBuilder<Map<String, dynamic>>(
            future: _donnees,
            builder: (context, snap) {
              if (snap.hasError) {
                return Column(children: [
                  _Bandeau(enChargement: false, annee: _annee, onAnnee: _changerAnnee),
                  Expanded(
                    child: EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Soldes indisponibles',
                      message: 'Vérifiez la connexion puis réessayez.',
                      actionLabel: 'Réessayer',
                      onAction: () => setState(() => _donnees = _charger()),
                    ),
                  ),
                ]);
              }
              final data = snap.data;
              final membres = ((data?['membres'] as List?) ?? const []).cast<Map<String, dynamic>>();
              final visibles = _visibles(membres);
              return RefreshIndicator(
                onRefresh: () async {
                  setState(() => _donnees = _charger());
                  await _donnees;
                },
                child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                  _Bandeau(
                    enChargement: data == null,
                    duTontine: (data?['total_du_vers_tontine'] as num?)?.toInt() ?? 0,
                    duMembres: (data?['total_credit_vers_mbr'] as num?)?.toInt() ?? 0,
                    nbDebiteurs: membres.where((m) => Solde.fromJson(m).doitALaTontine).length,
                    onExporter: data == null ? null : () => _exporter(membres),
                    annee: _annee,
                    onAnnee: _changerAnnee,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final (f, libelle) in [
                            (FiltreSolde.tous, 'Tous'),
                            (FiltreSolde.doivent, 'Doivent à la tontine'),
                            (FiltreSolde.aRendre, 'La tontine leur doit'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(libelle),
                                selected: _filtre == f,
                                onSelected: (_) => setState(() => _filtre = f),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      AppSearchField(hint: 'Rechercher un membre', onChanged: (v) => setState(() => _recherche = v)),
                      const SizedBox(height: 14),
                      if (data == null)
                        const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: Center(child: CircularProgressIndicator(color: AppColors.navy)),
                        )
                      else if (visibles.isEmpty)
                        const EmptyState(
                            icon: Icons.inbox_outlined, title: 'Aucun membre', message: 'Modifiez le filtre ou la recherche.')
                      else
                        for (final m in visibles)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _LigneSolde(m, onTap: () => _ouvrirMembre(m)),
                          ),
                    ]),
                  ),
                ]),
              );
            },
          ),
        ),
      );
}

class _Bandeau extends StatelessWidget {
  final bool enChargement;
  final int duTontine, duMembres, nbDebiteurs, annee;
  final VoidCallback? onExporter;
  final ValueChanged<int> onAnnee;
  const _Bandeau({
    required this.enChargement,
    required this.annee,
    required this.onAnnee,
    this.duTontine = 0,
    this.duMembres = 0,
    this.nbDebiteurs = 0,
    this.onExporter,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 8, 16, 22),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
          ),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const AppBackButton(),
            const SizedBox(width: 6),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Soldes', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                Text('Cotisé, moins le prélèvement, face aux distributions',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5)),
              ]),
            ),
            AppBarAction(icon: Icons.picture_as_pdf_rounded, tooltip: 'Exporter en PDF', onPressed: onExporter),
          ]),
          const SizedBox(height: 14),
          // Chaque tontine annuelle se règle à part : on choisit l'année.
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                tooltip: 'Année précédente',
                onPressed: () => onAnnee(annee - 1),
                icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
              ),
              Text('Tontine $annee',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
              IconButton(
                tooltip: 'Année suivante',
                onPressed: annee >= DateTime.now().year ? null : () => onAnnee(annee + 1),
                icon: Icon(Icons.chevron_right_rounded,
                    color: annee >= DateTime.now().year ? Colors.white24 : Colors.white),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.only(left: 16), child: Row(children: [
            Expanded(
              child: _Verre(
                libelle: 'Dû à la tontine',
                valeur: enChargement ? '…' : '${_fmt.format(duTontine)} F',
                legende: enChargement ? '' : '$nbDebiteurs membre${nbDebiteurs > 1 ? 's' : ''}',
                accent: const Color(0xFFFF8A80),
                icone: Icons.south_west_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Verre(
                libelle: 'Dû aux membres',
                valeur: enChargement ? '…' : '${_fmt.format(duMembres)} F',
                legende: 'à rendre en fin de cycle',
                accent: const Color(0xFF7BE0A8),
                icone: Icons.north_east_rounded,
              ),
            ),
          ])),
        ]),
      );
}

class _Verre extends StatelessWidget {
  final String libelle, valeur, legende;
  final Color accent;
  final IconData icone;
  const _Verre({required this.libelle, required this.valeur, required this.legende, required this.accent, required this.icone});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icone, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(libelle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
            ),
          ]),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valeur, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 2),
          Text(legende,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 11.5)),
        ]),
      );
}

class _LigneSolde extends StatelessWidget {
  final Map<String, dynamic> m;
  final VoidCallback onTap;
  const _LigneSolde(this.m, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = Solde.fromJson(m);
    final couleur = couleurSolde(s);
    final nom = (m['nom'] ?? '').toString();
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(children: [
        InitialsAvatar(name: nom, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
            const SizedBox(height: 2),
            Text('Cotisé ${_fmt.format(s.cotise)} · Prélevé ${_fmt.format(s.preleve)} · Reçu ${_fmt.format(s.recu)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 8),
            _Jauge(part: s.partRecue, couleur: s.doitALaTontine ? AppColors.danger : AppColors.navy),
          ]),
        ),
        const SizedBox(width: 14),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(s.equilibre ? '0 F' : '${s.doitALaTontine ? '−' : '+'}${_fmt.format(s.ecart)} F',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: couleur)),
          const SizedBox(height: 2),
          Text(s.equilibre ? 'équilibré' : (s.doitALaTontine ? 'doit' : 'à rendre'),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: couleur)),
        ]),
      ]),
    );
  }
}

/// Ligne « solde » de la fiche PDF d'un membre.
String texteSoldePdf(Solde s) =>
    '${s.annee != null ? 'Solde tontine ${s.annee}' : 'Solde distributions'} : cotisé ${_fmt.format(s.cotise)} CFA, prélevé ${_fmt.format(s.preleve)} CFA, '
    'reçu ${_fmt.format(s.recu)} CFA. ${libelleSolde(s).replaceAll(' F', ' CFA')}.';

/// PDF de tous les soldes : totaux puis tableau, débiteurs en premier.
Future<Uint8List> pdfSoldes(List<Map<String, dynamic>> membres, {int? annee}) async {
  final doc = pw.Document();
  final soldes = [for (final m in membres) (m: m, s: Solde.fromJson(m))]
    ..sort((a, b) => a.s.net.compareTo(b.s.net));
  final duTontine = soldes.where((x) => x.s.doitALaTontine).fold(0, (t, x) => t + x.s.ecart);
  final duMembres = soldes.where((x) => !x.s.doitALaTontine).fold(0, (t, x) => t + x.s.ecart);
  pw.Widget total(String libelle, int valeur, PdfColor couleur) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(libelle, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
            pw.SizedBox(height: 4),
            pw.Text('${_fmt.format(valeur)} CFA',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: couleur)),
          ]),
        ),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => [
      pw.Text(annee != null ? 'SOLDES DES MEMBRES · TONTINE $annee' : 'SOLDES DES MEMBRES', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
      pw.Text('Cotisé, moins le prélèvement, face aux distributions reçues · ${DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      pw.SizedBox(height: 14),
      pw.Row(children: [
        total('Dû à la tontine', duTontine, PdfColors.red800),
        pw.SizedBox(width: 10),
        total('Dû aux membres', duMembres, PdfColors.green800),
      ]),
      pw.SizedBox(height: 14),
      pw.TableHelper.fromTextArray(
        headers: ['N°', 'Membre', 'Cotisé', 'Prélevé', 'Reçu', 'Solde'],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF12305A)),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignments: {
          2: pw.Alignment.centerRight,
          3: pw.Alignment.centerRight,
          4: pw.Alignment.centerRight,
          5: pw.Alignment.centerRight,
        },
        data: [
          for (final x in soldes)
            [
              '${x.m['num_registre'] ?? ''}',
              '${x.m['nom'] ?? ''}',
              _fmt.format(x.s.cotise),
              _fmt.format(x.s.preleve),
              _fmt.format(x.s.recu),
              x.s.equilibre
                  ? 'équilibré'
                  : x.s.doitALaTontine
                      ? 'doit ${_fmt.format(x.s.ecart)}'
                      : 'à rendre ${_fmt.format(x.s.ecart)}',
            ],
        ],
      ),
    ],
  ));
  return doc.save();
}

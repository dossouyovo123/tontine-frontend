import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../Core/Tontine_store.dart';
import 'RecuDistribution.dart';
import 'Soldes.dart';
import '../Core/app_theme.dart';
import 'FormulaireMembrePage.dart';
import '../Core/ui_kit.dart';
import 'choix_membre.dart';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Annuaire des membres : liste, recherche, création et actions.
class MembresPage extends StatefulWidget {
  /// Registre d'une année passée ; injectable pour les tests.
  final Future<List<Membre>> Function(int annee)? chargerRegistre;
  final DateTime? aujourdhui;
  const MembresPage({super.key, this.chargerRegistre, this.aujourdhui});
  @override
  State<MembresPage> createState() => _MembresPageState();
}

class _MembresPageState extends State<MembresPage> {
  String _searchQuery = '';
  String _filterType  = 'Tous';
  // Chaque année a son registre : on ouvre sur celui de l'année, les précédents restent consultables.
  late final DateTime _maintenant = widget.aujourdhui ?? DateTime.now();
  late final int _anneeCourante = anneeRegistre(_maintenant);
  // Après la semaine 52, les inscriptions vont déjà au registre suivant, mais jusqu'au 31 décembre
  // la tontine en cours reste celle de l'année : on ouvre sur son registre.
  late int _annee = _maintenant.year < _anneeCourante ? _maintenant.year : _anneeCourante;
  List<Membre>? _registrePasse;
  String? _erreurRegistre;

  bool get _passe => _annee != _anneeCourante;

  List<Membre> get _base => _passe
      ? (_registrePasse ?? const [])
      : TontineStore().membres.where((m) => m.anneeRegistre == null || m.anneeRegistre == _anneeCourante).toList();

  Future<List<Membre>> _chargerRegistreApi(int annee) async {
    final res = await ApiService().getMembres(annee: annee);
    return [for (final j in (res['data'] as List? ?? [])) Membre.fromJson(j as Map<String, dynamic>)];
  }

  Future<void> _changerAnnee(int annee) async {
    setState(() {
      _annee = annee;
      _registrePasse = null;
      _erreurRegistre = null;
    });
    if (annee == _anneeCourante) return;
    try {
      final liste = await (widget.chargerRegistre ?? _chargerRegistreApi)(annee);
      if (mounted && _annee == annee) setState(() => _registrePasse = liste);
    } on ApiException catch (e) {
      if (mounted) setState(() => _erreurRegistre = e.message);
    } catch (_) {
      if (mounted) setState(() => _erreurRegistre = 'Impossible de joindre le serveur.');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_passe) _changerAnnee(_annee);
      if (TontineStore().membres.isEmpty) TontineStore().chargerMembres();
      if (TontineStore().tontines.isEmpty) TontineStore().chargerTontines();
    });
  }


  List<Membre> get _filtered {
    return _base.where((m) {
      final matchSearch = correspondRecherche(m.nom, m.numRegistre, _searchQuery);
      bool matchStatut = true;
      if (_filterType == 'Actifs')     matchStatut = m.isActive  && !m.aAbandonne;
      if (_filterType == 'Inactifs')   matchStatut = !m.isActive && !m.aAbandonne;
      if (_filterType == 'Abandonnés') matchStatut = m.aAbandonne;
      return matchSearch && matchStatut;
    }).toList();
  }

  Future<void> _abandonner(Membre membre) async {
    final perd = membre.perdArgentSiAbandon;
    final tone = perd ? AppColors.danger : AppColors.success;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const IconBadge(icon: Icons.logout_rounded, color: AppColors.danger, size: 52),
        title: const Text('Confirmer l\'abandon ?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${membre.nom} souhaite quitter la tontine.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
          const SizedBox(height: 16),
          AppCard(
            color: tone.withValues(alpha: 0.06),
            borderColor: tone.withValues(alpha: 0.25),
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('TOTAL COTISÉ',
                  style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              Text('${_fmt.format(membre.totalCotiseCfa)} CFA',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 8),
              Text(
                perd
                    ? 'Moins de ${_fmt.format(kSeuilAbandonnement)} CFA : perd son argent.'
                    : 'Seuil de ${_fmt.format(kSeuilAbandonnement)} CFA atteint : peut récupérer son dû.',
                style: TextStyle(color: tone, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ]),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res     = await ApiService().abandonnerMembre(membre.id);
      final updated = Membre.fromJson(res['membre'] ?? res);
      TontineStore().mettreAJourMembre(updated);
      if (mounted) showAppSnack(context, '${membre.nom} marqué abandonné.');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _supprimer(Membre membre) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        icon: const IconBadge(icon: Icons.delete_outline_rounded, color: AppColors.danger, size: 52),
        title: Text('Supprimer ${membre.nom} ?'),
        content: const Text(
            'Le membre est retiré définitivement. Son nom restera visible dans '
            'l\'historique des sanctions et distributions.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().supprimerMembre(membre.id);
      TontineStore().supprimerMembre(membre.id);
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _showForm([Membre? membre]) async {
    final enregistre = await Navigator.push<Membre>(
        context, MaterialPageRoute(builder: (_) => FormulaireMembrePage(membre: membre)));
    if (enregistre == null || !mounted) return;
    showAppSnack(
        context,
        membre == null
            ? 'Membre #${enregistre.numRegistre} inscrit · ${enregistre.tontineLabel}'
            : 'Membre mis à jour');
  }

  Future<void> _toggleActif(Membre membre) async {
    try {
      if (membre.isActive) {
        await ApiService().modifierMembre(membre.id, {'is_active': false});
        membre.isActive = false;
      } else {
        await ApiService().reactiver(membre.id);
        membre.isActive = true;
      }
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      TontineStore().notifyListeners();
    } catch (_) {}
  }

  void _showActions(Membre membre) {
    void go(VoidCallback action) {
      Navigator.pop(context);
      action();
    }

    showFormSheet<void>(
      context: context,
      title: membre.nom,
      subtitle: '#${membre.numRegistre} · ${membre.profession}'
          '${membre.tontine != null ? ' · ${membre.tontineLabel}' : ''}',
      builder: (_) => TileGroup(children: [
        ActionTile(
          icon: Icons.badge_outlined,
          title: 'Voir la fiche complète',
          subtitle: 'Historique, distributions, sanctions, export PDF',
          onTap: () => go(() => Navigator.push(
              context, MaterialPageRoute(builder: (_) => MembreProfilPage(membre: membre)))),
        ),
        if (ApiService().estPrincipal) ...[
          ActionTile(
            icon: Icons.edit_outlined,
            title: 'Modifier',
            subtitle: 'Identité, contact, tontine',
            trailing: const SizedBox(),
            onTap: () => go(() => _showForm(membre)),
          ),
          if (!membre.aAbandonne)
            ActionTile(
              icon: membre.isActive ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
              title: membre.isActive ? 'Désactiver' : 'Réactiver',
              color: membre.isActive ? AppColors.warning : AppColors.success,
              trailing: const SizedBox(),
              onTap: () => go(() => _toggleActif(membre)),
            ),
          if (!membre.aAbandonne)
            ActionTile(
              icon: Icons.logout_rounded,
              title: 'Marquer comme abandonné',
              color: AppColors.danger,
              trailing: const SizedBox(),
              onTap: () => go(() => _abandonner(membre)),
            ),
          ActionTile(
            icon: Icons.delete_outline_rounded,
            title: 'Supprimer définitivement',
            color: AppColors.danger,
            trailing: const SizedBox(),
            onTap: () => go(() => _supprimer(membre)),
          ),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TontineStore(),
      builder: (context, _) {
        final store       = TontineStore();
        final base        = _base;
        final nbActifs    = base.where((m) => m.isActive && !m.aAbandonne).length;
        final nbInactifs  = base.where((m) => !m.isActive && !m.aAbandonne).length;
        final nbAbandons  = base.where((m) => m.aAbandonne).length;
        final totalCotise = base.fold(0, (s, m) => s + m.totalCotiseCfa);
        final filtered    = _filtered;
        final counts = {
          'Tous': base.length,
          'Actifs': nbActifs,
          'Inactifs': nbInactifs,
          'Abandonnés': nbAbandons,
        };

        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            appBar: AppTopBar(
              title: 'Membres',
              subtitle: 'Registre $_annee · ${base.length} inscrits · $nbActifs actifs',
              showBack: false,
              actions: [
                AppBarAction(
                    icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: store.chargerMembres),
              ],
            ),
            // Masqué pendant la saisie : il couvrirait les résultats au-dessus du clavier.
            floatingActionButton: MediaQuery.of(context).viewInsets.bottom > 0 ? null : FloatingActionButton(
              onPressed: () => _showForm(),
              tooltip: 'Nouveau membre',
              child: const Icon(Icons.person_add_alt_1_rounded),
            ),
            body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Bandeau, recherche et filtres fixés en haut : seule la liste défile dessous.
              // Pendant une recherche, le bandeau laisse sa place aux résultats.
              if (_searchQuery.trim().isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: HeroCard(
                    label: 'Total cotisé',
                    value: '${_fmt.format(totalCotise)} CFA',
                    icon: Icons.account_balance_outlined,
                    footer: Row(children: [
                      _HeroStat(value: '$nbActifs', label: 'Actifs'),
                      _HeroStat(value: '$nbInactifs', label: 'Inactifs'),
                      _HeroStat(value: '$nbAbandons', label: 'Abandons'),
                      _HeroStat(value: '${base.length}', label: 'Total', last: true),
                    ]),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                // La clé garde le champ (texte, clavier) quand le bandeau au-dessus disparaît.
                key: const ValueKey('recherche-membres'),
                child: AppSearchField(
                  hint: 'Nom ou n° de registre',
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    tooltip: 'Registre précédent',
                    onPressed: _annee > 2026 ? () => _changerAnnee(_annee - 1) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text('Registre $_annee',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
                  IconButton(
                    tooltip: 'Registre suivant',
                    onPressed: _passe ? () => _changerAnnee(_annee + 1) : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ]),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Row(
                  children: counts.entries.map((e) {
                    final sel = _filterType == e.key;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${e.key}  ${e.value}'),
                        selected: sel,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filterType = e.key),
                        labelStyle: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: sel ? Colors.white : AppColors.text),
                      ),
                    );
                  }).toList(),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
              onRefresh: store.chargerMembres,
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                ..._liste(store, filtered),
              ]),
            ),
              ),
            ]),
          ),
        );
      },
    );
  }

  List<Widget> _liste(TontineStore store, List<Membre> filtered) {
    if (_passe && _erreurRegistre != null) {
      return [
        const SizedBox(height: 24),
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Chargement impossible',
          message: _erreurRegistre,
          actionLabel: 'Réessayer',
          onAction: () => _changerAnnee(_annee),
        ),
      ];
    }
    if (store.isLoading || (_passe && _registrePasse == null)) {
      return const [
        SizedBox(height: 60),
        Center(child: CircularProgressIndicator()),
      ];
    }
    if (store.errorMsg != null) {
      return [
        const SizedBox(height: 24),
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Chargement impossible',
          message: store.errorMsg,
          actionLabel: 'Réessayer',
          onAction: store.chargerMembres,
        ),
      ];
    }
    if (filtered.isEmpty) {
      return [
        const SizedBox(height: 24),
        EmptyState(
          icon: Icons.person_search_rounded,
          title: 'Aucun membre trouvé',
          message: !_passe && _base.isEmpty
              ? 'Personne n\'est encore inscrit pour $_annee. Pour réinscrire un ancien membre, tapez son nom dans « Nouveau membre ».'
              : 'Modifiez la recherche ou le filtre.',
        ),
      ];
    }
    return [
      SectionLabel('${filtered.length} membre${filtered.length > 1 ? 's' : ''}'),
      for (final m in filtered)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _MembreRow(
            membre: m,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => MembreProfilPage(membre: m))),
            onMore: () => _showActions(m),
          ),
        ),
    ];
  }
}

/// Statut affiché d'un membre, couleur et libellé alignés sur la V2.
({String label, Color color}) _statut(Membre m) {
  if (m.aAbandonne) return (label: 'Abandonné', color: AppColors.danger);
  if (!m.isActive) return (label: 'Inactif', color: AppColors.textMuted);
  return (label: 'Actif', color: AppColors.success);
}

class _HeroStat extends StatelessWidget {
  final String value;
  final String label;
  final bool last;
  const _HeroStat({required this.value, required this.label, this.last = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          decoration: BoxDecoration(
            border: last
                ? null
                : Border(right: BorderSide(color: Colors.white.withValues(alpha: 0.15))),
          ),
          child: Column(children: [
            Text(value,
                style: const TextStyle(
                    color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11)),
          ]),
        ),
      );
}

class _MembreRow extends StatelessWidget {
  final Membre membre;
  final VoidCallback onTap;
  final VoidCallback onMore;
  const _MembreRow({required this.membre, required this.onTap, required this.onMore});

  @override
  Widget build(BuildContext context) {
    final m       = membre;
    final statut  = _statut(m);
    final eteint  = m.aAbandonne || !m.isActive;
    final details = [
      '#${m.numRegistre}',
      if (m.telephone.isNotEmpty) m.telephone,
      if (m.tontine != null) '${_fmt.format(m.montantCotisation)} F/sem',
    ].join(' · ');

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InitialsAvatar(name: m.nom, size: 44, muted: eteint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: eteint ? AppColors.textMuted : AppColors.text)),
              const SizedBox(height: 2),
              Text(details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              const SizedBox(height: 8),
              StatusPill(label: statut.label, color: statut.color),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${_fmt.format(m.totalCotiseCfa)} CFA',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
            const SizedBox(height: 2),
            Text('Inscrit le ${m.dateInscription}',
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ]),
          SizedBox(
            width: 36,
            child: IconButton(
              tooltip: 'Actions',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.more_vert_rounded, color: AppColors.textMuted, size: 20),
              onPressed: onMore,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: m.progressionAnnuelle,
                  minHeight: 4,
                  backgroundColor: AppColors.border,
                  valueColor: AlwaysStoppedAnimation<Color>(
                      m.aAbandonne ? AppColors.danger : (m.isActive ? AppColors.navy : AppColors.textMuted)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${m.semainesCotisees}/$kTotalSemaines sem.',
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
          ]),
        ),
        if (m.aAbandonne && m.perdArgentSiAbandon) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _Notice(
              color: AppColors.danger,
              icon: Icons.error_outline_rounded,
              message: 'Moins de ${_fmt.format(kSeuilAbandonnement)} CFA cotisés : perd son argent',
              dense: true,
            ),
          ),
        ],
      ]),
    );
  }
}

/// Encadré d'information teinté (alerte, rappel de règle).
/// Règlement d'un abandon (à partir du 2 janvier 2027), une ligne par étape du calcul.
int totalDistributions(List<Map<String, dynamic>> lignes) =>
    lignes.fold(0, (s, d) => s + (d['montant'] as int? ?? 0));

int totalSanctionsComptees(List<Map<String, dynamic>> lignes) =>
    lignes.where(sanctionComptee).fold(0, (s, s2) => s + (s2['montant'] as int? ?? 0));

/// Regroupe des lignes datées « jj/mm/aaaa » par année, la plus récente d'abord.
/// Le solde ne vaut que pour une année : le total affiché doit suivre le même découpage.
Map<int, List<Map<String, dynamic>>> grouperParAnnee(
    List<Map<String, dynamic>> lignes, String cleDate) {
  final groupes = <int, List<Map<String, dynamic>>>{};
  for (final l in lignes) {
    final morceaux = (l[cleDate]?.toString() ?? '').split('/');
    final annee = int.tryParse(morceaux.last) ?? 0;
    groupes.putIfAbsent(annee, () => []).add(l);
  }
  final annees = groupes.keys.toList()..sort((a, b) => b.compareTo(a));
  return {for (final a in annees) a: groupes[a]!};
}

/// Les seules lignes de [annee] : le dossier PDF ne reprend pas les tontines passées.
List<Map<String, dynamic>> lignesDeLAnnee(List<Map<String, dynamic>> lignes, String cleDate, int annee) =>
    grouperParAnnee(lignes, cleDate)[annee] ?? const [];

List<String> lignesReglementAbandon(Map r) {
  final f = NumberFormat('#,###', 'fr_FR');
  String cfa(Object? n) => '${f.format(n ?? 0)} CFA';
  return [
    'Cotisé sur le cycle : ${cfa(r['cotise'])}',
    'Prélèvement : ${cfa(r['prelevement'])}',
    'Distributions reçues : ${cfa(r['distributions'])}',
    if (r['perd_tout'] == true)
      'Moins de ${cfa(kSeuilAbandonnement)} cotisés : le membre perd tout (${cfa(r['part_caisse'])} gardés par la caisse)'
    else ...[
      'Reste : ${cfa(r['reste'])}, partagé en trois (règlement, art. 12)',
      'Part de la caisse (1/3) : ${cfa(r['part_caisse'])}',
      'Part rendue au membre (2/3) : ${cfa(r['part_membre'])}, le ${r['a_rendre_le']}',
    ],
  ];
}

String textePrelevementPdf(Map? p) {
  if (p == null) return 'Prélèvement de l\'année : pas encore effectué';
  final montant = NumberFormat('#,###', 'fr_FR').format(p['montant'] ?? 0);
  return 'Prélèvement de l\'année effectué : $montant CFA${p['date'] != null ? ' le ${p['date']}' : ''}';
}

class _PrelevementBadge extends StatelessWidget {
  final Map prelevement;
  const _PrelevementBadge({required this.prelevement});

  @override
  Widget build(BuildContext context) {
    final montant = NumberFormat('#,###', 'fr_FR').format(prelevement['montant'] ?? 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        const Icon(Icons.verified_rounded, color: AppColors.gold, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Prélèvement de l\'année effectué',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$montant F',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.text)),
          if (prelevement['date'] != null)
            Text('le ${prelevement['date']}',
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
        ]),
      ]),
    );
  }
}

class _Notice extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? title;
  final String message;
  final bool dense;
  const _Notice({
    required this.color,
    required this.icon,
    required this.message,
    this.title,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(dense ? 10 : 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: dense ? 16 : 20),
          SizedBox(width: dense ? 8 : 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) ...[
                Text(title!,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
              ],
              Text(message,
                  style: TextStyle(
                      color: title == null ? color : AppColors.text,
                      fontSize: dense ? 12 : 13,
                      fontWeight: title == null ? FontWeight.w600 : FontWeight.w400,
                      height: 1.35)),
            ]),
          ),
        ]),
      );
}

// ============================================================
// PAGE PROFIL COMPLET — Cotisations payées ET impayées + PDF
// ============================================================

class MembreProfilPage extends StatefulWidget {
  final Membre membre;
  final Future<Map<String, dynamic>> Function(int id)? chargerFiche;
  const MembreProfilPage({super.key, required this.membre, this.chargerFiche});
  @override
  State<MembreProfilPage> createState() => _MembreProfilPageState();
}

class _MembreProfilPageState extends State<MembreProfilPage> {
  Map<String, dynamic>? _data;
  bool _isLoading       = true;
  bool _isGeneratingPdf = false;


  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() => _isLoading = true);
    try {
      _data = await (widget.chargerFiche ?? ApiService().getMembre)(widget.membre.id);
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  // ── Accesseurs données API ────────────────────────────────
  List<Map<String, dynamic>> get _toutesLesCotisations =>
      ((_data?['membre']?['cotisations'] ?? _data?['cotisations'])
      as List? ??
          [])
          .cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get _cotisationsPayees =>
      _toutesLesCotisations
          .where((c) => c['statut'] == 'paye' || c['paye'] == true)
          .toList();

  List<Map<String, dynamic>> get _cotisationsImpayes =>
      _toutesLesCotisations
          .where((c) => c['statut'] == 'impaye' || c['paye'] == false)
          .toList();

  List<Map<String, dynamic>> get _distributions =>
      ((_data?['membre']?['distributions'] ?? _data?['distributions'])
      as List? ??
          [])
          .cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> get _sanctions =>
      ((_data?['membre']?['sanctions'] ?? _data?['sanctions'])
      as List? ??
          [])
          .cast<Map<String, dynamic>>();

  // ── Montant propre au membre (depuis son tontine) ─────────
  // Utilise le montant réel du membre ; fallback kMontantHebdo
  int get _montantMembre => widget.membre.montantCotisation;

  int get _totalCotisPaye =>
      _cotisationsPayees.fold(
          0, (s, c) => s + (c['montant'] as int? ?? _montantMembre));

  // ── Génération PDF ────────────────────────────────────────
  Future<File> _genererPDF({String type = 'complet'}) async {
    final membre = widget.membre;
    final doc    = pw.Document();
    final fmt    = NumberFormat('#,###', 'fr_FR');
    final now    = DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now());

    // Même année que les cotisations et le solde (anneeCycle côté serveur).
    final anneeSolde = [DateTime.now().year, membre.anneeRegistre ?? 0].reduce((a, b) => a > b ? a : b);
    final distributions = lignesDeLAnnee(_distributions, 'date_distribution', anneeSolde);
    final sanctions = lignesDeLAnnee(_sanctions, 'date_sanction', anneeSolde);
    final totalDistrib = totalDistributions(distributions);
    // Les images de signature sont servies distribution par distribution.
    final recus = (type == 'complet' || type == 'distributions')
        ? await Future.wait(distributions
            .where((d) => d['signee'] == true && d['id'] is int)
            .map((d) => ApiService()
                .getDistribution(d['id'] as int)
                .then<Map<String, dynamic>?>((r) => r)
                .catchError((_) => null)))
        : <Map<String, dynamic>?>[];
    final nbSemPayees    = _cotisationsPayees.length;
    final nbSemImpayes   = _cotisationsImpayes.length;
    final totalPayeReel  = _totalCotisPaye;

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 12),
        decoration: const pw.BoxDecoration(
            border: pw.Border(
                bottom: pw.BorderSide(color: PdfColors.blue800, width: 2))),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('J-SOLUTION',
                        style: pw.TextStyle(
                            fontSize: 20,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blue800)),
                    pw.Text('Généré le $now',
                        style: const pw.TextStyle(
                            fontSize: 9, color: PdfColors.grey600)),
                  ]),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 12, vertical: 6),
                decoration: pw.BoxDecoration(
                    color: PdfColors.blue800,
                    borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Text(
                  '${type == 'complet' ? 'DOSSIER COMPLET' : type.toUpperCase()} $anneeSolde',
                  style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 11),
                ),
              ),
            ]),
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(
                fontSize: 9, color: PdfColors.grey500)),
      ),
      build: (ctx) => [
        // ─ Fiche identité ──────────────────────────────────
        pw.SizedBox(height: 16),
        pw.Container(
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: PdfColors.blue50,
            borderRadius: pw.BorderRadius.circular(10),
            border: pw.Border.all(color: PdfColors.blue200),
          ),
          child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 60, height: 60,
                  decoration: pw.BoxDecoration(
                      color: PdfColors.blue800,
                      shape: pw.BoxShape.circle),
                  child: pw.Center(
                      child: pw.Text(membre.nom[0],
                          style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 26,
                              fontWeight: pw.FontWeight.bold))),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Row(
                              mainAxisAlignment:
                              pw.MainAxisAlignment.spaceBetween,
                              children: [
                                pw.Text(membre.nom,
                                    style: pw.TextStyle(
                                        fontSize: 18,
                                        fontWeight: pw.FontWeight.bold)),
                                pw.Container(
                                  padding: const pw.EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: pw.BoxDecoration(
                                    color: membre.isActive
                                        ? PdfColors.green100
                                        : PdfColors.red100,
                                    borderRadius:
                                    pw.BorderRadius.circular(6),
                                  ),
                                  child: pw.Text(membre.statutLabel,
                                      style: pw.TextStyle(
                                          fontSize: 10,
                                          fontWeight: pw.FontWeight.bold,
                                          color: membre.isActive
                                              ? PdfColors.green800
                                              : PdfColors.red800)),
                                ),
                              ]),
                          pw.SizedBox(height: 6),
                          _pdfRow('N° Registre', '#${membre.numRegistre}'),
                          _pdfRow('Profession', membre.profession),
                          _pdfRow('Téléphone', membre.telephone),
                          _pdfRow('Adresse', membre.adresse),
                          _pdfRow('Inscription', membre.dateInscription),
                          // ← NOUVEAU : tontine dans la fiche PDF
                          if (membre.tontine != null)
                            _pdfRow('Tontine de ', '${membre.tontineLabel} / semaine'),
                        ])),
              ]),
        ),

        // ─ Résumé financier ────────────────────────────────
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('RÉSUMÉ FINANCIER',
                    style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.grey700)),
                pw.SizedBox(height: 10),
                pw.Row(children: [
                  _pdfBox('$nbSemPayees payées', 'Semaines', PdfColors.teal700),
                  pw.SizedBox(width: 6),
                  _pdfBox('$nbSemImpayes impayées', 'Semaines', PdfColors.red400),
                  pw.SizedBox(width: 6),
                  _pdfBox('${fmt.format(totalPayeReel)} CFA', 'Cotisations versées', PdfColors.blue800),
                  pw.SizedBox(width: 6),
                  _pdfBox('${fmt.format(totalDistrib)} CFA', 'Distributions $anneeSolde', PdfColors.green700),
                ]),
                pw.SizedBox(height: 8),
                pw.Text(textePrelevementPdf(_data?['prelevement'] as Map?),
                    style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.amber900)),
                if (membre.aAbandonne) ...[
                  pw.SizedBox(height: 8),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                        color: PdfColors.red100,
                        borderRadius: pw.BorderRadius.circular(6)),
                    child: pw.Text(
                      _data?['reglement_abandon'] is Map
                          ? ['MEMBRE ABANDONNÉ', ...lignesReglementAbandon(_data!['reglement_abandon'] as Map)].join('\n')
                          : membre.perdArgentSiAbandon
                          ? 'MEMBRE ABANDONNÉ — A cotisé ${fmt.format(membre.totalCotiseCfa)} CFA : PERD SON ARGENT'
                          : 'MEMBRE ABANDONNÉ — Peut récupérer son dû.',
                      style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.red900),
                    ),
                  ),
                ],
              ]),
        ),

        // ─ Cotisations PAYÉES ───────────────────────────────
        if ((type == 'complet' || type == 'cotisations') &&
            _cotisationsPayees.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          // ← CORRECTION : utilise le montant du membre, pas kMontantHebdo
          _pdfSectionTitle(
            'COTISATIONS PAYÉES ($nbSemPayees sem. × ${fmt.format(_montantMembre)} F)',
            PdfColors.teal700,
          ),
          pw.SizedBox(height: 6),
          _pdfTable(
            headers: ['Semaine', 'Date samedi', 'Montant'],
            rows: _cotisationsPayees
                .map((c) => [
              'Sem. ${c['num_semaine'] ?? '—'}',
              c['date_samedi']?.toString() ?? '—',
              '${fmt.format(c['montant'] ?? _montantMembre)} CFA',
            ])
                .toList(),
          ),
          pw.SizedBox(height: 6),
          _pdfTotalRow('TOTAL COTISATIONS PAYÉES',
              '${fmt.format(totalPayeReel)} CFA',
              PdfColors.teal800, PdfColors.teal50, PdfColors.teal200),
        ],

        // ─ Semaines IMPAYÉES ────────────────────────────────
        if ((type == 'complet' || type == 'cotisations') &&
            _cotisationsImpayes.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _pdfSectionTitle(
              'SEMAINES NON ENCAISSÉES ($nbSemImpayes sem.)',
              PdfColors.red700),
          pw.SizedBox(height: 6),
          _pdfTable(
            headers: ['Semaine', 'Date samedi', 'Statut'],
            rows: _cotisationsImpayes
                .map((c) => [
              'Sem. ${c['num_semaine'] ?? '—'}',
              c['date_samedi']?.toString() ?? '—',
              'Non encaissée',
            ])
                .toList(),
            statusColIndex: 2,
          ),
          pw.SizedBox(height: 6),
          // ← CORRECTION : montant non perçu selon le montant du membre
          _pdfTotalRow(
              'MONTANT NON PERÇU',
              '${fmt.format(nbSemImpayes * _montantMembre)} CFA attendus',
              PdfColors.red800, PdfColors.red50, PdfColors.red200),
        ],

        // ─ Distributions de l'année ─────────────────────────
        if (type == 'complet' || type == 'distributions')
          for (final e in grouperParAnnee(distributions, 'date_distribution').entries) ...[
            pw.SizedBox(height: 16),
            _pdfSectionTitle(e.key == 0 ? 'DISTRIBUTIONS' : 'DISTRIBUTIONS ${e.key}', PdfColors.green700),
            pw.SizedBox(height: 6),
            _pdfTable(
              headers: ['Date', 'Note', 'Montant', 'Signature'],
              rows: e.value
                  .map((d) => [
                d['date_distribution']?.toString() ?? '—',
                (d['note'] as String?)?.isNotEmpty == true ? d['note'].toString() : '—',
                '${fmt.format(d['montant'] ?? 0)} CFA',
                d['signee'] == true ? 'Signée' : 'Non signée',
              ])
                  .toList(),
            ),
            pw.SizedBox(height: 6),
            _pdfTotalRow(
                e.key == 0 ? 'TOTAL DISTRIBUTIONS' : 'TOTAL DISTRIBUTIONS ${e.key}',
                '${fmt.format(totalDistributions(e.value))} CFA',
                PdfColors.green800, PdfColors.green50, PdfColors.green200),
          ],
        if (recus.any((r) => r != null)) ...[
          pw.SizedBox(height: 16),
          _pdfSectionTitle('REÇUS SIGNÉS', PdfColors.green700),
          for (final r in recus.whereType<Map<String, dynamic>>()) pdfRecuDistribution(r),
        ],

        // ─ Sanctions de l'année ─────────────────────────────
        if (type == 'complet' || type == 'sanctions')
          for (final e in grouperParAnnee(sanctions, 'date_sanction').entries) ...[
            pw.SizedBox(height: 16),
            _pdfSectionTitle(e.key == 0 ? 'SANCTIONS' : 'SANCTIONS ${e.key}', PdfColors.red700),
            pw.SizedBox(height: 6),
            _pdfTable(
              headers: ['Date', 'Motif', 'Montant', 'Statut'],
              rows: e.value
                  .map((s) => [
                s['date_sanction']?.toString() ?? '—',
                (s['motif']?.toString() ?? '')
                    .replaceAll('_', ' '),
                '${fmt.format(s['montant'] ?? 0)} CFA',
                libelleSanction(s),
              ])
                  .toList(),
              statusColIndex: 3,
            ),
            pw.SizedBox(height: 6),
            _pdfTotalRow(
                e.key == 0 ? 'TOTAL SANCTIONS' : 'TOTAL SANCTIONS ${e.key}',
                '${fmt.format(totalSanctionsComptees(e.value))} CFA',
                PdfColors.red800, PdfColors.red50, PdfColors.red200),
          ],

        if ((type == 'distributions' && distributions.isEmpty) || (type == 'sanctions' && sanctions.isEmpty)) ...[
          pw.SizedBox(height: 16),
          pw.Text('Aucune ${type == 'sanctions' ? 'sanction' : 'distribution'} en $anneeSolde.'),
        ],

        // Demande du chef : le solde de l'année se lit tout en bas, sous les signatures.
        if (_data?['membre'] is Map) ...[
          pw.SizedBox(height: 14),
          pw.Text(texteSoldePdf(Solde.fromJson(_data!['membre'] as Map)),
              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey800)),
        ],
      ],
    ));

    final dir      = await getTemporaryDirectory();
    final filename = '${membre.nom.replaceAll(' ', '_')}_N${membre.numRegistre}_$type'
        '_${DateFormat('ddMMyyyy').format(DateTime.now())}.pdf';
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(await doc.save());
    return file;
  }

  // ── PDF helpers ───────────────────────────────────────────
  pw.Widget _pdfRow(String label, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Row(children: [
      pw.Text('$label : ',
          style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey700)),
      pw.Expanded(
          child: pw.Text(value,
              style: const pw.TextStyle(fontSize: 10))),
    ]),
  );

  pw.Widget _pdfBox(String val, String label, PdfColor color) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
              color: color,
              borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(val,
                    style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(label,
                    style: const pw.TextStyle(
                        color: PdfColors.white, fontSize: 7)),
              ]),
        ),
      );

  pw.Widget _pdfSectionTitle(String title, PdfColor color) =>
      pw.Container(
        padding:
        const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: pw.BoxDecoration(
            color: color,
            borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Text(title,
            style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 11,
                fontWeight: pw.FontWeight.bold)),
      );

  pw.Widget _pdfTable(
      {required List<String> headers,
        required List<List<String>> rows,
        int? statusColIndex}) {
    return pw.Table(
      border:
      pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: [
        pw.TableRow(
          decoration:
          const pw.BoxDecoration(color: PdfColors.blue100),
          children: headers
              .map((h) => pw.Padding(
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(h,
                style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 9)),
          ))
              .toList(),
        ),
        ...rows.asMap().entries.map((entry) {
          final i   = entry.key;
          final row = entry.value;
          return pw.TableRow(
            decoration: pw.BoxDecoration(
                color: i % 2 == 0
                    ? PdfColors.white
                    : PdfColors.grey50),
            children: row.asMap().entries.map((e) {
              final isStatus =
                  statusColIndex != null && e.key == statusColIndex;
              PdfColor tc = PdfColors.black;
              if (isStatus) {
                if (e.value == 'Payé' || e.value == 'Payée') tc = PdfColors.green700;
                if (e.value == 'En attente') tc = PdfColors.orange700;
                if (e.value == 'Non encaissée') tc = PdfColors.red700;
              }
              return pw.Padding(
                padding: const pw.EdgeInsets.all(5),
                child: pw.Text(e.value,
                    style: pw.TextStyle(
                        fontSize: 8,
                        color: tc,
                        fontWeight: isStatus
                            ? pw.FontWeight.bold
                            : pw.FontWeight.normal)),
              );
            }).toList(),
          );
        }),
      ],
    );
  }

  pw.Widget _pdfTotalRow(String label, String value,
      PdfColor textColor, PdfColor bg, PdfColor border) =>
      pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
            color: bg,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: border)),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label,
                  style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: textColor)),
              pw.Text(value,
                  style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: textColor)),
            ]),
      );

  // ── Export & partage ──────────────────────────────────────
  Future<void> _exporterEtPartager(
      {required String type, required bool viaWhatsApp}) async {
    setState(() => _isGeneratingPdf = true);
    try {
      final file = await _genererPDF(type: type);
      if (viaWhatsApp) {
        final tel    = widget.membre.telephone.replaceAll(RegExp(r'[^0-9]'), '');
        final numero = tel.startsWith('0') ? '229${tel.substring(1)}' : tel;
        await Share.shareXFiles(
          [XFile(file.path)],
          text:
          'Bonjour ${widget.membre.nom},\nVeuillez trouver ci-joint votre relevé de tontine.\nMerci.',
          subject: 'Relevé Tontine — ${widget.membre.nom}',
        );
        final waUrl = Uri.parse('https://wa.me/$numero');
        if (await canLaunchUrl(waUrl)) {
          await launchUrl(waUrl, mode: LaunchMode.externalApplication);
        }
      } else {
        await Printing.sharePdf(
            bytes: await file.readAsBytes(),
            filename: file.path.split('/').last);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, 'Erreur : $e', error: true);
    } finally {
      if (mounted) setState(() => _isGeneratingPdf = false);
    }
  }

  void _showExportOptions() {
    final m = widget.membre;
    showFormSheet<void>(
      context: context,
      title: 'Exporter en PDF',
      subtitle: '${m.nom} · #${m.numRegistre}',
      builder: (_) => TileGroup(children: [
        ActionTile(
          icon: Icons.folder_outlined,
          title: 'Dossier complet',
          subtitle: 'Cotisations, distributions et sanctions',
          onTap: () => _lancerExport('complet'),
        ),
        ActionTile(
          icon: Icons.event_available_outlined,
          title: 'Cotisations',
          subtitle: 'Payées et non encaissées, avec totaux',
          onTap: () => _lancerExport('cotisations'),
        ),
        ActionTile(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Distributions',
          subtitle: 'Montants reçus',
          onTap: () => _lancerExport('distributions'),
        ),
        ActionTile(
          icon: Icons.gavel_rounded,
          title: 'Sanctions',
          subtitle: 'Amendes et pénalités',
          onTap: () => _lancerExport('sanctions'),
        ),
      ]),
    );
  }

  /// Depuis la feuille d'options : la ferme puis propose l'envoi.
  void _lancerExport(String type) {
    Navigator.pop(context);
    _choisirEnvoi(type);
  }

  void _choisirEnvoi(String type) {
    showFormSheet<void>(
      context: context,
      title: 'Envoyer le relevé',
      subtitle: 'WhatsApp : ${widget.membre.telephone}',
      builder: (sheetCtx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FilledButton.icon(
          onPressed: _isGeneratingPdf
              ? null
              : () async {
                  Navigator.pop(sheetCtx);
                  await _exporterEtPartager(type: type, viaWhatsApp: true);
                },
          icon: const Icon(Icons.send_rounded, size: 18),
          label: const Text('Envoyer via WhatsApp'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _isGeneratingPdf
              ? null
              : () async {
                  Navigator.pop(sheetCtx);
                  await _exporterEtPartager(type: type, viaWhatsApp: false);
                },
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text('Télécharger / Imprimer'),
        ),
      ]),
    );
  }

  // ── BUILD PROFIL ──────────────────────────────────────────
  // En-tête compact + onglets : une seule liste visible à la fois, pas de long défilement.
  @override
  Widget build(BuildContext context) {
    final m = widget.membre;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppTopBar(
          title: 'Fiche membre',
          subtitle: 'N° de registre #${m.numRegistre}',
          actions: [
            AppBarAction(
                icon: Icons.info_outline_rounded,
                tooltip: 'Identité complète',
                onPressed: _showIdentite),
            _isGeneratingPdf
                ? const Padding(
                    padding: EdgeInsets.all(9),
                    child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)))
                : AppBarAction(
                    icon: Icons.picture_as_pdf_outlined,
                    tooltip: 'Exporter le relevé',
                    onPressed: _showExportOptions),
          ],
        ),
        body: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverToBoxAdapter(child: _enteteMembre(m)),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabsHeader(TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: AppColors.navy,
                unselectedLabelColor: AppColors.textMuted,
                labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
                indicatorColor: AppColors.gold,
                indicatorWeight: 3,
                dividerColor: AppColors.border,
                tabs: [
                  _tab('Payées', _cotisationsPayees.length),
                  _tab('Impayées', _cotisationsImpayes.length),
                  _tab('Distributions', _distributions.length),
                  _tab('Sanctions', _sanctions.length),
                ],
              )),
            ),
          ],
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(children: [
                  _ongletListe(
                    exportType: 'cotisations',
                    ledger: _Ledger(
                      empty: 'Aucune cotisation payée',
                      rows: [
                        for (final c in _cotisationsPayees)
                          _LedgerRow(
                            week: '${c['num_semaine'] ?? ''}',
                            title: 'Semaine ${c['num_semaine']}',
                            subtitle: '${c['date_samedi'] ?? ''}',
                            amount: '${_fmt.format(c['montant'] ?? _montantMembre)} CFA',
                            pill: const StatusPill(label: 'Payé', color: AppColors.success),
                          ),
                      ],
                      totalLabel: 'Total payé',
                      total: '${_fmt.format(_totalCotisPaye)} CFA',
                      totalColor: AppColors.success,
                    ),
                  ),
                  _ongletListe(
                    ledger: _Ledger(
                      empty: 'Toutes les semaines sont encaissées',
                      rows: [
                        for (final c in _cotisationsImpayes)
                          _LedgerRow(
                            week: '${c['num_semaine'] ?? ''}',
                            title: 'Semaine ${c['num_semaine']}',
                            subtitle: '${c['date_samedi'] ?? ''}',
                            amount: c['statut'] == 'partiel'
                                ? '${_fmt.format(c['montant'] ?? 0)} / ${_fmt.format(_montantMembre)} CFA'
                                : '${_fmt.format(_montantMembre)} CFA',
                            muted: c['statut'] != 'partiel',
                            pill: c['statut'] == 'partiel'
                                ? const StatusPill(label: 'Partiel', color: AppColors.warning)
                                : const StatusPill(label: 'Non encaissée', color: AppColors.danger),
                          ),
                      ],
                      totalLabel: 'Montant non perçu',
                      total: '${_fmt.format(_cotisationsImpayes.length * _montantMembre)} CFA',
                      totalColor: AppColors.danger,
                    ),
                  ),
                  _ongletListe(
                    exportType: 'distributions',
                    vide: _distributions.isEmpty,
                    blocs: _blocsParAnnee(
                      lignes: _distributions,
                      cleDate: 'date_distribution',
                      empty: 'Aucune distribution',
                      ligne: (d) => _LedgerRow(
                        icon: Icons.south_west_rounded,
                        title: (d['note'] as String?)?.isNotEmpty == true ? d['note'] as String : 'Distribution',
                        subtitle: 'Le ${d['date_distribution'] ?? ''}',
                        amount: '${_fmt.format(d['montant'] ?? 0)} CFA',
                        pill: d['signee'] == true
                            ? const StatusPill(label: 'Signée', color: AppColors.success)
                            : const StatusPill(label: 'Non signée', color: AppColors.warning),
                        onTap: d['id'] is int ? () => voirRecu(context, d['id'] as int) : null,
                      ),
                      totalLabel: 'Total reçu',
                      total: totalDistributions,
                      totalColor: AppColors.navy,
                    ),
                  ),
                  _ongletListe(
                    exportType: 'sanctions',
                    vide: _sanctions.isEmpty,
                    blocs: _blocsParAnnee(
                      lignes: _sanctions,
                      cleDate: 'date_sanction',
                      empty: 'Aucune sanction',
                      ligne: (s) => _LedgerRow(
                        icon: Icons.gavel_rounded,
                        title: (s['motif'] as String? ?? '').replaceAll('_', ' '),
                        subtitle: '${s['date_sanction'] ?? ''}',
                        amount: '${_fmt.format(s['montant'] ?? 0)} CFA',
                        muted: !sanctionComptee(s),
                        pill: StatusPill(
                            label: libelleSanction(s),
                            color: s['statut'] == 'paye'
                                ? AppColors.success
                                : sanctionComptee(s) ? AppColors.warning : AppColors.textMuted),
                      ),
                      totalLabel: 'Total sanctions',
                      total: totalSanctionsComptees,
                      totalColor: AppColors.danger,
                    ),
                  ),
                ]),
        ),
      ),
    );
  }

  Tab _tab(String label, int count) => Tab(
        height: 44,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$count',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.navy)),
          ),
        ]),
      );

  Widget _enteteMembre(Membre m) {
    final statut = _statut(m);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          InitialsAvatar(name: m.nom, size: 52, muted: m.aAbandonne || !m.isActive),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
              const SizedBox(height: 3),
              Text(
                  [
                    if (m.telephone.isNotEmpty) m.telephone,
                    '${_fmt.format(m.montantCotisation)} F/sem',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ]),
          ),
          StatusPill(label: statut.label, color: statut.color),
        ]),
        const SizedBox(height: 14),
        HeroCard(
          label: 'Total cotisé',
          value: '${_fmt.format(m.totalCotiseCfa)} CFA',
          caption: '${m.semainesCotisees} / $kTotalSemaines semaines cotisées',
          icon: Icons.account_balance_outlined,
          footer: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: m.progressionAnnuelle,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
            ),
          ),
        ),
        if (_data?['membre'] is Map) ...[
          const SizedBox(height: 12),
          CarteSolde(solde: Solde.fromJson(_data!['membre'] as Map)),
        ],
        if (_data?['prelevement'] is Map) ...[
          const SizedBox(height: 12),
          _PrelevementBadge(prelevement: _data!['prelevement'] as Map),
        ],
        if (m.aAbandonne) ...[
          const SizedBox(height: 12),
          _Notice(
            color: AppColors.danger,
            icon: Icons.logout_rounded,
            title: 'Membre abandonné',
            message: _data?['reglement_abandon'] is Map
                ? lignesReglementAbandon(_data!['reglement_abandon'] as Map).join('\n')
                : m.perdArgentSiAbandon
                ? 'A cotisé ${_fmt.format(m.totalCotiseCfa)} CFA (moins de ${_fmt.format(kSeuilAbandonnement)} CFA). Perd son argent.'
                : 'A cotisé ${_fmt.format(m.totalCotiseCfa)} CFA. Peut récupérer son dû.',
          ),
        ],
      ]),
    );
  }

  Widget _ongletListe({_Ledger? ledger, List<Widget>? blocs, bool vide = false, String? exportType}) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (exportType != null && !vide && (ledger == null || ledger.rows.isNotEmpty))
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _choisirEnvoi(exportType),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 16),
                label: const Text('Exporter cette liste'),
              ),
            ),
          if (ledger != null) ledger,
          ...?blocs,
        ],
      );

  // Un bloc par année, chacun avec son total : le solde du membre ne vaut que pour une année.
  List<Widget> _blocsParAnnee({
    required List<Map<String, dynamic>> lignes,
    required String cleDate,
    required String empty,
    required _LedgerRow Function(Map<String, dynamic>) ligne,
    required String totalLabel,
    required int Function(List<Map<String, dynamic>>) total,
    required Color totalColor,
  }) {
    final groupes = grouperParAnnee(lignes, cleDate);
    if (groupes.isEmpty) {
      return [_Ledger(rows: const [], empty: empty, totalLabel: totalLabel, total: '', totalColor: totalColor)];
    }
    return [
      for (final e in groupes.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Text(e.key == 0 ? 'Sans date' : 'Année ${e.key}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy)),
        ),
        _Ledger(
          rows: e.value.map(ligne).toList(),
          empty: empty,
          totalLabel: e.key == 0 ? totalLabel : '$totalLabel ${e.key}',
          total: '${_fmt.format(total(e.value))} CFA',
          totalColor: totalColor,
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  void _showIdentite() {
    final m = widget.membre;
    showFormSheet<void>(
      context: context,
      title: m.nom,
      subtitle: m.profession.isEmpty ? null : m.profession,
      builder: (_) => AppCard(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(children: [
          _InfoLine(label: 'N° de registre', value: '#${m.numRegistre}'),
          _InfoLine(label: 'Téléphone', value: m.telephone),
          _InfoLine(label: 'Adresse', value: m.adresse),
          _InfoLine(label: 'Profession', value: m.profession),
          _InfoLine(label: 'Inscription', value: m.dateInscription),
          if (m.tontine != null)
            _InfoLine(
                label: 'Tontine',
                value: '${m.tontineLabel} · ${_fmt.format(m.montantCotisation)} F/sem'),
        ]),
      ),
    );
  }
}

/// Onglets épinglés sous l'en-tête de la fiche.
class _TabsHeader extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  _TabsHeader(this.tabBar);

  // Hauteur fixe un peu au-dessus de celle du TabBar (indicateur + filet) pour éviter tout écart.
  static const _hauteur = 52.0;

  @override
  double get minExtent => _hauteur;
  @override
  double get maxExtent => _hauteur;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox(
        height: _hauteur,
        child: ColoredBox(
          color: AppColors.background,
          child: Align(alignment: Alignment.bottomLeft, child: tabBar),
        ),
      );

  @override
  bool shouldRebuild(_TabsHeader oldDelegate) => oldDelegate.tabBar != tabBar;
}

/// Ligne libellé / valeur de la carte identité.
class _InfoLine extends StatelessWidget {
  final String label;
  final String value;
  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 120,
            child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ),
          Expanded(
            child: Text(value.isEmpty ? '-' : value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
          ),
        ]),
      );
}

class _LedgerRow {
  final String title;
  final String subtitle;
  final String amount;
  final String? week;
  final IconData? icon;
  final StatusPill? pill;
  final bool muted;
  final VoidCallback? onTap;
  const _LedgerRow({
    required this.title,
    required this.subtitle,
    required this.amount,
    this.week,
    this.icon,
    this.pill,
    this.muted = false,
    this.onTap,
  });
}

/// Historique groupé dans une carte : lignes séparées par des filets, total en pied.
class _Ledger extends StatelessWidget {
  final List<_LedgerRow> rows;
  final String empty;
  final String totalLabel;
  final String total;
  final Color totalColor;
  const _Ledger({
    required this.rows,
    required this.empty,
    required this.totalLabel,
    required this.total,
    required this.totalColor,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(children: [
          const Icon(Icons.inbox_outlined, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Text(empty, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
        ]),
      );
    }
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(const Divider(indent: 64));
      children.add(_row(rows[i]));
    }
    children.add(Container(
      color: totalColor.withValues(alpha: 0.05),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Expanded(
          child: Text(totalLabel.toUpperCase(),
              style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.1,
                  color: AppColors.textMuted)),
        ),
        Text(total,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: totalColor)),
      ]),
    ));
    return AppCard(padding: EdgeInsets.zero, child: Column(children: children));
  }

  Widget _row(_LedgerRow r) => InkWell(
        onTap: r.onTap,
        child: _contenu(r),
      );

  Widget _contenu(_LedgerRow r) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: r.week != null
                ? Text(r.week!,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.navy))
                : Icon(r.icon ?? Icons.receipt_long_outlined, size: 18, color: AppColors.navy),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text)),
              if (r.subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(r.subtitle,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(r.amount,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: r.muted ? AppColors.textMuted : AppColors.text)),
            if (r.pill != null) ...[const SizedBox(height: 4), r.pill!],
          ]),
        ]),
      );
}

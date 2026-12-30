import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

class CotisationsPage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(int membreId, int semaine, int montant)? encaisserApi;
  final Future<Map<String, dynamic>> Function(int cotisationId, String? motif)? annulerApi;
  final Future<Map<String, dynamic>> Function(int membreId)? historiqueApi;
  const CotisationsPage({super.key, this.encaisserApi, this.annulerApi, this.historiqueApi});
  @override
  State<CotisationsPage> createState() => _CotisationsPageState();
}

Color _couleurStatut(String statut) => switch (statut) {
      'Payé' => AppColors.success,
      'En retard' => AppColors.warning,
      _ => AppColors.danger,
    };

class _CotisationsPageState extends State<CotisationsPage> {
  String _filterStatut = 'Tous';
  String _searchQuery  = '';
  bool   _isLoading    = false;

  final _fmt = NumberFormat('#,###', 'fr_FR');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  Future<void> _charger() async {
    final store = TontineStore();
    if (store.membres.isEmpty) await store.chargerMembres();
    if (mounted) setState(() => _isLoading = true);
    await store.chargerCotisationsSemaine();
    if (mounted) setState(() => _isLoading = false);
  }

  DateTime get _prochainSamedi {
    final now = DateTime.now();
    final d   = (DateTime.saturday - now.weekday + 7) % 7;
    return d == 0 ? now.add(const Duration(days: 7)) : now.add(Duration(days: d));
  }
  bool get _estSamediAujourdhui => DateTime.now().weekday == DateTime.saturday;

  List<Membre> get _membres =>
      TontineStore().membres.where((m) => !m.aAbandonne && m.isActive
          && TontineStore().estDuSemaine(m.id, TontineStore().semaineCourante)).toList();

  List<Membre> get _filtered => _membres.where((m) {
    final st = TontineStore().calculerStatut(m.id);
    return (_filterStatut == 'Tous' || st == _filterStatut) &&
        m.nom.toLowerCase().contains(_searchQuery.toLowerCase());
  }).toList();

  int get _nbPayes  => _membres.where((m) => TontineStore().calculerStatut(m.id) == 'Payé').length;
  int get _nbRetard => _membres.where((m) => TontineStore().calculerStatut(m.id) == 'En retard').length;
  int get _nbImpaye => _membres.where((m) => TontineStore().calculerStatut(m.id) == 'Impayé').length;

  // Dialogues partagés

  /// Encaisse cette seule semaine : sans montant, le serveur prendrait tout le mois d'un salarié.
  Future<Map<String, dynamic>> _encaisserSemaine(Membre m, int sem, int reste) async {
    final res = await (widget.encaisserApi ??
        (id, s, mt) => ApiService().encaisser(membreId: id, numSemaine: s, montant: mt))(m.id, sem, reste);
    TontineStore().appliquerVersement(m.id, TontineStore().semaineCourante, res);
    return res;
  }

  /// Un versement annulé peut avoir couvert plusieurs semaines : le serveur les renvoie toutes.
  Future<Map<String, dynamic>> _annulerVersement(Membre m, int cotId, String motif) async {
    final res = await (widget.annulerApi ?? (id, mo) => ApiService().annulerCotisation(id, motif: mo))(
        cotId, motif.isEmpty ? null : motif);
    TontineStore().appliquerVersement(m.id, TontineStore().semaineCourante, res);
    return res;
  }

  void _majHistorique(List<Map<String, dynamic>> historique, Map<String, dynamic> res, Membre m) {
    for (final p in (res['repartition'] as List? ?? [res]).cast<Map<String, dynamic>>()) {
      final h = historique.where((h) => h['semaine'] == p['num_semaine']).firstOrNull;
      if (h == null) continue;
      final paye = p['statut'] == 'paye';
      h['paye'] = paye;
      h['statut'] = paye ? 'paye' : 'impaye';
      h['montant'] = paye ? p['montant'] : 0;
      h['reste'] = paye ? 0 : p['reste'] ?? m.montantCotisation;
      h['cotisation_id'] = p['id'];
    }
  }

  Future<bool?> _dialogueEncaissement(Membre membre, int sem, int reste) {
    final dateStr = DateFormat('dd/MM/yyyy').format(TontineStore().dateDuSamedi(sem));
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.payments_outlined, color: AppColors.navy, size: 52),
        title: const Text("Confirmer l'encaissement"),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(membre.nom,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          const SizedBox(height: 14),
          AppCard(
            color: AppColors.background,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(children: [
              _confirmRow('Semaine', 'N° $sem'),
              _confirmRow('Samedi', dateStr),
              _confirmRow('Montant', '${_fmt.format(reste)} F', accent: true),
            ]),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _dialogueAnnulation(String message) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const IconBadge(icon: Icons.undo_rounded, color: AppColors.danger, size: 52),
          title: const Text("Annuler l'encaissement"),
          content: Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Retour')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Oui, annuler'),
            ),
          ],
        ),
      );

  // Encaisser (page principale)
  Future<void> _encaisser(Membre membre) async {
    final store   = TontineStore();
    final sem     = store.semaineCourante;
    if (store.aPayeSemaine(membre.id, sem)) { _showDejaPayeDialog(membre); return; }

    final reste = membre.montantCotisation - store.montantPartiel(membre.id, sem);
    final ok = await _dialogueEncaissement(membre, sem, reste);
    if (ok != true) return;
    setState(() => _isLoading = true);
    try {
      await _encaisserSemaine(membre, sem, reste);
      _showSnack('${membre.nom} · semaine $sem encaissée');
    } on ApiException catch (e) {
      _erreurEncaissement(e, membre, sem);
    } finally { if (mounted) setState(() => _isLoading = false); }
  }

  // Annuler (page principale)
  Future<void> _annuler(Membre membre) async {
    final store = TontineStore();
    final sem   = store.semaineCourante;
    final cotId = store.getCotisationId(membre.id, sem);

    final ok = await _dialogueAnnulation(
        "Retirer l'encaissement de la semaine $sem de ${membre.nom} ?\n"
        "La semaine restera visible dans l'historique comme impayée.");
    if (ok != true) return;
    final motif = await _motifAnnulation();
    if (motif == null) return;
    setState(() => _isLoading = true);
    try {
      if (cotId != null) {
        await _annulerVersement(membre, cotId, motif);
      } else {
        store.annulerLocal(membre.id, sem);
      }
      _showSnack('Semaine $sem marquée impayée pour ${membre.nom}');
    } on ApiException catch (e) {
      _showSnack(e.message, error: true);
    } finally { if (mounted) setState(() => _isLoading = false); }
  }

  // 409 : un autre admin a déjà encaissé cette semaine ; on aligne l'affichage local.
  void _erreurEncaissement(ApiException e, Membre membre, int sem) {
    if (e.statusCode == 409) {
      TontineStore().encaisserLocal(membre.id, sem);
      _showSnack(e.message);
    } else {
      _showSnack(e.firstError ?? e.message, error: true);
    }
  }

  /// Motif obligatoire pour le principal ; '' pour un secondaire ; null si abandon.
  Future<String?> _motifAnnulation() async {
    if (!ApiService().estPrincipal) return '';
    return showMotifDialog(context, title: "Motif de l'annulation", danger: true);
  }

  // WhatsApp
  Future<void> _ouvrirWhatsApp(
      String telephone,
      String nomMembre,
      int semaine,
      bool paye,
      int montantCotisation,
      ) async {
    final raw = telephone.replaceAll(RegExp(r'[^0-9]'), '');
    final numero = raw.startsWith('0') ? '229${raw.substring(1)}' : raw;

    final statut = paye
        ? ' Votre cotisation sem.$semaine (${_fmt.format(montantCotisation)} CFA) est bien enregistrée.'
        : ' Votre cotisation sem.$semaine (${_fmt.format(montantCotisation)} CFA) n\'est pas encore encaissée.';

    final message = Uri.encodeComponent('Bonjour $nomMembre,\n\n$statut\n\nMerci  ');

    final waUrl = Uri.parse('https://wa.me/$numero?text=$message');

    if (await canLaunchUrl(waUrl)) {
      await launchUrl(waUrl, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      _showSnack('Impossible d\'ouvrir WhatsApp', error: true);
    }
  }

  // Historique complet
  void _showHistorique(Membre membre) {
    final store        = TontineStore();
    final semCourante  = store.semaineCourante;
    final anneeEnCours = DateTime.now().year;
    final debutAnnee   = DateFormat('dd/MM/yyyy').format(store.premierSamediJanvier);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        List<Map<String, dynamic>>? historique;
        bool loading = true;

        return StatefulBuilder(
          builder: (ctx2, setModal) {
            if (loading && historique == null) {
              Future.microtask(() async {
                try {
                  final data = await (widget.historiqueApi ?? ApiService().getCotisationsMembre)(membre.id);
                  final rawCotisations = (data['cotisations'] as List?)
                      ?.cast<Map<String, dynamic>>() ?? [];

                  final list = rawCotisations.map((c) {
                    final s        = c['num_semaine'] as int;
                    final payeDb   = c['paye'] == true || c['statut'] == 'paye';
                    final payeLocal = store.aPayeSemaine(membre.id, s);
                    final payeFinal = payeLocal || payeDb;

                    return {
                      'semaine':       s,
                      'date_samedi':   c['date_samedi'] as String?
                          ?? DateFormat('dd/MM/yyyy').format(store.dateDuSamedi(s)),
                      'paye':          payeFinal,
                      'statut':        payeFinal ? 'paye' : 'impaye',
                      'montant':       payeFinal ? (c['montant'] as int? ?? membre.montantCotisation) : 0,
                      'reste':         payeFinal ? 0 : membre.montantCotisation - (c['montant'] as int? ?? 0),
                      'cotisation_id': c['id'] as int?,
                    };
                  }).toList();

                  list.sort((a, b) => (b['semaine'] as int).compareTo(a['semaine'] as int));

                  if (ctx2.mounted) {
                    setModal(() { historique = list; loading = false; });
                  }
                } catch (_) {
                  if (ctx2.mounted) setModal(() { historique = []; loading = false; });
                }
              });
            }

            final nbPayees  = historique?.where((h) => h['paye'] == true).length ?? 0;
            final nbImpayes = (historique?.length ?? 0) - nbPayees;
            final payeCourante = store.aPayeSemaine(membre.id, semCourante);

            return DraggableScrollableSheet(
              initialChildSize: 0.82, minChildSize: 0.4, maxChildSize: 0.95,
              builder: (_, ctrl) => Container(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Center(child: Container(width: 40, height: 4,
                        decoration: BoxDecoration(color: AppColors.border,
                            borderRadius: BorderRadius.circular(2)))),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        InitialsAvatar(name: membre.nom, size: 44),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(membre.nom,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700,
                                    fontSize: 18, color: AppColors.text)),
                            const SizedBox(height: 2),
                            Text('Historique $anneeEnCours · début le $debutAnnee',
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          ]),
                        ),
                        if (loading)
                          const SizedBox(width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2)),
                      ]),
                      if (!loading) ...[
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: _ResumeBox(
                              nb: '$nbPayees', label: 'Payées',
                              sousTitre: '${_fmt.format(nbPayees * membre.montantCotisation)} F',
                              color: AppColors.success)),
                          const SizedBox(width: 10),
                          Expanded(child: _ResumeBox(
                              nb: '$nbImpayes', label: 'Impayées',
                              sousTitre: '${_fmt.format(nbImpayes * membre.montantCotisation)} F attendus',
                              color: AppColors.danger)),
                        ]),
                      ],
                    ]),
                  ),
                  const Divider(),
                  Expanded(
                    child: loading
                        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      Text('Chargement de l\'historique $anneeEnCours...',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ]))
                        : historique!.isEmpty
                        ? const EmptyState(
                            icon: Icons.history_rounded,
                            title: 'Aucune semaine à afficher')
                        : ListView.builder(
                      controller: ctrl,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      itemCount: historique!.length,
                      itemBuilder: (_, i) {
                        final h           = historique![i];
                        final sem         = h['semaine'] as int;
                        final paye        = h['paye'] == true;
                        final cotId       = h['cotisation_id'] as int?;
                        final estCourante = sem == semCourante;
                        final dateStr     = h['date_samedi'] as String? ?? '';

                        final couleur = paye
                            ? AppColors.success
                            : estCourante ? AppColors.warning : AppColors.danger;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            borderColor: estCourante ? AppColors.navy.withValues(alpha: 0.35) : null,
                            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                            child: Row(children: [
                              Container(
                                width: 40, height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                    color: couleur.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12)),
                                child: Text('$sem',
                                    style: TextStyle(color: couleur,
                                        fontWeight: FontWeight.w700, fontSize: 14)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Flexible(
                                        child: Text('Semaine $sem',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600, fontSize: 14,
                                                color: AppColors.text)),
                                      ),
                                      if (estCourante) ...[
                                        const SizedBox(width: 6),
                                        const StatusPill(label: 'En cours', color: AppColors.navy),
                                      ],
                                    ]),
                                    const SizedBox(height: 2),
                                    Text(
                                      paye
                                          ? 'Samedi $dateStr · ${_fmt.format(membre.montantCotisation)} F'
                                          : 'Samedi $dateStr · non encaissée',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                    ),
                                  ])),
                              const SizedBox(width: 8),
                              _buildHistoriqueAction(
                                membre:     membre,
                                sem:        sem,
                                paye:       paye,
                                cotId:      cotId,
                                setModal:   setModal,
                                historique: historique!,
                              ),
                            ]),
                          ),
                        );
                      },
                    ),
                  ),
                  if (!loading && membre.telephone.isNotEmpty)
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _ouvrirWhatsApp(membre.telephone, membre.nom,
                                  semCourante, payeCourante, membre.montantCotisation);
                            },
                            icon: const Icon(Icons.chat_outlined, size: 18),
                            label: const Text('Envoyer un message WhatsApp'),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            );
          },
        );
      },
    );
  }

  // Bouton d'action dans l'historique
  Widget _buildHistoriqueAction({
    required Membre membre,
    required int sem,
    required bool paye,
    required int? cotId,
    required StateSetter setModal,
    required List<Map<String, dynamic>> historique,
  }) {
    if (!paye) {
      return _CompactButton(
        label: 'Encaisser',
        filled: true,
        onTap: () async {
          final reste = historique.firstWhere((h) => h['semaine'] == sem)['reste'] as int;
          final ok = await _dialogueEncaissement(membre, sem, reste);
          if (ok != true) return;

          setState(() => _isLoading = true);
          try {
            final res = await _encaisserSemaine(membre, sem, reste);
            setModal(() => _majHistorique(historique, res, membre));
            _showSnack('${membre.nom} · semaine $sem encaissée');
          } on ApiException catch (e) {
            _erreurEncaissement(e, membre, sem);
          } finally {
            if (mounted) setState(() => _isLoading = false);
          }
        },
      );
    }
    return _CompactButton(
      label: 'Annuler',
      icon: Icons.undo_rounded,
      onTap: () async {
        final store         = TontineStore();
        final resolvedCotId = cotId ?? store.getCotisationId(membre.id, sem);

        final ok = await _dialogueAnnulation(
            "Annuler l'encaissement de la semaine $sem de ${membre.nom} ?\n"
            'La semaine restera visible comme impayée.');
        if (ok != true) return;
        final motif = await _motifAnnulation();
        if (motif == null) return;

        setState(() => _isLoading = true);
        try {
          if (resolvedCotId != null) {
            final res = await _annulerVersement(membre, resolvedCotId, motif);
            setModal(() => _majHistorique(historique, res, membre));
          }
          _showSnack('Semaine $sem marquée impayée pour ${membre.nom}');
        } on ApiException catch (e) {
          _showSnack(e.message, error: true);
        } finally {
          if (mounted) setState(() => _isLoading = false);
        }
      },
    );
  }

  // Actions d'un membre
  void _showActions(Membre membre) {
    final store   = TontineStore();
    final paye    = store.aPayeSemaine(membre.id, store.semaineCourante);
    final sem     = store.semaineCourante;
    final dateStr = DateFormat('dd/MM/yyyy').format(store.dateDuSamedi(sem));

    showFormSheet<void>(
      context: context,
      title: membre.nom,
      subtitle: '${_fmt.format(membre.montantCotisation)} F par samedi',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StatusPill(
          label: paye
              ? 'Semaine $sem ($dateStr) encaissée'
              : 'Semaine $sem ($dateStr) non encaissée',
          color: paye ? AppColors.success : AppColors.warning,
          icon: paye ? Icons.check_rounded : Icons.schedule_rounded,
        ),
        const SizedBox(height: 16),
        TileGroup(children: [
          if (!paye)
            ActionTile(
              icon: Icons.payments_outlined,
              color: AppColors.success,
              title: 'Encaisser la semaine $sem',
              subtitle: '${_fmt.format(membre.montantCotisation)} F · $dateStr',
              trailing: const SizedBox.shrink(),
              onTap: () { Navigator.pop(ctx); _encaisser(membre); },
            ),
          if (paye)
            ActionTile(
              icon: Icons.undo_rounded,
              color: AppColors.danger,
              title: "Annuler l'encaissement",
              subtitle: "La semaine $sem sera marquée impayée dans l'historique",
              trailing: const SizedBox.shrink(),
              onTap: () { Navigator.pop(ctx); _annuler(membre); },
            ),
          ActionTile(
            icon: Icons.history_rounded,
            title: "Voir l'historique complet",
            subtitle: 'Toutes les semaines payées et impayées',
            trailing: const SizedBox.shrink(),
            onTap: () { Navigator.pop(ctx); _showHistorique(membre); },
          ),
          if (membre.telephone.isNotEmpty)
            ActionTile(
              icon: Icons.chat_outlined,
              color: AppColors.success,
              title: 'Contacter via WhatsApp',
              subtitle: membre.telephone,
              trailing: const SizedBox.shrink(),
              onTap: () {
                Navigator.pop(ctx);
                _ouvrirWhatsApp(membre.telephone, membre.nom, sem, paye, membre.montantCotisation);
              },
            ),
        ]),
      ]),
    );
  }

  // Build
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TontineStore(),
      builder: (context, _) {
        final store          = TontineStore();
        final sem            = store.semaineCourante;
        final pct            = sem / kTotalSemaines;
        final dateSamCourant = DateFormat('d MMM yyyy', 'fr_FR')
            .format(store.dateDuSamedi(sem));
        final nbPayesCetteSem =
            _membres.where((m) => store.aPayeSemaine(m.id, sem)).length;
        final filtered = _filtered;

        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            appBar: AppTopBar(
              title: 'Cotisations',
              subtitle: 'Historique et retards',
              actions: [
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Center(
                      child: SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                    ),
                  )
                else
                  AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger),
              ],
            ),
            body: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverList.list(children: [
                  HeroCard(
                    label: 'Semaine $sem · $dateSamCourant',
                    value: '${(pct * 100).toStringAsFixed(0)} %',
                    caption: "de l'année écoulée · $nbPayesCetteSem/${_membres.length} encaissés cette semaine",
                    icon: Icons.calendar_view_week_rounded,
                    footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          backgroundColor: Colors.white.withValues(alpha: 0.15),
                          valueColor: const AlwaysStoppedAnimation(AppColors.gold),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: Text(
                            _estSamediAujourdhui
                                ? "Aujourd'hui · journée de collecte"
                                : 'Prochaine collecte : ${DateFormat('d MMM', 'fr_FR').format(_prochainSamedi)}',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
                          ),
                        ),
                        Text(
                          '${_fmt.format(_membres.fold(0, (s, m) => s + m.totalCotiseCfa))} F',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  _StatusSummary(payes: _nbPayes, retard: _nbRetard, impayes: _nbImpaye),
                  const SizedBox(height: 16),
                  AppSearchField(
                    hint: 'Rechercher un membre',
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 10),
                ]),
              ),
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    for (final s in const ['Tous', 'Payé', 'En retard', 'Impayé']) _chip(s),
                  ]),
                ),
              ),
              if (store.isLoading)
                const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
              else if (filtered.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Aucun membre trouvé',
                    message: 'Modifiez la recherche ou le filtre.',
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildTile(filtered[i]),
                    ),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }

  Widget _buildTile(Membre membre) {
    final store  = TontineStore();
    final sem    = store.semaineCourante;
    final statut = store.calculerStatut(membre.id);
    final sc     = _couleurStatut(statut);
    final paye   = store.aPayeSemaine(membre.id, sem);

    return AppCard(
      onTap: () => _showActions(membre),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(children: [
        Row(children: [
          InitialsAvatar(name: membre.nom, size: 42),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(membre.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
            const SizedBox(height: 2),
            Text('${_fmt.format(membre.montantCotisation)} F par semaine',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              StatusPill(label: statut, color: sc),
              if (paye)
                StatusPill(label: 'Sem. $sem', color: AppColors.success, icon: Icons.check_rounded)
              else if (membre.semainesCotisees > 0)
                StatusPill(label: '${membre.semainesCotisees} sem. payées', color: AppColors.textMuted),
            ]),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${membre.semainesCotisees}/$kTotalSemaines',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.text)),
            const Text('semaines', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
          ]),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: membre.progressionAnnuelle,
            backgroundColor: AppColors.border,
            valueColor: AlwaysStoppedAnimation<Color>(sc),
            minHeight: 4,
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Text('${_fmt.format(membre.totalCotiseCfa)} F versés',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ),
          Text('${(membre.progressionAnnuelle * 100).toStringAsFixed(0)} % de l\'année',
              style: const TextStyle(
                  color: AppColors.text, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }

  Widget _chip(String label) {
    final sel = _filterStatut == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: sel,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => setState(() => _filterStatut = label),
        side: BorderSide(color: sel ? AppColors.navy : AppColors.border),
        labelStyle: TextStyle(
            color: sel ? Colors.white : AppColors.text,
            fontWeight: FontWeight.w600,
            fontSize: 12),
      ),
    );
  }

  Widget _confirmRow(String label, String value, {bool accent = false}) =>
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
            Text(value, style: TextStyle(
                fontWeight: accent ? FontWeight.w700 : FontWeight.w600,
                color: AppColors.text,
                fontSize: accent ? 16 : 14)),
          ]));

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    showAppSnack(context, msg, error: error);
  }

  void _showDejaPayeDialog(Membre membre) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.block_rounded, color: AppColors.danger, size: 52),
        title: const Text('Déjà encaissé'),
        content: Text(
            '${membre.nom} a déjà cotisé pour la semaine ${TontineStore().semaineCourante}.\n'
            'Un seul encaissement par samedi est autorisé.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
        actions: [
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Compris'))
        ],
      ));
}

/// Répartition des statuts en une carte à trois colonnes.
class _StatusSummary extends StatelessWidget {
  final int payes;
  final int retard;
  final int impayes;
  const _StatusSummary({required this.payes, required this.retard, required this.impayes});

  Widget _cell(String value, String label, Color color) => Expanded(
        child: Column(children: [
          Text(value,
              style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: IntrinsicHeight(
          child: Row(children: [
            _cell('$payes', 'Payés', AppColors.success),
            const VerticalDivider(width: 1),
            _cell('$retard', 'En retard', AppColors.warning),
            const VerticalDivider(width: 1),
            _cell('$impayes', 'Impayés', AppColors.danger),
          ]),
        ),
      );
}

class _ResumeBox extends StatelessWidget {
  final String nb;
  final String label;
  final String sousTitre;
  final Color color;
  const _ResumeBox(
      {required this.nb, required this.label, required this.sousTitre, required this.color});

  @override
  Widget build(BuildContext context) => AppCard(
        color: AppColors.background,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(nb, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color)),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
          ]),
          const SizedBox(height: 2),
          Text(sousTitre, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
      );
}

/// Petit bouton d'action pour les lignes d'historique.
class _CompactButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool filled;
  final VoidCallback onTap;
  const _CompactButton({required this.label, required this.onTap, this.icon, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : AppColors.danger;
    return Material(
      color: filled ? AppColors.navy : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: filled ? BorderSide.none : const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 4)],
            Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

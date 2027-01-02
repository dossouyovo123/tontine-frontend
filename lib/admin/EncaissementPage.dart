import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/brouillon.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'CotisationsPage.dart';

/// Encaissement de la semaine en cours : un seul geste par membre.
class EncaissementPage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(int membreId, int semaine, int? montant)? encaisserApi;
  const EncaissementPage({super.key, this.encaisserApi});

  @override
  State<EncaissementPage> createState() => _EncaissementPageState();
}

enum _Filtre { aEncaisser, payes, tous }

class _EncaissementPageState extends State<EncaissementPage> with WidgetsBindingObserver {
  // Plusieurs admins encaissent en même temps : on resynchronise souvent pour éviter les doublons.
  static const _intervalleSync = Duration(seconds: 20);

  final _fmt = NumberFormat('#,###', 'fr_FR');
  Timer? _sync;
  final Set<int> _enCours = {};
  _Filtre _filtre = _Filtre.aEncaisser;
  int? _tontineId;
  String _query = '';

  TontineStore get _store => TontineStore();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.chargerCotisationsSemaine();
    _demarrerSync();
  }

  @override
  void dispose() {
    _sync?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _store.chargerCotisationsSemaine();
      _demarrerSync();
    } else if (state == AppLifecycleState.paused) {
      _sync?.cancel();
    }
  }

  void _demarrerSync() {
    _sync?.cancel();
    _sync = Timer.periodic(_intervalleSync, (_) => _store.chargerCotisationsSemaine());
  }

  Future<void> _rafraichir() async {
    await _store.chargerMembres();
    await _store.chargerCotisationsSemaine();
  }
  int get _sem => _store.semaineCourante;

  List<Membre> get _actifs =>
      _store.membres.where((m) => m.isActive && !m.aAbandonne && _store.estDuSemaine(m.id, _sem)).toList();

  List<Membre> get _visibles {
    final q = _query.trim().toLowerCase();
    final liste = _actifs.where((m) {
      final paye = _store.aPayeSemaine(m.id, _sem);
      if (_filtre == _Filtre.aEncaisser && paye) return false;
      if (_filtre == _Filtre.payes && !paye) return false;
      if (_tontineId != null && m.tontineId != _tontineId) return false;
      if (q.isEmpty) return true;
      return m.nom.toLowerCase().contains(q) || m.telephone.replaceAll(' ', '').contains(q);
    }).toList()
      ..sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
    return liste;
  }

  // Actions

  Future<void> _encaisser(Membre m, {int? montant}) async {
    final sem = _sem;
    final verse = montant ?? _store.resteAPayer(m, sem);
    if (!await _confirmerRetards(m, sem, verse)) return;
    setState(() => _enCours.add(m.id));
    try {
      final res = await (widget.encaisserApi ??
          (id, s, mt) => ApiService().encaisser(membreId: id, numSemaine: s, montant: mt))(m.id, sem, montant);
      final id = res['id'] as int?;
      if (id != null) _store.saveCotisationId(m.id, sem, id);
      _store.appliquerVersement(m.id, sem, res);
      if (m.estMensuel) _store.chargerCotisationsSemaine(); // le reste du mois a changé
      final prelevement = (res['prelevement'] as Map?)?['montant'] as int?;
      final semAnnulable = res['num_semaine'] as int? ?? sem;
      _snackAnnulable(
          _resumeVersement(m, res, montant ?? verse) +
              (prelevement != null ? ' · prélèvement de ${_fmt.format(prelevement)} F' : ''),
          () => _annuler(m, semAnnulable, motif: 'Annulation immédiate après saisie'));
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        // Un autre admin a été plus rapide : on recharge pour afficher qui et quand.
        await _store.chargerCotisationsSemaine();
        _snack(e.message);
      } else {
        _snack(e.firstError ?? e.message, error: true);
      }
    } catch (_) {
      _snack('Erreur réseau. Vérifiez votre connexion.', error: true);
    } finally {
      if (mounted) setState(() => _enCours.remove(m.id));
    }
  }

  Future<void> _annuler(Membre m, int sem, {String? motif}) async {
    final id = _store.getCotisationId(m.id, sem);
    if (id == null) {
      _snack("Rechargez la liste avant d'annuler.", error: true);
      return;
    }
    setState(() => _enCours.add(m.id));
    try {
      final res = await ApiService().annulerCotisation(id, motif: ApiService().estPrincipal ? motif : null);
      _store.appliquerVersement(m.id, sem, res);
      _store.chargerCotisationsSemaine(); // les semaines annulées redeviennent des retards
      _snack(res['statut'] == 'partiel'
          ? 'Dernier versement annulé · ${m.nom} revient à ${_fmt.format(res['montant'] ?? 0)} F'
          : 'Encaissement de ${m.nom} annulé');
    } on ApiException catch (e) {
      _snack(e.firstError ?? e.message, error: true);
    } catch (_) {
      _snack('Impossible de joindre le serveur.', error: true);
    } finally {
      if (mounted) setState(() => _enCours.remove(m.id));
    }
  }

  /// Samedis en retard, du plus récent au plus ancien (hors mois en cours pour un salarié) : semaine -> reste dû.
  Map<int, int> _anciensDus(Membre m, int sem) {
    final mois = _store.moisSalarie(sem);
    final dus = _store.retardsDe(m.id).entries
        .where((e) => !m.estMensuel || _store.moisSalarie(e.key) != mois)
        .toList()
      ..sort((a, b) => b.key.compareTo(a.key));
    return Map.fromEntries(dus);
  }

  String _samedis(List<int> semaines) {
    String jour(int s) => DateFormat('d MMMM', 'fr_FR').format(_store.dateDuSamedi(s));
    if (semaines.length > 6) return '${semaines.length} samedis, du ${jour(semaines.last)} au ${jour(semaines.first)}';
    return semaines.map(jour).join(', ');
  }

  /// Le samedi en cours passe avant les retards : l'admin voit ce qui est payé et ce qui reste dû.
  Future<bool> _confirmerRetards(Membre m, int sem, int verse) async {
    final dus = _anciensDus(m, sem);
    if (dus.isEmpty) return true;
    final duMaintenant = m.estMensuel ? _store.resteAPayer(m, sem) : _store.resteSemaine(m, sem);
    var argent = verse - duMaintenant;
    final soldes = <int>[];
    final restants = <int>[];
    int? entame;
    for (final e in dus.entries) {
      if (argent >= e.value) {
        soldes.add(e.key);
      } else {
        if (argent > 0) entame = e.key;
        restants.add(e.key);
      }
      argent = argent > e.value ? argent - e.value : 0;
    }
    if (restants.isEmpty) return true;
    final courant = m.estMensuel ? 'le mois de ${_moisCourant()}' : 'le samedi ${_samedis([sem])}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Samedis en retard'),
        content: Text([
          'Ce paiement de ${_fmt.format(verse)} F de ${m.nom} paie '
              '${verse < duMaintenant ? 'une partie du ${courant.substring(3)}' : courant}.',
          if (soldes.isNotEmpty) 'Il paie aussi en retard : ${_samedis(soldes)}.',
          if (entame != null) 'Et une partie du ${_samedis([entame])}.',
          'Restera dû : ${_samedis(restants)}.',
        ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Encaisser')),
        ],
      ),
    );
    return ok == true;
  }

  /// Résume où est allé l'argent : semaine choisie, retards, avance.
  String _resumeVersement(Membre m, Map<String, dynamic> res, int verse) {
    final morceaux = (res['repartition'] as List?)?.cast<Map<String, dynamic>>() ?? [res];
    final total = res['verse'] as int? ?? verse;
    if (morceaux.length <= 1) {
      final reste = res['reste'] as int? ?? 0;
      return reste > 0
          ? '${m.nom} · ${_fmt.format(total)} F versés · reste ${_fmt.format(reste)} F'
          : '${m.nom} · ${_fmt.format(total)} F encaissés';
    }
    final payees = [for (final p in morceaux) if (p['statut'] == 'paye') 'S${p['num_semaine']}'];
    final partiel = morceaux.where((p) => p['statut'] == 'partiel').firstOrNull;
    return [
      '${m.nom} · ${_fmt.format(total)} F',
      if (payees.isNotEmpty) '${payees.join(', ')} payée${payees.length > 1 ? 's' : ''}',
      if (partiel != null)
        'S${partiel['num_semaine']} : ${_fmt.format(partiel['montant'] ?? 0)} / ${_fmt.format(m.montantCotisation)} F',
    ].join(' · ');
  }

  Future<void> _choixMontant(Membre m) async {
    final reste = _store.resteAPayer(m, _sem);
    final choix = await showFormSheet<String>(
      context: context,
      title: m.nom,
      subtitle: m.estMensuel
          ? 'Mois de ${_moisCourant()} · reste ${_fmt.format(reste)} F'
          : m.estJournalier
              ? 'Journalier · semaine $_sem · reste ${_fmt.format(_store.resteSemaine(m, _sem))} F cette semaine'
              : 'Semaine $_sem · reste à payer ${_fmt.format(reste)} F',
      builder: (ctx) => TileGroup(children: [
        ActionTile(
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.success,
          title: 'Encaisser ${_fmt.format(reste)} F',
          subtitle: m.estMensuel
              ? 'Tout le mois'
              : m.estJournalier
                  ? 'Un jour'
                  : reste == m.montantCotisation ? 'Mise complète' : 'Complète la semaine',
          onTap: () => Navigator.pop(ctx, 'tout'),
        ),
        ActionTile(
          icon: Icons.timelapse_rounded,
          color: AppColors.warning,
          title: 'Autre montant',
          subtitle: m.estJournalier
              ? 'Toute la semaine, ou un autre montant'
              : 'Moins que la mise, ou plus pour les retards et l\'avance',
          onTap: () => Navigator.pop(ctx, 'partiel'),
        ),
      ]),
    );
    if (choix == 'tout') await _encaisser(m);
    if (choix == 'partiel') await _autreMontant(m);
  }

  Future<void> _autreMontant(Membre m) async {
    final reste = m.estJournalier ? _store.resteSemaine(m, _sem) : _store.resteAPayer(m, _sem);
    final montant = await showFormSheet<int>(
      context: context,
      title: 'Autre montant',
      subtitle: '${m.nom} · reste à payer ${_fmt.format(reste)} F sur ${_fmt.format(m.montantCotisation)} F',
      builder: (_) => _MontantForm(
          membreId: m.id,
          reste: reste,
          retard: _anciensDus(m, _sem).values.fold(0, (a, b) => a + b),
          mise: m.montantCotisation,
          fmt: _fmt),
    );
    if (montant != null) await _encaisser(m, montant: montant);
  }

  Future<void> _confirmerAnnulation(Membre m) async {
    final texte = '${m.nom} · semaine $_sem. Tout le versement est annulé, avec les semaines qu\'il a couvertes.';
    if (ApiService().estPrincipal) {
      final motif = await showMotifDialog(context,
          title: 'Annuler le paiement', message: texte, confirmLabel: 'Annuler le paiement', danger: true);
      if (motif != null) await _annuler(m, _sem, motif: motif);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.undo_rounded, color: AppColors.danger, size: 52),
        title: const Text('Annuler le paiement'),
        content: Text(texte,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Retour')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Annuler le paiement'),
          ),
        ],
      ),
    );
    if (ok == true) await _annuler(m, _sem);
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    showAppSnack(context, msg, error: error);
  }

  void _snackAnnulable(String msg, VoidCallback annuler) {
    if (!mounted) return;
    showAppSnack(context, msg, actionLabel: 'Annuler', onAction: annuler);
  }

  // Interface

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _store,
        builder: (context, _) {
          final visibles = _visibles;
          return GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: Scaffold(
              appBar: AppTopBar(
                title: 'Encaissement',
                subtitle: 'Collecte du samedi',
                showBack: false,
                actions: [
                  AppBarAction(
                    icon: Icons.history_rounded,
                    tooltip: 'Historique et retards',
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const CotisationsPage())),
                  ),
                ],
              ),
              body: RefreshIndicator(
                onRefresh: _rafraichir,
                child: CustomScrollView(slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverToBoxAdapter(child: _entete()),
                  ),
                  SliverToBoxAdapter(child: _filtres()),
                  if (_store.isLoading && _store.membres.isEmpty)
                    const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
                  else if (visibles.isEmpty)
                    SliverFillRemaining(hasScrollBody: false, child: _vide())
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      sliver: SliverList.builder(
                        itemCount: visibles.length,
                        itemBuilder: (_, i) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _ligne(visibles[i]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          );
        },
      );

  Widget _entete() {
    final actifs = _actifs;
    final payes  = actifs.where((m) => _store.aPayeSemaine(m.id, _sem)).toList();
    final total  = payes.fold<int>(0, (s, m) => s + m.montantCotisation);
    final ratio  = actifs.isEmpty ? 0.0 : payes.length / actifs.length;
    final date   = DateFormat('EEEE d MMMM', 'fr_FR').format(_store.dateDuSamedi(_sem));
    final reste  = actifs.length - payes.length;

    return HeroCard(
      label: 'Semaine $_sem · $date',
      value: '${payes.length} / ${actifs.length}',
      caption: reste == 0 ? 'Tous les membres ont payé' : 'membres ont payé · $reste à encaisser',
      icon: Icons.event_available_rounded,
      footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation(AppColors.gold),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Text('${(ratio * 100).round()} % de la semaine',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
          const Spacer(),
          if (ApiService().estPrincipal)
            Text('${_fmt.format(total)} F collectés',
                style: const TextStyle(
                    color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }

  int _compte(_Filtre f) {
    final payes = _actifs.where((m) => _store.aPayeSemaine(m.id, _sem)).length;
    return switch (f) {
      _Filtre.aEncaisser => _actifs.length - payes,
      _Filtre.payes => payes,
      _Filtre.tous => _actifs.length,
    };
  }

  String _libelleFiltre(_Filtre f) => switch (f) {
        _Filtre.aEncaisser => 'À encaisser',
        _Filtre.payes => 'Payés',
        _Filtre.tous => 'Tous',
      };

  // Recherche + icône de réglages : les filtres sont rangés dans une feuille.
  Widget _filtres() {
    final tontine = _store.tontines.where((t) => t.id == _tontineId).firstOrNull;
    final actifs = _filtre != _Filtre.aEncaisser || tontine != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: AppSearchField(
              hint: 'Nom ou téléphone',
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(width: 10),
          _FiltreBouton(actif: actifs, onTap: _ouvrirFiltres),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _FiltreResume(
            label: '${_libelleFiltre(_filtre)} · ${_compte(_filtre)}',
            onClear: _filtre == _Filtre.aEncaisser ? null : () => setState(() => _filtre = _Filtre.aEncaisser),
          ),
          if (tontine != null)
            _FiltreResume(
              label: 'Tontine ${_fmt.format(tontine.montant)} F',
              onClear: () => setState(() => _tontineId = null),
            ),
        ]),
        const SizedBox(height: 8),
        const Row(children: [
          Icon(Icons.touch_app_outlined, size: 14, color: AppColors.textMuted),
          SizedBox(width: 6),
          Text('Touchez un membre pour encaisser un autre montant',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
      ]),
    );
  }

  Future<void> _ouvrirFiltres() async {
    final tontines = [..._store.tontines]..sort((a, b) => a.montant.compareTo(b.montant));
    var filtre = _filtre;
    int? tontineId = _tontineId;

    final ok = await showFormSheet<bool>(
      context: context,
      title: 'Filtres',
      subtitle: 'Semaine $_sem',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionLabel('État'),
          TileGroup(children: [
            for (final f in _Filtre.values)
              _OptionLigne(
                label: _libelleFiltre(f),
                trailing: '${_compte(f)}',
                selected: filtre == f,
                onTap: () => setSheet(() => filtre = f),
              ),
          ]),
          if (tontines.isNotEmpty) ...[
            const SectionLabel('Tontine'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _TontineChip(
                label: 'Toutes',
                selected: tontineId == null,
                onTap: () => setSheet(() => tontineId = null),
              ),
              for (final t in tontines)
                _TontineChip(
                  label: '${_fmt.format(t.montant)} F',
                  selected: tontineId == t.id,
                  onTap: () => setSheet(() => tontineId = t.id),
                ),
            ]),
          ],
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setSheet(() {
                  filtre = _Filtre.aEncaisser;
                  tontineId = null;
                }),
                child: const Text('Réinitialiser'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx2, true),
                child: const Text('Appliquer'),
              ),
            ),
          ]),
        ]),
      ),
    );
    if (ok == true) {
      setState(() {
        _filtre = filtre;
        _tontineId = tontineId;
      });
    }
  }

  // Le 6 février, un salarié paie encore janvier.
  String _moisCourant() => DateFormat('MMMM', 'fr_FR').format(_store.moisSalarie(_sem));

  Widget _ligne(Membre m) {
    final paye    = _store.aPayeSemaine(m.id, _sem);
    final partiel = _store.estPartiel(m.id, _sem);
    final verse   = _store.montantPartiel(m.id, _sem);
    final enCours = _enCours.contains(m.id);
    final avance  = paye ? _store.avanceJusquA(m.id) : null;
    final auteur  = paye
        ? [_store.encaissePar(m.id, _sem) ?? '', if (avance != null) 'avance jusqu\'à S$avance']
            .where((e) => e.isNotEmpty)
            .join(' · ')
        : null;
    final details = [
      if (m.estMensuel) 'Mensuel · ${_moisCourant()} · ${_fmt.format(_store.resteAPayer(m, _sem))} F'
      else if (m.estJournalier)
        'Journalier · ${_fmt.format(m.montantJournalier ?? 0)} F/jour · reste ${_fmt.format(_store.resteSemaine(m, _sem))} F'
      else '${_fmt.format(m.montantCotisation)} F',
      if (m.telephone.isNotEmpty) m.telephone,
    ].join(' · ');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: paye || enCours ? null : () => _choixMontant(m),
      child: Row(children: [
        InitialsAvatar(name: m.nom, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.text)),
            const SizedBox(height: 2),
            if (partiel)
              Row(children: [
                const Icon(Icons.timelapse_rounded, size: 13, color: AppColors.warning),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                      'Partiel ${_fmt.format(verse)} / ${_fmt.format(m.montantCotisation)} F',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.warning, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ])
            else if (auteur != null && auteur.isNotEmpty)
              Row(children: [
                const Icon(Icons.verified_rounded, size: 13, color: AppColors.success),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(auteur.startsWith('avance') ? 'Payé · $auteur' : 'Encaissé par $auteur',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w500)),
                ),
              ])
            else
              Text(details,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 108,
          height: 36,
          child: enCours
              ? const Center(
                  child: SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
              : paye
                  ? _PaidChip(onTap: () => _confirmerAnnulation(m))
                  : FilledButton(
                        onPressed: () => _encaisser(m),
                        // Appui long : encaisser un montant inférieur à la mise.
                        onLongPress: () => _autreMontant(m),
                        style: FilledButton.styleFrom(
                          backgroundColor: partiel ? AppColors.warning : AppColors.navy,
                          minimumSize: const Size(108, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        child: Text(partiel && !m.estJournalier
                            ? 'Compléter ${_fmt.format(m.montantCotisation - verse)}'
                            : 'Encaisser'),
                      ),
        ),
      ]),
    );
  }

  Widget _vide() {
    final toutPaye = _filtre == _Filtre.aEncaisser && _query.isEmpty;
    return EmptyState(
      icon: toutPaye ? Icons.task_alt_rounded : Icons.search_off_rounded,
      title: toutPaye ? 'Tout le monde a payé cette semaine.' : 'Aucun membre trouvé.',
      message: toutPaye ? null : 'Modifiez la recherche ou les filtres.',
    );
  }
}

/// Pastille « Payé » cliquable : ouvre l'annulation.
class _PaidChip extends StatelessWidget {
  final VoidCallback onTap;
  const _PaidChip({required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.success.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.success.withValues(alpha: 0.25)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.check_circle_rounded, size: 16, color: AppColors.success),
            SizedBox(width: 6),
            Text('Payé',
                style: TextStyle(
                    color: AppColors.success, fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _TontineChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TontineChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onTap(),
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          labelStyle: TextStyle(
              color: selected ? Colors.white : AppColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 12),
          side: BorderSide(color: selected ? AppColors.navy : AppColors.border),
        ),
      );
}


/// Saisie d'un montant libre : moins que la mise (partiel) ou plus (retards, puis avance).
class _MontantForm extends StatefulWidget {
  final int membreId;
  final int reste;
  final int retard;
  final int mise;
  final NumberFormat fmt;
  const _MontantForm({required this.membreId, required this.reste, required this.retard, required this.mise, required this.fmt});

  @override
  State<_MontantForm> createState() => _MontantFormState();
}

class _MontantFormState extends State<_MontantForm> {
  final _ctrl = TextEditingController();
  String? _erreur;
  // Le montant tapé pour ce membre est retrouvé si l'app est quittée avant de valider.
  static const _brouillon = Brouillon('encaissement');

  @override
  void initState() {
    super.initState();
    _brouillon.lire().then((b) {
      if (mounted && b != null && b['membre_id'] == widget.membreId && _ctrl.text.isEmpty) {
        setState(() => _ctrl.text = b['montant'] as String? ?? '');
      }
    });
    _ctrl.addListener(() => _brouillon.ecrire({'membre_id': widget.membreId, 'montant': _ctrl.text}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int? get _saisi => int.tryParse(_ctrl.text.replaceAll(RegExp(r'\D'), ''));

  Map<int, String> get _raccourcis {
    final r = widget.reste;
    final f = widget.fmt.format;
    return {
      for (final v in {500, 1000, r ~/ 2}.where((v) => v > 0 && v < r)) v: '${f(v)} F',
      r: 'Tout (${f(r)} F)',
      r + widget.mise: '+1 semaine (${f(r + widget.mise)} F)',
      r + 3 * widget.mise: '+3 semaines (${f(r + 3 * widget.mise)} F)',
    };
  }

  String? get _aide {
    final v = _saisi;
    if (v == null || v <= 0) return null;
    if (v < widget.reste) return 'Semaine partielle · reste ${widget.fmt.format(widget.reste - v)} F';
    if (v == widget.reste) return 'Semaine complète';
    final surplus = v - widget.reste;
    final enRetard = surplus < widget.retard ? surplus : widget.retard;
    return [
      if (enRetard > 0) '${widget.fmt.format(enRetard)} F sur les retards',
      if (surplus > enRetard) '${widget.fmt.format(surplus - enRetard)} F d\'avance',
    ].join(' · ');
  }

  void _valider() {
    final v = _saisi;
    if (v == null || v <= 0) {
      setState(() => _erreur = 'Saisissez un montant.');
      return;
    }
    _brouillon.effacer();
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in _raccourcis.entries)
            ActionChip(
              label: Text(e.value),
              backgroundColor: e.key > widget.reste ? AppColors.gold.withValues(alpha: 0.12) : null,
              side: e.key > widget.reste ? BorderSide(color: AppColors.gold.withValues(alpha: 0.6)) : null,
              avatar: e.key > widget.reste
                  ? const Icon(Icons.fast_forward_rounded, size: 16, color: AppColors.gold)
                  : null,
              onPressed: () => setState(() {
                _ctrl.text = '${e.key}';
                _erreur = null;
              }),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _valider(),
          onChanged: (_) => setState(() => _erreur = null),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: 'Montant versé',
            suffixText: 'F',
            errorText: _erreur,
            helperText: _aide,
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _valider,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Encaisser ce montant'),
        ),
      ]);
}


/// Bouton carré « réglages » à côté de la recherche ; point doré si un filtre est actif.
class _FiltreBouton extends StatelessWidget {
  final bool actif;
  final VoidCallback onTap;
  const _FiltreBouton({required this.actif, required this.onTap});

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: const SizedBox(
              width: 50,
              height: 50,
              child: Icon(Icons.tune_rounded, color: AppColors.navy, size: 22),
            ),
          ),
        ),
        if (actif)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: AppColors.gold,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surface, width: 1.5),
              ),
            ),
          ),
      ]);
}

/// Rappel du filtre en cours, avec croix pour l'effacer.
class _FiltreResume extends StatelessWidget {
  final String label;
  final VoidCallback? onClear;
  const _FiltreResume({required this.label, this.onClear});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(12, 6, onClear == null ? 12 : 6, 6),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.navy)),
          if (onClear != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onClear,
              customBorder: const CircleBorder(),
              child: const Icon(Icons.close_rounded, size: 16, color: AppColors.navy),
            ),
          ],
        ]),
      );
}

/// Ligne d'option à choix unique dans la feuille de filtres.
class _OptionLigne extends StatelessWidget {
  final String label;
  final String trailing;
  final bool selected;
  final VoidCallback onTap;
  const _OptionLigne({required this.label, required this.trailing, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? AppColors.navy : AppColors.textMuted, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: AppColors.text)),
            ),
            Text(trailing, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ]),
        ),
      );
}

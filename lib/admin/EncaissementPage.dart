import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'CotisationsPage.dart';

/// Encaissement de la semaine en cours : un seul geste par membre.
class EncaissementPage extends StatefulWidget {
  const EncaissementPage({super.key});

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
      _store.membres.where((m) => m.isActive && !m.aAbandonne).toList();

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
    final verse = montant ?? (m.montantCotisation - _store.montantPartiel(m.id, sem));
    setState(() => _enCours.add(m.id));
    try {
      final res = await ApiService().encaisser(membreId: m.id, numSemaine: sem, montant: montant);
      final id = res['id'] as int?;
      if (id != null) _store.saveCotisationId(m.id, sem, id);
      _store.appliquerVersement(m.id, sem, res);
      final reste = res['reste'] as int? ?? 0;
      _snackAnnulable(
          reste > 0
              ? '${m.nom} · ${_fmt.format(verse)} F versés · reste ${_fmt.format(reste)} F'
              : '${m.nom} · ${_fmt.format(verse)} F encaissés',
          () => _annuler(m, sem, motif: 'Annulation immédiate après saisie'));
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
      await ApiService().annulerCotisation(id, motif: ApiService().estPrincipal ? motif : null);
      _store.annulerLocal(m.id, sem);
      _snack('Encaissement de ${m.nom} annulé');
    } on ApiException catch (e) {
      _snack(e.firstError ?? e.message, error: true);
    } catch (_) {
      _snack('Impossible de joindre le serveur.', error: true);
    } finally {
      if (mounted) setState(() => _enCours.remove(m.id));
    }
  }

  Future<void> _choixMontant(Membre m) async {
    final reste = m.montantCotisation - _store.montantPartiel(m.id, _sem);
    final choix = await showFormSheet<String>(
      context: context,
      title: m.nom,
      subtitle: 'Semaine $_sem · reste à payer ${_fmt.format(reste)} F',
      builder: (ctx) => TileGroup(children: [
        ActionTile(
          icon: Icons.check_circle_outline_rounded,
          color: AppColors.success,
          title: 'Encaisser ${_fmt.format(reste)} F',
          subtitle: reste == m.montantCotisation ? 'Mise complète' : 'Complète la semaine',
          onTap: () => Navigator.pop(ctx, 'tout'),
        ),
        ActionTile(
          icon: Icons.timelapse_rounded,
          color: AppColors.warning,
          title: 'Autre montant',
          subtitle: 'Le membre verse moins que sa mise',
          onTap: () => Navigator.pop(ctx, 'partiel'),
        ),
      ]),
    );
    if (choix == 'tout') await _encaisser(m);
    if (choix == 'partiel') await _autreMontant(m);
  }

  Future<void> _autreMontant(Membre m) async {
    final reste = m.montantCotisation - _store.montantPartiel(m.id, _sem);
    final montant = await showFormSheet<int>(
      context: context,
      title: 'Autre montant',
      subtitle: '${m.nom} · reste à payer ${_fmt.format(reste)} F sur ${_fmt.format(m.montantCotisation)} F',
      builder: (_) => _MontantForm(reste: reste, fmt: _fmt),
    );
    if (montant != null) await _encaisser(m, montant: montant);
  }

  Future<void> _confirmerAnnulation(Membre m) async {
    final texte = '${m.nom} · semaine $_sem. La semaine repassera en « à encaisser ».';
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(msg)),
        ]),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(label: 'ANNULER', textColor: AppColors.gold, onPressed: annuler),
      ));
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

  Widget _filtres() {
    final tontines = [..._store.tontines]..sort((a, b) => a.montant.compareTo(b.montant));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppSearchField(
          hint: 'Nom ou téléphone',
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 12),
        _SegmentedFilter(
          segments: [
            for (final f in _Filtre.values)
              _Segment(
                label: switch (f) {
                  _Filtre.aEncaisser => 'À encaisser',
                  _Filtre.payes => 'Payés',
                  _Filtre.tous => 'Tous',
                },
                count: _compte(f),
                selected: _filtre == f,
                onTap: () => setState(() => _filtre = f),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Row(children: [
          Icon(Icons.touch_app_outlined, size: 14, color: AppColors.textMuted),
          SizedBox(width: 6),
          Text('Touchez un membre pour encaisser un autre montant',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
        if (tontines.isNotEmpty) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _TontineChip(
                label: 'Toutes tontines',
                selected: _tontineId == null,
                onTap: () => setState(() => _tontineId = null),
              ),
              for (final t in tontines)
                _TontineChip(
                  label: '${_fmt.format(t.montant)} F',
                  selected: _tontineId == t.id,
                  onTap: () => setState(() => _tontineId = t.id),
                ),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _ligne(Membre m) {
    final paye    = _store.aPayeSemaine(m.id, _sem);
    final partiel = _store.estPartiel(m.id, _sem);
    final verse   = _store.montantPartiel(m.id, _sem);
    final enCours = _enCours.contains(m.id);
    final auteur  = paye ? _store.encaissePar(m.id, _sem) : null;
    final details = [
      '${_fmt.format(m.montantCotisation)} F',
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
            else if (auteur != null)
              Row(children: [
                const Icon(Icons.verified_rounded, size: 13, color: AppColors.success),
                const SizedBox(width: 4),
                Expanded(
                  child: Text('Encaissé par $auteur',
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
                        child: Text(partiel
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

class _Segment {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  const _Segment({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });
}

/// Contrôle segmenté sobre avec compteur par segment.
class _SegmentedFilter extends StatelessWidget {
  final List<_Segment> segments;
  const _SegmentedFilter({required this.segments});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          for (final s in segments)
            Expanded(
              child: Material(
                color: s.selected ? AppColors.navy : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: s.onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Flexible(
                        child: Text(s.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: s.selected ? Colors.white : AppColors.text)),
                      ),
                      const SizedBox(width: 6),
                      Text('${s.count}',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: s.selected
                                  ? AppColors.gold
                                  : AppColors.textMuted)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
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


/// Saisie d'un montant partiel : raccourcis + champ libre, borné au reste dû.
class _MontantForm extends StatefulWidget {
  final int reste;
  final NumberFormat fmt;
  const _MontantForm({required this.reste, required this.fmt});

  @override
  State<_MontantForm> createState() => _MontantFormState();
}

class _MontantFormState extends State<_MontantForm> {
  final _ctrl = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<int> get _raccourcis {
    final r = widget.reste;
    return {500, 1000, r ~/ 2, r}.where((v) => v > 0 && v <= r).toList()..sort();
  }

  void _valider() {
    final v = int.tryParse(_ctrl.text.replaceAll(RegExp(r'\D'), ''));
    if (v == null || v <= 0) {
      setState(() => _erreur = 'Saisissez un montant.');
      return;
    }
    if (v > widget.reste) {
      setState(() => _erreur = 'Le reste à payer est de ${widget.fmt.format(widget.reste)} F.');
      return;
    }
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final v in _raccourcis)
            ActionChip(
              label: Text(v == widget.reste ? 'Tout (${widget.fmt.format(v)} F)' : '${widget.fmt.format(v)} F'),
              onPressed: () => setState(() {
                _ctrl.text = '$v';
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
          onChanged: (_) {
            if (_erreur != null) setState(() => _erreur = null);
          },
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: 'Montant versé',
            suffixText: 'F',
            errorText: _erreur,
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

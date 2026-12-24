import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import 'CotisationsPage.dart';

/// Encaissement de la semaine en cours : un seul geste par membre.
class EncaissementPage extends StatefulWidget {
  const EncaissementPage({super.key});

  @override
  State<EncaissementPage> createState() => _EncaissementPageState();
}

enum _Filtre { aEncaisser, payes, tous }

class _EncaissementPageState extends State<EncaissementPage> {
  static const _navy  = Color(0xFF0B1F44);
  static const _blue  = Color(0xFF1565C0);
  static const _gold  = Color(0xFFFFB300);
  static const _green = Color(0xFF2E7D32);
  static const _bg    = Color(0xFFF4F6FB);

  final _fmt = NumberFormat('#,###', 'fr_FR');
  final Set<int> _enCours = {};
  _Filtre _filtre = _Filtre.aEncaisser;
  int? _tontineId;
  String _query = '';

  TontineStore get _store => TontineStore();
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

  // ── Actions ───────────────────────────────────────────────

  Future<void> _encaisser(Membre m) async {
    final sem = _sem;
    setState(() => _enCours.add(m.id));
    try {
      final res = await ApiService().encaisser(membreId: m.id, numSemaine: sem);
      final id = res['id'] as int?;
      if (id != null) _store.saveCotisationId(m.id, sem, id);
      _store.encaisserLocal(m.id, sem);
      _snack('${m.nom} · ${_fmt.format(m.montantCotisation)} F encaissés', _green,
          annuler: () => _annuler(m, sem, motif: 'Annulation immédiate après saisie'));
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        _store.encaisserLocal(m.id, sem);
        _snack(e.message, Colors.orange.shade800);
      } else {
        _snack(e.firstError ?? e.message, Colors.red.shade700);
      }
    } catch (_) {
      _snack('Erreur réseau. Vérifiez votre connexion.', Colors.red.shade700);
    } finally {
      if (mounted) setState(() => _enCours.remove(m.id));
    }
  }

  Future<void> _annuler(Membre m, int sem, {String? motif}) async {
    final id = _store.getCotisationId(m.id, sem);
    if (id == null) {
      _snack("Rechargez la liste avant d'annuler.", Colors.red.shade700);
      return;
    }
    setState(() => _enCours.add(m.id));
    try {
      await ApiService().annulerCotisation(id, motif: ApiService().estPrincipal ? motif : null);
      _store.annulerLocal(m.id, sem);
      _snack('Encaissement de ${m.nom} annulé', Colors.blueGrey.shade700);
    } on ApiException catch (e) {
      _snack(e.firstError ?? e.message, Colors.red.shade700);
    } finally {
      if (mounted) setState(() => _enCours.remove(m.id));
    }
  }

  Future<void> _confirmerAnnulation(Membre m) async {
    final ctrl = TextEditingController();
    final principal = ApiService().estPrincipal;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Annuler le paiement de ${m.nom} ?'),
        content: principal
            ? TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Motif (obligatoire)'),
              )
            : const Text('La semaine repassera en « à encaisser ».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('NON')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800),
            onPressed: () {
              if (!principal || ctrl.text.trim().length >= 3) Navigator.pop(ctx, true);
            },
            child: const Text('OUI, ANNULER'),
          ),
        ],
      ),
    );
    final motif = ctrl.text.trim();
    ctrl.dispose();
    if (ok == true) await _annuler(m, _sem, motif: motif);
  }

  void _snack(String msg, Color color, {VoidCallback? annuler}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 4),
        action: annuler == null
            ? null
            : SnackBarAction(label: 'ANNULER', textColor: Colors.white, onPressed: annuler),
      ));
  }

  // ── Interface ─────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _store,
        builder: (context, _) => GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            backgroundColor: _bg,
            body: RefreshIndicator(
              onRefresh: _store.chargerMembres,
              child: CustomScrollView(slivers: [
                SliverToBoxAdapter(child: _entete()),
                SliverToBoxAdapter(child: _filtres()),
                if (_store.isLoading && _store.membres.isEmpty)
                  const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
                else if (_visibles.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _vide())
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList.builder(
                      itemCount: _visibles.length,
                      itemBuilder: (_, i) => _ligne(_visibles[i]),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );

  Widget _entete() {
    final actifs = _actifs;
    final payes  = actifs.where((m) => _store.aPayeSemaine(m.id, _sem)).toList();
    final total  = payes.fold<int>(0, (s, m) => s + m.montantCotisation);
    final ratio  = actifs.isEmpty ? 0.0 : payes.length / actifs.length;
    final date   = DateFormat('d MMMM', 'fr_FR').format(_store.dateDuSamedi(_sem));

    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 12, 12, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [_navy, _blue], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Encaissement',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('Semaine $_sem · samedi $date',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13)),
            ]),
          ),
          IconButton(
            tooltip: 'Historique & retards',
            icon: const Icon(Icons.history_rounded, color: Colors.white),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const CotisationsPage())),
          ),
        ]),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${payes.length}',
              style: const TextStyle(color: _gold, fontSize: 34, fontWeight: FontWeight.w800, height: 1)),
          Text(' / ${actifs.length} membres ont payé',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14)),
          const Spacer(),
          if (ApiService().estPrincipal)
            Text('${_fmt.format(total)} F',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 8,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation(_gold),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          style: const TextStyle(color: Colors.white),
          cursorColor: _gold,
          decoration: InputDecoration(
            hintText: 'Nom ou téléphone…',
            hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
            prefixIcon: Icon(Icons.search_rounded, color: Colors.white.withValues(alpha: 0.8)),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.12),
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
      ]),
    );
  }

  Widget _filtres() {
    final tontines = [..._store.tontines]..sort((a, b) => a.montant.compareTo(b.montant));

    Widget chip(String label, bool actif, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: actif,
            onSelected: (_) => onTap(),
            showCheckmark: false,
            selectedColor: _navy,
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
                color: actif ? Colors.white : _navy, fontWeight: FontWeight.w600, fontSize: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: actif ? _navy : Colors.grey.shade300)),
          ),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 0, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            chip('À encaisser', _filtre == _Filtre.aEncaisser,
                () => setState(() => _filtre = _Filtre.aEncaisser)),
            chip('Payés', _filtre == _Filtre.payes, () => setState(() => _filtre = _Filtre.payes)),
            chip('Tous', _filtre == _Filtre.tous, () => setState(() => _filtre = _Filtre.tous)),
          ]),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            chip('Toutes tontines', _tontineId == null, () => setState(() => _tontineId = null)),
            for (final t in tontines)
              chip('${_fmt.format(t.montant)} F', _tontineId == t.id,
                  () => setState(() => _tontineId = t.id)),
          ]),
        ),
      ]),
    );
  }

  Widget _ligne(Membre m) {
    final paye    = _store.aPayeSemaine(m.id, _sem);
    final enCours = _enCours.contains(m.id);
    final initiales = m.nom.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty)
        .take(2).map((p) => p[0]).join().toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: paye ? _green.withValues(alpha: 0.35) : Colors.transparent),
        boxShadow: [
          BoxShadow(color: _navy.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: m.tontineColor.withValues(alpha: 0.12),
            child: Text(initiales,
                style: TextStyle(color: m.tontineColor, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: _navy)),
              const SizedBox(height: 3),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                      color: m.tontineColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text('${_fmt.format(m.montantCotisation)} F',
                      style: TextStyle(
                          color: m.tontineColor, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(m.telephone,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                ),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          if (enCours)
            const SizedBox(
                width: 96, child: Center(child: SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))))
          else if (paye)
            TextButton.icon(
              onPressed: () => _confirmerAnnulation(m),
              icon: const Icon(Icons.check_circle_rounded, color: _green),
              label: const Text('Payé', style: TextStyle(color: _green, fontWeight: FontWeight.w700)),
            )
          else
            FilledButton(
              onPressed: () => _encaisser(m),
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                minimumSize: const Size(96, 44),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Encaisser', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    );
  }

  Widget _vide() => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(
            _filtre == _Filtre.aEncaisser ? Icons.celebration_rounded : Icons.search_off_rounded,
            size: 56,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 12),
          Text(
            _filtre == _Filtre.aEncaisser && _query.isEmpty
                ? 'Tout le monde a payé cette semaine.'
                : 'Aucun membre trouvé.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ]),
      );
}

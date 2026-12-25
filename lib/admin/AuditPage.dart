import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

/// Journal d'audit, réservé au principal : qui a fait quoi, quand.
class AuditPage extends StatefulWidget {
  const AuditPage({super.key});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

/// Familles d'actions proposées dans le filtre (préfixe envoyé à l'API).
const _types = <String, String>{
  'encaissement': 'Encaissements',
  'annulation': 'Annulations',
  'membre': 'Membres',
  'sanction': 'Sanctions',
  'distribution': 'Distributions',
  'depense': 'Dépenses',
  'prelevement': 'Prélèvements',
  'admin': 'Administrateurs',
  'connexion': 'Connexions',
};

class _AuditPageState extends State<AuditPage> {
  final _fmt = NumberFormat('#,###', 'fr_FR');
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _lignes = [];
  List<Map<String, dynamic>> _admins = [];

  int? _pageSuivante = 1;
  bool _chargement = false;
  String? _erreur;

  int? _adminId;
  String? _type;
  DateTimeRange? _periode;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _charger();
    });
    _recharger();
    ApiService().getAdmins().then((a) {
      if (mounted) setState(() => _admins = a.cast<Map<String, dynamic>>());
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _recharger() async {
    setState(() {
      _lignes.clear();
      _pageSuivante = 1;
      _erreur = null;
    });
    await _charger();
  }

  Future<void> _charger() async {
    if (_chargement || _pageSuivante == null) return;
    setState(() => _chargement = true);
    final jour = DateFormat('yyyy-MM-dd');
    try {
      final res = await ApiService().getAudit(
        page: _pageSuivante!,
        adminId: _adminId,
        type: _type,
        du: _periode == null ? null : jour.format(_periode!.start),
        au: _periode == null ? null : jour.format(_periode!.end),
      );
      setState(() {
        _lignes.addAll(((res['data'] as List?) ?? []).cast<Map<String, dynamic>>());
        _pageSuivante = res['page_suivante'] as int?;
      });
    } on ApiException catch (e) {
      setState(() => _erreur = e.message);
    } catch (_) {
      setState(() => _erreur = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  bool get _filtresActifs => _adminId != null || _type != null || _periode != null;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: "Journal d'audit",
          subtitle: 'Qui a fait quoi, et quand',
          actions: [
            AppBarAction(
              icon: _filtresActifs ? Icons.filter_alt_rounded : Icons.tune_rounded,
              tooltip: 'Filtres',
              onPressed: _ouvrirFiltres,
            ),
          ],
        ),
        body: RefreshIndicator(onRefresh: _recharger, child: _contenu()),
      );

  Widget _contenu() {
    if (_lignes.isEmpty && _chargement) return const Center(child: CircularProgressIndicator());
    if (_lignes.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 80),
        _erreur != null
            ? EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Chargement impossible',
                message: _erreur,
                actionLabel: 'Réessayer',
                onAction: _recharger)
            : EmptyState(
                icon: Icons.fact_check_outlined,
                title: 'Aucune action',
                message: _filtresActifs ? 'Aucune action ne correspond à ces filtres.' : null,
                actionLabel: _filtresActifs ? 'Effacer les filtres' : null,
                onAction: _filtresActifs ? _effacerFiltres : null),
      ]);
    }

    // Une section par jour.
    final items = <Widget>[];
    String? jourCourant;
    for (final l in _lignes) {
      final jour = l['date'] as String? ?? '';
      if (jour != jourCourant) {
        jourCourant = jour;
        items.add(SectionLabel(_libelleJour(jour)));
      }
      items.add(Padding(padding: const EdgeInsets.only(bottom: 8), child: _ligne(l)));
    }
    if (_pageSuivante != null) {
      items.add(const Padding(
          padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2))));
    }

    return ListView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: items,
    );
  }

  String _libelleJour(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    final aujourdhui = DateUtils.dateOnly(DateTime.now());
    if (DateUtils.isSameDay(d, aujourdhui)) return "Aujourd'hui";
    if (DateUtils.isSameDay(d, aujourdhui.subtract(const Duration(days: 1)))) return 'Hier';
    return DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(d);
  }

  Widget _ligne(Map<String, dynamic> l) {
    final style = _style(l['action'] as String? ?? '');
    final montant = l['montant'] as int?;
    final admin = l['admin'] as String? ?? 'Système';

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      onTap: () => _detail(l),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBadge(icon: style.icone, color: style.couleur, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(
              TextSpan(children: [
                TextSpan(text: admin, style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' ${style.verbe}'),
              ]),
              style: const TextStyle(fontSize: 14, color: AppColors.text),
            ),
            const SizedBox(height: 2),
            Text(l['libelle'] as String? ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(l['heure'] as String? ?? '',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          if (montant != null) ...[
            const SizedBox(height: 4),
            Text('${_fmt.format(montant)} F',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: style.couleur)),
          ],
        ]),
      ]),
    );
  }

  void _detail(Map<String, dynamic> l) {
    final style = _style(l['action'] as String? ?? '');
    final details = (l['details'] as Map?)?.cast<String, dynamic>() ?? {};
    final changements = (details['changements'] as Map?)?.cast<String, dynamic>() ?? {};

    showFormSheet<void>(
      context: context,
      title: '${l['admin'] ?? 'Système'} ${style.verbe}',
      subtitle: '${_libelleJour(l['date'] as String? ?? '')} à ${l['heure'] ?? ''}',
      builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppCard(
          color: AppColors.background,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l['libelle'] as String? ?? '',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            if (l['montant'] != null) ...[
              const SizedBox(height: 6),
              Text('${_fmt.format(l['montant'])} F',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: style.couleur)),
            ],
          ]),
        ),
        if (details['motif'] != null) ...[
          const SectionLabel('Motif'),
          AppCard(child: Text('${details['motif']}')),
        ],
        if (changements.isNotEmpty) ...[
          const SectionLabel('Modifications'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final e in changements.entries)
                _Changement(champ: e.key, avant: (e.value as List?)?.first, apres: (e.value as List?)?.last),
            ]),
          ),
        ],
      ]),
    );
  }

  Future<void> _ouvrirFiltres() async {
    var adminId = _adminId;
    var type = _type;
    var periode = _periode;

    final ok = await showFormSheet<bool>(
      context: context,
      title: 'Filtres',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionLabel('Administrateur'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(
                label: const Text('Tous'),
                selected: adminId == null,
                onSelected: (_) => setSheet(() => adminId = null)),
            for (final a in _admins)
              ChoiceChip(
                  label: Text('${a['nom']}'),
                  selected: adminId == a['id'],
                  onSelected: (_) => setSheet(() => adminId = a['id'] as int?)),
          ]),
          const SectionLabel('Action'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(
                label: const Text('Toutes'),
                selected: type == null,
                onSelected: (_) => setSheet(() => type = null)),
            for (final e in _types.entries)
              ChoiceChip(
                  label: Text(e.value),
                  selected: type == e.key,
                  onSelected: (_) => setSheet(() => type = e.key)),
          ]),
          const SectionLabel('Période'),
          OutlinedButton.icon(
            icon: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(periode == null
                ? 'Toutes les dates'
                : '${DateFormat('d MMM', 'fr_FR').format(periode!.start)} au ${DateFormat('d MMM yyyy', 'fr_FR').format(periode!.end)}'),
            onPressed: () async {
              final p = await showDateRangePicker(
                context: ctx2,
                firstDate: DateTime(2026),
                lastDate: DateTime.now(),
                initialDateRange: periode,
                locale: const Locale('fr', 'FR'),
              );
              if (p != null) setSheet(() => periode = p);
            },
          ),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setSheet(() {
                  adminId = null;
                  type = null;
                  periode = null;
                }),
                child: const Text('Réinitialiser'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton(onPressed: () => Navigator.pop(ctx2, true), child: const Text('Appliquer')),
            ),
          ]),
        ]),
      ),
    );
    if (ok == true) {
      _adminId = adminId;
      _type = type;
      _periode = periode;
      _recharger();
    }
  }

  void _effacerFiltres() {
    _adminId = null;
    _type = null;
    _periode = null;
    _recharger();
  }

  ({IconData icone, Color couleur, String verbe}) _style(String action) => switch (action) {
        'encaissement' => (icone: Icons.payments_rounded, couleur: AppColors.success, verbe: 'a encaissé'),
        'annulation' => (icone: Icons.undo_rounded, couleur: AppColors.danger, verbe: 'a annulé un versement'),
        'connexion' => (icone: Icons.login_rounded, couleur: AppColors.navyLight, verbe: "s'est connecté"),
        'membre.cree' => (icone: Icons.person_add_alt_1_rounded, couleur: AppColors.navy, verbe: 'a inscrit un membre'),
        'membre.modifie' => (icone: Icons.edit_rounded, couleur: AppColors.navy, verbe: 'a modifié un membre'),
        'membre.supprime' => (icone: Icons.person_remove_rounded, couleur: AppColors.danger, verbe: 'a supprimé un membre'),
        'membre.abandonne' => (icone: Icons.logout_rounded, couleur: AppColors.danger, verbe: 'a enregistré un abandon'),
        'membre.desactive' => (icone: Icons.pause_circle_outline_rounded, couleur: AppColors.warning, verbe: 'a désactivé un membre'),
        'membre.reactive' => (icone: Icons.play_circle_outline_rounded, couleur: AppColors.success, verbe: 'a réactivé un membre'),
        'sanction.creee' => (icone: Icons.gavel_rounded, couleur: const Color(0xFF5B3E8A), verbe: 'a appliqué une sanction'),
        'sanction.payee' => (icone: Icons.task_alt_rounded, couleur: AppColors.success, verbe: 'a encaissé une sanction'),
        'sanction.supprimee' => (icone: Icons.gavel_rounded, couleur: AppColors.danger, verbe: 'a supprimé une sanction'),
        'distribution.creee' => (icone: Icons.account_balance_wallet_rounded, couleur: AppColors.navyLight, verbe: 'a fait une distribution'),
        'depense.creee' => (icone: Icons.receipt_long_rounded, couleur: AppColors.danger, verbe: 'a enregistré une dépense'),
        'depense.modifiee' => (icone: Icons.receipt_long_rounded, couleur: AppColors.warning, verbe: 'a modifié une dépense'),
        'depense.supprimee' => (icone: Icons.receipt_long_rounded, couleur: AppColors.danger, verbe: 'a supprimé une dépense'),
        'prelevement.cree' => (icone: Icons.workspace_premium_rounded, couleur: AppColors.warning, verbe: 'a prélevé la mise'),
        'admin.cree' => (icone: Icons.manage_accounts_rounded, couleur: AppColors.navy, verbe: 'a créé un administrateur'),
        'admin.desactive' => (icone: Icons.block_rounded, couleur: AppColors.danger, verbe: 'a désactivé un administrateur'),
        'admin.reactive' => (icone: Icons.verified_user_rounded, couleur: AppColors.success, verbe: 'a réactivé un administrateur'),
        'admin.mot_de_passe' => (icone: Icons.key_rounded, couleur: AppColors.navy, verbe: 'a changé un mot de passe'),
        _ => (icone: Icons.history_rounded, couleur: AppColors.textMuted, verbe: 'a modifié des données'),
      };
}

/// Ligne « champ : avant → après » du détail d'une modification.
class _Changement extends StatelessWidget {
  final String champ;
  final Object? avant;
  final Object? apres;
  const _Changement({required this.champ, this.avant, this.apres});

  String _texte(Object? v) => v == null || '$v'.isEmpty ? 'vide' : '$v';

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(champ.replaceAll('_', ' '),
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Row(children: [
            Flexible(
              child: Text(_texte(avant),
                  style: const TextStyle(
                      fontSize: 14, color: AppColors.danger, decoration: TextDecoration.lineThrough)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.east_rounded, size: 16, color: AppColors.textMuted),
            ),
            Flexible(
              child: Text(_texte(apres),
                  style: const TextStyle(fontSize: 14, color: AppColors.success, fontWeight: FontWeight.w600)),
            ),
          ]),
        ]),
      );
}

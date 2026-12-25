import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with SingleTickerProviderStateMixin {

  Map<String, dynamic>? _data;
  bool    _isLoading = true;
  String? _error;

  // GUARD 1 : un seul chargement par montage du widget
  bool _hasLoaded = false;

  // GUARD 2 : une seule redirection vers /login possible
  bool _isNavigatingToLogin = false;

  late AnimationController _animCtrl;
  late Animation<double>   _fadeAnim;

  // ── Dates locales ─────────────────────────────────────────
  DateTime get _premierSamediJanvier {
    final a    = DateTime.now().year;
    final jan1 = DateTime(a, 1, 1);
    final j    = (DateTime.saturday - jan1.weekday + 7) % 7;
    return jan1.add(Duration(days: j));
  }

  DateTime _dateDuSamedi(int s) =>
      _premierSamediJanvier.add(Duration(days: (s - 1) * 7));

  int get _semaineCourante {
    final debut = _premierSamediJanvier;
    final now   = DateTime.now();
    if (now.isBefore(debut)) return 1;
    return ((now.difference(debut).inDays) ~/ 7 + 1).clamp(1, 52);
  }

  DateTime get _prochainSamedi {
    final now = DateTime.now();
    final d   = (DateTime.saturday - now.weekday + 7) % 7;
    return d == 0 ? now.add(const Duration(days: 7)) : now.add(Duration(days: d));
  }

  bool   get _estSamediAujourdhui => DateTime.now().weekday == DateTime.saturday;
  String get _dateSamediCourant   => DateFormat('dd/MM/yyyy').format(_dateDuSamedi(_semaineCourante));
  String get _dateSamediSuivant   => DateFormat('dd/MM/yyyy').format(_prochainSamedi);

  int safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);

    // postFrameCallback : attend la fin du premier rendu avant de charger.
    // Évite que _charger() parte avant que le token soit stable en mémoire
    // (cas où d'autres pages de l'IndexedStack font des appels simultanés).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_hasLoaded) _charger();
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  // ── Chargement — protégé contre re-entrance et double redirect ──
  Future<void> _charger({bool forceReload = false}) async {
    // Ne relance pas si déjà en cours (sauf refresh explicite)
    if (_isLoading && _hasLoaded && !forceReload) return;
    if (!mounted) return;

    // Vérifier que le token existe AVANT l'appel API
    final token = await ApiService().getToken();
    if (token == null || token.isEmpty) {
      _redirectLogin();
      return;
    }

    setState(() { _isLoading = true; _error = null; });

    try {
      final res = await ApiService().getDashboard();
      if (!mounted) return;

      setState(() {
        _data      = res;
        _hasLoaded = true;
      });
      _animCtrl.forward(from: 0);

    } on ApiException catch (e) {
      if (!mounted) return;

      if (e.isUnauthorized) {
        // GUARD 2 en action : une seule redirection possible
        _redirectLogin();
        return;
      }
      setState(() { _error = e.message; _hasLoaded = true; });

    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'Erreur réseau'; _hasLoaded = true; });

    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Redirect sécurisée ─────────────────────────────────────
  void _redirectLogin() {
    if (_isNavigatingToLogin || !mounted) return;
    _isNavigatingToLogin = true;
    // Reset du store avant de partir
    TontineStore().reset();
    ApiService().clearToken();
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  // ── Rafraîchissement manuel ────────────────────────────────
  Future<void> _rafraichir() => _charger(forceReload: true);

  // ── BUILD ─────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppTopBar(
        title: 'Tableau de bord',
        subtitle: 'Vue d\'ensemble de la tontine',
        showBack: false,
        actions: [
          _isLoading
              ? const Padding(
                  padding: EdgeInsets.only(left: 6, right: 8),
                  child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                )
              : AppBarAction(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Actualiser',
                  onPressed: _rafraichir,
                ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.navy,
        onRefresh: _rafraichir,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppColors.navy))
            : _error != null
                ? _buildError()
                : _buildBody(context),
      ),
    );
  }

  // ── CORPS ─────────────────────────────────────────────────
  Widget _buildBody(BuildContext context) {
    final fmt  = NumberFormat('#,###', 'fr_FR');
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator(color: AppColors.navy));

    final m        = (data['membres']  as Map?) ?? {};
    final total    = safeInt(m['total']);
    final actifs   = safeInt(m['actifs']);
    final inactifs = safeInt(m['inactifs']);
    final abandons = safeInt(m['abandonnes']);

    final cs       = (data['cotisations_semaine'] as Map?) ?? {};
    final nbPayes  = safeInt(cs['payes']);
    final nbRetard = safeInt(cs['retard']);
    final collecte = safeInt(cs['collecte']);

    final t             = (data['totaux'] as Map?) ?? {};
    final cots          = safeInt(t['cotisations']);
    final distrs        = safeInt(t['distributions']);
    final sanctEncaisse = safeInt(t['sanctions_encaisse']);
    final sanctAttente  = safeInt(t['sanctions_en_attente']);

    String f(int v) => '${fmt.format(v)} F';

    return FadeTransition(
      opacity: _fadeAnim,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          _buildHero(collecte: collecte, nbPayes: nbPayes, nbRetard: nbRetard, actifs: actifs, f: f),
          const SizedBox(height: 12),
          _buildCalendrier(),

          const SectionLabel('Collecte de la semaine'),
          StatGrid(columns: 3, children: [
            StatTile(value: '$nbPayes', label: 'Payés',
                icon: Icons.check_circle_outline_rounded, color: AppColors.success),
            StatTile(value: '$nbRetard', label: 'En retard',
                icon: Icons.schedule_rounded, color: AppColors.danger),
            StatTile(value: f(collecte), label: 'Collecté',
                icon: Icons.savings_outlined, color: AppColors.navy),
          ]),

          const SectionLabel('Membres'),
          StatGrid(children: [
            StatTile(value: '$total', label: 'Total membres',
                icon: Icons.groups_outlined, color: AppColors.navy),
            StatTile(value: '$actifs', label: 'Membres actifs',
                icon: Icons.how_to_reg_outlined, color: AppColors.success),
            StatTile(value: '$inactifs', label: 'Membres inactifs',
                icon: Icons.pause_circle_outline_rounded, color: AppColors.textMuted),
            StatTile(value: '$abandons', label: 'Abandons',
                icon: Icons.person_off_outlined, color: AppColors.warning),
          ]),

          const SectionLabel('Bilan financier'),
          StatGrid(children: [
            StatTile(value: f(cots), label: 'Total cotisations',
                icon: Icons.south_west_rounded, color: AppColors.success),
            StatTile(value: f(distrs), label: 'Total distributions',
                icon: Icons.north_east_rounded, color: AppColors.navy),
          ]),

          const SectionLabel('Sanctions'),
          StatGrid(children: [
            StatTile(value: f(sanctEncaisse), label: 'Sanctions payées',
                icon: Icons.task_alt_rounded, color: AppColors.success),
            StatTile(value: f(sanctAttente), label: 'Sanctions en attente',
                icon: Icons.hourglass_empty_rounded, color: AppColors.danger),
          ]),

          const SectionLabel('Bénéfices et dépenses'),
          StatGrid(children: [
            StatTile(value: f(safeInt(data['benefices']?['total'])), label: 'Bénéfices 52 sem.',
                icon: Icons.trending_up_rounded, color: AppColors.gold),
            StatTile(value: f(safeInt(data['depenses']?['total'])), label: 'Total dépenses',
                icon: Icons.receipt_long_outlined, color: AppColors.danger),
          ]),

          const SizedBox(height: 24),
          Center(child: Text(
            'Mise à jour à ${TimeOfDay.now().format(context)}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          )),
        ]),
      ),
    );
  }

  // ── EN-TÊTE : COLLECTE DE LA SEMAINE ──────────────────────
  Widget _buildHero({
    required int collecte,
    required int nbPayes,
    required int nbRetard,
    required int actifs,
    required String Function(int) f,
  }) {
    final attendus = nbPayes + nbRetard > 0 ? nbPayes + nbRetard : actifs;
    final ratio = attendus > 0 ? (nbPayes / attendus).clamp(0.0, 1.0) : 0.0;
    return HeroCard(
      label: 'Semaine $_semaineCourante · samedi $_dateSamediCourant',
      value: f(collecte),
      caption: 'Collecté cette semaine',
      icon: Icons.account_balance_outlined,
      footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('$nbPayes sur $attendus membres ont payé',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ),
          Text('${(ratio * 100).toStringAsFixed(0)} %',
              style: const TextStyle(
                  color: AppColors.gold, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            backgroundColor: Colors.white.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
          ),
        ),
      ]),
    );
  }

  // ── CALENDRIER DE L'ANNÉE ─────────────────────────────────
  Widget _buildCalendrier() {
    final pct = _semaineCourante / 52.0;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(
            icon: _estSamediAujourdhui ? Icons.event_available_outlined : Icons.event_outlined,
            color: _estSamediAujourdhui ? AppColors.success : AppColors.navy,
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                _estSamediAujourdhui ? 'Journée de collecte' : 'Prochain samedi',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 2),
              Text(
                _estSamediAujourdhui ? 'Aujourd\'hui' : _dateSamediSuivant,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text),
              ),
            ]),
          ),
          StatusPill(
            label: 'Semaine $_semaineCourante / 52',
            color: AppColors.navy,
          ),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 4,
            backgroundColor: AppColors.border,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.navy),
          ),
        ),
        const SizedBox(height: 6),
        Text('${(pct * 100).toStringAsFixed(0)} % de l\'année écoulée',
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
      ]),
    );
  }

  // ── ERREUR ────────────────────────────────────────────────
  Widget _buildError() => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Tableau de bord indisponible',
              message: _error,
              actionLabel: 'Réessayer',
              onAction: _rafraichir,
            ),
          ),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'DashboardContent.dart';

class DashboardPage extends StatefulWidget {
  /// Bascule vers un onglet de la barre de navigation (1 Membres, 2 Encaisser, 3 Distributions).
  final ValueChanged<int>? onOuvrirOnglet;
  const DashboardPage({super.key, this.onOuvrirOnglet});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _data;
  int? _caisseDuJour;
  bool _isLoading = true;
  String? _error;

  // GUARD 1 : un seul chargement par montage du widget
  bool _hasLoaded = false;

  // GUARD 2 : une seule redirection vers /login possible
  bool _isNavigatingToLogin = false;

  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  // ── Dates locales ─────────────────────────────────────────
  DateTime get _premierSamediJanvier {
    final a = DateTime.now().year;
    final jan1 = DateTime(a, 1, 1);
    final j = (DateTime.saturday - jan1.weekday + 7) % 7;
    return jan1.add(Duration(days: j));
  }

  int get _semaineCourante {
    final debut = _premierSamediJanvier;
    final now = DateTime.now();
    if (now.isBefore(debut)) return 1;
    return ((now.difference(debut).inDays) ~/ 7 + 1).clamp(1, 52);
  }

  DateTime get _prochainSamedi {
    final now = DateTime.now();
    final d = (DateTime.saturday - now.weekday + 7) % 7;
    return d == 0
        ? now.add(const Duration(days: 7))
        : now.add(Duration(days: d));
  }

  bool get _estSamediAujourdhui => DateTime.now().weekday == DateTime.saturday;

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
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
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

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await ApiService().getDashboard();
      if (!mounted) return;
      _chargerCaisse();

      setState(() {
        _data = res;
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
      setState(() {
        _error = e.message;
        _hasLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Erreur réseau';
        _hasLoaded = true;
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // La caisse du jour est secondaire : son échec ne bloque pas l'accueil.
  Future<void> _chargerCaisse() async {
    try {
      final c = await ApiService().getCaisse(
        DateFormat('yyyy-MM-dd').format(DateTime.now()),
      );
      if (mounted) setState(() => _caisseDuJour = safeInt(c['total']));
    } catch (_) {}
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
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: RefreshIndicator(
          edgeOffset: MediaQuery.paddingOf(context).top,
          color: AppColors.navy,
          onRefresh: _rafraichir,
          child:
              _isLoading && _data == null
                  ? const Center(
                    child: CircularProgressIndicator(color: AppColors.navy),
                  )
                  : _error != null && _data == null
                  ? _buildError()
                  : FadeTransition(
                    opacity: _fadeAnim,
                    child: ValueListenableBuilder<String>(
                      valueListenable: ApiService().nomAdminListenable,
                      builder:
                          (context, nom, _) => DashboardContent(
                            data: _data ?? const {},
                            nomAdmin: nom,
                            caisseDuJour: _caisseDuJour,
                            semaine: _semaineCourante,
                            joursAvantSamedi:
                                _estSamediAujourdhui
                                    ? 0
                                    : _prochainSamedi
                                            .difference(DateTime.now())
                                            .inDays +
                                        1,
                            actualisation: _isLoading,
                            onActualiser: _rafraichir,
                            onOnglet: widget.onOuvrirOnglet,
                          ),
                    ),
                  ),
        ),
      ),
    );
  }

  // ── ERREUR ────────────────────────────────────────────────
  Widget _buildError() => LayoutBuilder(
    builder:
        (context, constraints) => SingleChildScrollView(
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

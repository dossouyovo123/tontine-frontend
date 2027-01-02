import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import '../Core/Tontine_store.dart';
import 'package:intl/intl.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';
import 'LoginPage.dart';
import 'SplashPage.dart';
import 'ChangePasswordPage.dart';
import 'admin/DashboardPage.dart';
import 'admin/MembresPage.dart';
import 'admin/DistributionsPage.dart';
import 'admin/Soldes.dart';
import 'admin/Sanctions.dart';
import'admin/DepensesPage.dart';
import'admin/BeneficePage.dart';
import 'admin/AdminsPage.dart';
import 'admin/AuditPage.dart';
import 'admin/CaissePage.dart';
import 'admin/PointSamediPage.dart';
import 'admin/EncaissementPage.dart';
// ============================================================
// MAIN
// ============================================================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor:          Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const TontineAdminApp());
}

final _navigateur = GlobalKey<NavigatorState>();
final _messages = GlobalKey<ScaffoldMessengerState>();

/// Le serveur a refusé le jeton (1 h sans activité) : on vide les données et on revient à la connexion.
void _sessionExpiree() {
  TontineStore().reset();
  _navigateur.currentState?.pushNamedAndRemoveUntil('/login', (_) => false);
  _messages.currentState?.showSnackBar(
      const SnackBar(content: Text('Session expirée après une heure sans activité. Reconnectez-vous.')));
}

Widget _connexion(BuildContext _) => const LoginPage();

Future<WidgetBuilder?> _reprendreSession() async => switch (await ApiService().reprendreSession()) {
      '/main' => (_) => const MainNavigation(),
      '/changer-mot-de-passe' => (_) => const ChangePasswordPage(),
      _ => null,
    };

class TontineAdminApp extends StatelessWidget {
  const TontineAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    ApiService().onSessionExpiree = _sessionExpiree;
    return ChangeNotifierProvider<TontineStore>.value(
      value: TontineStore(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigateur,
        scaffoldMessengerKey: _messages,
        title: 'J-solution',
        theme: AppTheme.light,
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: [FermeClavierObserver()],
        initialRoute: '/',
        routes: {
          '/': (_) => const SplashPage(suivante: _connexion, reprise: _reprendreSession),
          '/login': (_) => const LoginPage(),
          '/main':  (_) => const MainNavigation(),
          '/changer-mot-de-passe': (_) => const ChangePasswordPage(),
        },
      ),
    );
  }
}

// ============================================================
// APP BAR RÉUTILISABLE
// ============================================================

class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String        title;
  final bool          showBackButton;
  final List<Widget>? actions;

  const CustomAppBar({
    super.key,
    required this.title,
    this.showBackButton = false,
    this.actions,
  });

  @override
  Widget build(BuildContext context) =>
      AppTopBar(title: title, showBack: showBackButton, actions: actions);

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 4);
}

// ============================================================
// NAVIGATION PRINCIPALE
// ============================================================

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});
  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    // ✅ Un seul appel chargerMembres(), via postFrameCallback pour ne pas
    // bloquer le premier rendu. LoginPage n'en appelle plus un second.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (TontineStore().membres.isEmpty) {
        TontineStore().chargerMembres();
      }
    });
  }

  // Mêmes onglets pour tous : le second admin consulte, seules les actions restent au principal.
  late final List<Widget> _pages = [
    DashboardPage(onOuvrirOnglet: (i) => setState(() => _currentIndex = i)),
    const MembresPage(), const EncaissementPage(), const DistributionsPage(), const AdminMoreMenu(),
  ];

  static const _items = <NavItem>[
    NavItem(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Accueil'),
    NavItem(Icons.groups_outlined, Icons.groups_rounded, 'Membres'),
    NavItem(Icons.payments_outlined, Icons.payments_rounded, 'Encaisser'),
    NavItem(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Distributions'),
    NavItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Plus'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _currentIndex, children: _pages),
    bottomNavigationBar: FloatingNavBar(
      currentIndex: _currentIndex,
      onTap: (i) => setState(() => _currentIndex = i),
      items: _items,
    ),
  );
}

// ============================================================
// MENU "PLUS" ADMIN
// ============================================================

class AdminMoreMenu extends StatelessWidget {
  const AdminMoreMenu({super.key});

  void _ouvrir(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final principal = ApiService().estPrincipal;
    return Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        _ProfileHeader(principal: principal),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionLabel('Pilotage'),
            TileGroup(children: [
              if (principal) ...[
                ActionTile(
                    icon: Icons.point_of_sale_rounded,
                    color: AppColors.success,
                    title: 'Caisse du jour',
                    subtitle: 'Encaissements par administrateur',
                    onTap: () => _ouvrir(context, const CaissePage())),
                ActionTile(
                    icon: Icons.manage_accounts_rounded,
                    title: 'Administrateurs',
                    subtitle: 'Comptes, rôles et accès',
                    onTap: () => _ouvrir(context, const AdminsPage())),
              ],
              ActionTile(
                  icon: Icons.event_available_rounded,
                  color: AppColors.success,
                  title: 'Point du samedi',
                  subtitle: 'Qui a cotisé, qui est sanctionné',
                  onTap: () => _ouvrir(context, const PointSamediPage())),
              ActionTile(
                  icon: Icons.account_balance_rounded,
                  color: AppColors.gold,
                  title: 'Soldes des membres',
                  subtitle: 'Qui doit à la tontine, à qui elle doit',
                  onTap: () => _ouvrir(context, const SoldesPage())),
              if (principal)
                ActionTile(
                    icon: Icons.fact_check_rounded,
                    color: AppColors.navyLight,
                    title: "Journal d'audit",
                    subtitle: 'Qui a fait quoi, et quand',
                    onTap: () => _ouvrir(context, const AuditPage())),
            ]),
            const SectionLabel('Opérations'),
            TileGroup(children: [
              if (principal) ...[
                ActionTile(
                    icon: Icons.gavel_rounded,
                    color: const Color(0xFF5B3E8A),
                    title: 'Sanctions',
                    subtitle: 'Appliquer une amende',
                    onTap: () => _ouvrir(context, const SanctionsPage())),
                ActionTile(
                    icon: Icons.receipt_long_rounded,
                    color: AppColors.danger,
                    title: 'Dépenses',
                    subtitle: 'Enregistrer et suivre les dépenses',
                    onTap: () => _ouvrir(context, const DepensesGestionPage())),
              ],
              ActionTile(
                  icon: Icons.workspace_premium_rounded,
                  color: AppColors.warning,
                  title: 'Bénéfices',
                  subtitle: 'Prélèvements par cycle',
                  onTap: () => _ouvrir(context, const BeneficePage())),
            ]),
            const SectionLabel('Historiques'),
            TileGroup(children: [
              ActionTile(
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.navyLight,
                  title: 'Distributions',
                  subtitle: 'Reçus et montants versés',
                  onTap: () => _ouvrir(context, const HistoriqueDistributionsPage())),
              ActionTile(
                  icon: Icons.assignment_late_rounded,
                  color: const Color(0xFF5B3E8A),
                  title: 'Sanctions',
                  subtitle: 'Amendes payées et impayées',
                  onTap: () => _ouvrir(context, const HistoriqueSanctionsPage())),
              ActionTile(
                  icon: Icons.receipt_rounded,
                  color: AppColors.danger,
                  title: 'Dépenses',
                  subtitle: 'Toutes les dépenses enregistrées',
                  onTap: () => _ouvrir(context, const HistoriqueDepensesPage())),
            ]),
            const SectionLabel('Mon compte'),
            TileGroup(children: [
              if (!principal)
                ActionTile(
                    icon: Icons.point_of_sale_rounded,
                    color: AppColors.success,
                    title: 'Ma caisse du jour',
                    subtitle: 'Total de mes encaissements',
                    onTap: () => _ouvrir(context, const CaissePage())),
              ActionTile(
                  icon: Icons.badge_rounded,
                  title: 'Profil',
                  subtitle: 'Informations personnelles et sécurité',
                  onTap: () => _ouvrir(context, const ProfilAdminPage())),
              ActionTile(
                  icon: Icons.logout_rounded,
                  color: AppColors.danger,
                  title: 'Se déconnecter',
                  trailing: const SizedBox(),
                  onTap: () => _deconnecter(context)),
            ]),
            const SizedBox(height: 24),
            const Center(
              child: Text('J-solution · V2',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted, letterSpacing: 0.6)),
            ),
          ]),
        ),
      ]),
    );
  }

  Future<void> _deconnecter(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text('Vous devrez saisir à nouveau vos identifiants.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    // Ordre imposé : révocation du token, reset du store, puis navigation.
    await ApiService().logout();
    TontineStore().reset();
    if (context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  final bool principal;
  const _ProfileHeader({required this.principal});

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 20, 20, 24),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [AppColors.navyDark, AppColors.navy],
        begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Row(children: [
      Container(
        width: 52, height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.gold, width: 1.5),
        ),
        child: const Icon(Icons.person_rounded, color: Colors.white, size: 28),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Espace administrateur',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          StatusPill(
            label: principal ? 'Administrateur principal' : 'Administrateur',
            color: AppColors.gold,
            icon: principal ? Icons.workspace_premium_rounded : Icons.verified_user_rounded,
          ),
        ]),
      ),
    ]),
  );
}

// ============================================================
// HISTORIQUE DISTRIBUTIONS — API
// ============================================================

class HistoriqueDistributionsPage extends StatefulWidget {
  const HistoriqueDistributionsPage({super.key});
  @override
  State<HistoriqueDistributionsPage> createState() =>
      _HistoriqueDistributionsPageState();
}

class _HistoriqueDistributionsPageState
    extends State<HistoriqueDistributionsPage> {
  String _searchQuery = '';
  List<Map<String, dynamic>> _distributions = [];
  bool    _isLoading = true;
  String? _error;

  static final int _anneeCourante = DateTime.now().year;
  static final int _premiereAnnee = _anneeCourante - 5;
  int _annee = _anneeCourante;

  @override
  void initState() { super.initState(); _charger(); }

  void _changerAnnee(int annee) {
    if (annee == _annee || _isLoading) return;
    setState(() { _annee = annee; _distributions = []; });
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res  = await ApiService().getDistributions(annee: _annee);
      final data = (res['data'] as List?) ?? [];
      setState(() => _distributions = data.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered => _distributions.where((d) =>
      (d['membre']?['nom'] ?? '').toString().toLowerCase()
          .contains(_searchQuery.toLowerCase())).toList();

  int get _total =>
      _distributions.fold(0, (s, d) => s + (d['montant'] as int? ?? 0));

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,###', 'fr_FR');
    final n = _distributions.length;
    return Scaffold(
      appBar: AppTopBar(
        title: 'Historique des distributions',
        subtitle: _isLoading ? null : '$n distribution${n > 1 ? 's' : ''}',
        actions: [AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger)],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          YearSelector(
            annee: _annee,
            min: _premiereAnnee,
            max: _anneeCourante,
            onChanged: _changerAnnee,
          ),
          const SizedBox(height: 16),
          HeroCard(
            label: 'Total distribué · $_annee',
            value: '${fmt.format(_total)} CFA',
            caption: '$n remise${n > 1 ? 's' : ''} en $_annee',
            icon: Icons.account_balance_wallet_outlined,
          ),
          const SizedBox(height: 16),
          AppSearchField(
            hint: 'Rechercher un bénéficiaire',
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 8),
          ..._liste(fmt),
        ]),
      ),
    );
  }

  List<Widget> _liste(NumberFormat fmt) {
    if (_isLoading) {
      return const [Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))];
    }
    if (_error != null) {
      return [
        EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Chargement impossible',
            message: _error,
            actionLabel: 'Réessayer',
            onAction: _charger),
      ];
    }
    if (_filtered.isEmpty) {
      return const [
        EmptyState(icon: Icons.search_off_rounded, title: 'Aucune distribution trouvée'),
      ];
    }
    return [
      SectionLabel('Versements',
          trailing: Text('${_filtered.length}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
      for (final d in _filtered)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _HistoryRow(
            nom: (d['membre']?['nom'] ?? '—').toString(),
            ligne: 'Remis le ${_dateFr((d['date_distribution'] ?? '').toString())}',
            note: (d['note'] ?? '').toString(),
            montant: d['montant'] as int? ?? 0,
          ),
        ),
    ];
  }
}

// ============================================================
// HISTORIQUE SANCTIONS — API
// ============================================================

class HistoriqueSanctionsPage extends StatefulWidget {
  const HistoriqueSanctionsPage({super.key});
  @override
  State<HistoriqueSanctionsPage> createState() =>
      _HistoriqueSanctionsPageState();
}

class _HistoriqueSanctionsPageState extends State<HistoriqueSanctionsPage> {
  String _searchQuery = '';
  List<Map<String, dynamic>> _sanctions = [];
  bool    _isLoading = true;
  String? _error;

  @override
  void initState() { super.initState(); _charger(); }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res  = await ApiService().getSanctions();
      final data = (res['data'] as List?) ?? [];
      setState(() => _sanctions = data.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _marquerPaye(Map<String, dynamic> s) async {
    final nom = s['membre']?['nom'] ?? '—';
    final fmt = NumberFormat('#,###', 'fr_FR');
    final montant = s['montant'] as int? ?? 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.check_circle_outline_rounded, color: AppColors.success, size: 48),
        title: const Text('Sanction réglée ?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Confirmez que $nom a réglé sa sanction.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.4)),
          const SizedBox(height: 16),
          AppCard(
            color: AppColors.background,
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Expanded(
                child: Text('Montant encaissé',
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              ),
              Text('${fmt.format(montant)} CFA',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            ]),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Non')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui, confirmer'),
          ),
        ],
      ),
    ) ?? false;

    if (!ok) return;

    try {
      await ApiService().marquerSanctionPayee(s['id'] as int);
      setState(() => s['statut'] = 'paye');
      if (mounted) showAppSnack(context, 'Sanction de $nom marquée comme payée.');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  List<Map<String, dynamic>> get _filtered => _sanctions.where((s) =>
      (s['membre']?['nom'] ?? '').toString().toLowerCase()
          .contains(_searchQuery.toLowerCase())).toList();

  int get _totalEncaisse => _sanctions.where((s) => s['statut'] == 'paye')
      .fold(0, (sum, s) => sum + (s['montant'] as int? ?? 0));
  int get _totalAttente  => _sanctions.where((s) => s['statut'] != 'paye' && sanctionComptee(s))
      .fold(0, (sum, s) => sum + (s['montant'] as int? ?? 0));

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,###', 'fr_FR');
    final n = _sanctions.length;
    return Scaffold(
      appBar: AppTopBar(
        title: 'Historique des sanctions',
        subtitle: _isLoading ? null : '$n sanction${n > 1 ? 's' : ''}',
        actions: [AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger)],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
          HeroCard(
            label: 'Sanctions encaissées',
            value: '${fmt.format(_totalEncaisse)} CFA',
            icon: Icons.gavel_rounded,
            footer: Row(children: [
              Expanded(child: _HeroFigure(label: 'En attente', value: '${fmt.format(_totalAttente)} CFA')),
              Container(width: 1, height: 32, color: Colors.white.withValues(alpha: 0.15)),
              const SizedBox(width: 16),
              Expanded(child: _HeroFigure(label: 'Sanctions', value: '$n')),
            ]),
          ),
          const SizedBox(height: 16),
          AppSearchField(
            hint: 'Rechercher un membre',
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          const SizedBox(height: 8),
          ..._liste(),
        ]),
      ),
    );
  }

  List<Widget> _liste() {
    if (_isLoading) {
      return const [Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))];
    }
    if (_error != null) {
      return [
        EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Chargement impossible',
            message: _error,
            actionLabel: 'Réessayer',
            onAction: _charger),
      ];
    }
    if (_filtered.isEmpty) {
      return const [
        EmptyState(icon: Icons.gavel_rounded, title: 'Aucune sanction trouvée'),
      ];
    }
    return [
      SectionLabel('Sanctions',
          trailing: Text('${_filtered.length}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
      for (final s in _filtered)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _sanctionRow(s),
        ),
    ];
  }

  Widget _sanctionRow(Map<String, dynamic> s) {
    final motif = (s['motif'] as String? ?? '').replaceAll('_', ' ');
    final isPaid = s['statut'] == 'paye';
    final peutMarquer = ApiService().estPrincipal && !isPaid && s['etat'] != 'annulee';
    return _HistoryRow(
      nom: (s['membre']?['nom'] ?? '—').toString(),
      ligne: '${motif.isEmpty ? motif : motif[0].toUpperCase() + motif.substring(1)}'
          ' · ${_dateFr((s['date_sanction'] ?? '').toString())}',
      montant: s['montant'] as int? ?? 0,
      muted: isPaid || !sanctionComptee(s),
      status: isPaid
          ? const StatusPill(label: 'Payée', color: AppColors.success, icon: Icons.check_rounded)
          : sanctionComptee(s)
              ? const StatusPill(label: 'En attente', color: AppColors.warning, icon: Icons.schedule_rounded)
              : StatusPill(label: libelleSanction(s), color: AppColors.textMuted, icon: Icons.pause_rounded),
      // Seul le principal encaisse une sanction ; une sanction annulée ne se paie plus.
      action: peutMarquer ? 'Marquer payée' : null,
      onTap: peutMarquer ? () => _marquerPaye(s) : null,
    );
  }
}

/// Chiffre secondaire affiché dans le pied d'une HeroCard.
class _HeroFigure extends StatelessWidget {
  final String label;
  final String value;
  const _HeroFigure({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7))),
    const SizedBox(height: 2),
    Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
  ]);
}

/// Ligne d'historique : avatar, nom, détail, statut et montant à droite.
class _HistoryRow extends StatelessWidget {
  final String nom;
  final String ligne;
  final String note;
  final int montant;
  final bool muted;
  final Widget? status;
  final String? action;
  final VoidCallback? onTap;

  const _HistoryRow({
    required this.nom,
    required this.ligne,
    required this.montant,
    this.note = '',
    this.muted = false,
    this.status,
    this.action,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.all(14),
    child: Row(children: [
      InitialsAvatar(name: nom, size: 42, muted: muted),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
          const SizedBox(height: 2),
          Text(ligne,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontStyle: FontStyle.italic)),
          ],
          if (status != null) ...[const SizedBox(height: 8), status!],
        ]),
      ),
      const SizedBox(width: 12),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(NumberFormat('#,###', 'fr_FR').format(montant),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
        const Text('CFA',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.8)),
        if (action != null) ...[
          const SizedBox(height: 8),
          Text(action!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.navy)),
        ],
      ]),
    ]),
  );
}

String _dateFr(String raw) {
  final d = DateTime.tryParse(raw);
  return d == null ? raw : DateFormat('d MMM yyyy', 'fr_FR').format(d);
}

// ============================================================
// PROFIL ADMIN — API
// ============================================================

class ProfilAdminPage extends StatefulWidget {
  const ProfilAdminPage({super.key});
  @override
  State<ProfilAdminPage> createState() => _ProfilAdminPageState();
}

class _ProfilAdminPageState extends State<ProfilAdminPage> {
  final _nomCtrl      = TextEditingController();
  final _telCtrl      = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _passConfCtrl = TextEditingController();
  bool _isObscure1    = true;
  bool _isObscure2    = true;
  bool _isLoading     = false;
  bool _isLoadingData = true;
  String _email       = '';

  @override
  void initState() { super.initState(); _chargerProfil(); }

  @override
  void dispose() {
    _nomCtrl.dispose(); _telCtrl.dispose();
    _passCtrl.dispose(); _passConfCtrl.dispose();
    super.dispose();
  }

  Future<void> _chargerProfil() async {
    try {
      final res = await ApiService().req('GET', '/me');
      _nomCtrl.text = res['nom'] ?? '';
      _telCtrl.text = res['telephone'] ?? '';
      _email = (res['email'] ?? '').toString();
    } catch (_) {}
    if (mounted) setState(() => _isLoadingData = false);
  }

  Future<void> _sauvegarder() async {
    final data = <String, dynamic>{};
    if (_nomCtrl.text.trim().isNotEmpty) data['nom'] = _nomCtrl.text.trim();
    if (_telCtrl.text.trim().isNotEmpty) data['telephone'] = _telCtrl.text.trim();
    if (_passCtrl.text.isNotEmpty) {
      if (_passCtrl.text != _passConfCtrl.text) {
        showAppSnack(context, 'Les mots de passe ne correspondent pas', error: true);
        return;
      }
      data['password']              = _passCtrl.text;
      data['password_confirmation'] = _passConfCtrl.text;
    }

    setState(() => _isLoading = true);
    try {
      await ApiService().req('PUT', '/me', body: data);
      if (data['nom'] != null) ApiService().nomAdmin = data['nom'];
      _passCtrl.clear(); _passConfCtrl.clear();
      if (mounted) showAppSnack(context, 'Profil mis à jour.');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final principal = ApiService().estPrincipal;
    return Scaffold(
      appBar: const AppTopBar(title: 'Profil', subtitle: 'Informations personnelles et sécurité'),
      body: _isLoadingData
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
        AppCard(
          padding: const EdgeInsets.all(18),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _nomCtrl,
            builder: (_, v, __) => Row(children: [
              InitialsAvatar(name: v.text.isEmpty ? '?' : v.text, size: 56),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v.text.isEmpty ? 'Administrateur' : v.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
                  if (_email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(_email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
                  ],
                  const SizedBox(height: 8),
                  StatusPill(
                    label: principal ? 'Administrateur principal' : 'Administrateur',
                    color: principal ? AppColors.warning : AppColors.navy,
                    icon: principal ? Icons.workspace_premium_rounded : Icons.verified_user_rounded,
                  ),
                ]),
              ),
            ]),
          ),
        ),
        const SectionLabel('Informations personnelles'),
        AppCard(
          child: Column(children: [
            TextField(
              controller: _nomCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline_rounded)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _telCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Téléphone', prefixIcon: Icon(Icons.phone_outlined)),
            ),
          ]),
        ),
        const SectionLabel('Mot de passe'),
        AppCard(
          child: Column(children: [
            _passField(_passCtrl, 'Nouveau mot de passe', _isObscure1,
                () => setState(() => _isObscure1 = !_isObscure1),
                helper: 'Laisser vide pour le conserver.'),
            const SizedBox(height: 12),
            _passField(_passConfCtrl, 'Confirmer le mot de passe', _isObscure2,
                () => setState(() => _isObscure2 = !_isObscure2)),
          ]),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _isLoading ? null : _sauvegarder,
          icon: _isLoading
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.check_rounded),
          label: Text(_isLoading ? 'Enregistrement...' : 'Enregistrer les modifications'),
        ),
      ]),
    );
  }

  Widget _passField(TextEditingController ctrl, String label, bool obscure,
      VoidCallback onToggle, {String? helper}) =>
      TextField(
        controller: ctrl,
        obscureText: obscure,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            tooltip: obscure ? 'Afficher' : 'Masquer',
            icon: Icon(obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: AppColors.textMuted),
            onPressed: onToggle,
          ),
        ),
      );
}

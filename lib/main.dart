import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import '../Core/Tontine_store.dart';
import 'package:intl/intl.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';
import 'LoginPage.dart';
import 'ChangePasswordPage.dart';
import 'admin/DashboardPage.dart';
import 'admin/MembresPage.dart';
import 'admin/DistributionsPage.dart';
import 'admin/Sanctions.dart';
import'admin/DepensesPage.dart';
import'admin/BeneficePage.dart';
import 'admin/AdminsPage.dart';
import 'admin/CaissePage.dart';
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

class TontineAdminApp extends StatelessWidget {
  const TontineAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<TontineStore>.value(
      value: TontineStore(),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'J-solution',
        theme: AppTheme.light,
        initialRoute: '/login',
        routes: {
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

  // Le secondaire n'a que l'encaissement, les membres et son profil.
  late final bool _principal = ApiService().estPrincipal;

  late final List<Widget> _pages = _principal
      ? const [DashboardPage(), MembresPage(), EncaissementPage(), DistributionsPage(), AdminMoreMenu()]
      : const [EncaissementPage(), MembresPage(), AdminMoreMenu()];

  static const _itemsPrincipal = [
    NavigationDestination(icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard_rounded), label: 'Accueil'),
    NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Membres'),
    NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments_rounded), label: 'Encaisser'),
    NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet_rounded), label: 'Distributions'),
    NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Plus'),
  ];

  static const _itemsSecondaire = [
    NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments_rounded), label: 'Encaisser'),
    NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded), label: 'Membres'),
    NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Compte'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(index: _currentIndex, children: _pages),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.navy.withValues(alpha: 0.08),
          indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          height: 68,
          iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.textMuted)),
          labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 11,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.textMuted)),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (i) => setState(() => _currentIndex = i),
          destinations: _principal ? _itemsPrincipal : _itemsSecondaire,
        ),
      ),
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
            if (principal) ...[
              const SectionLabel('Pilotage'),
              TileGroup(children: [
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
              ]),
              const SectionLabel('Opérations'),
              TileGroup(children: [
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
            ],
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

  @override
  void initState() { super.initState(); _charger(); }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res  = await ApiService().getDistributions();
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
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Historique Distributions',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF12305A),
        centerTitle: true,
        elevation: 0,
        // ✅ Même bouton retour que SanctionsPage et HistoriqueSanctionsPage
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _charger),
        ],
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(0))),
      ),
      body: Column(children: [
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [Colors.green.shade800, Colors.green.shade600]),
              borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _statCard('${fmt.format(_total)}', 'CFA distribués', Colors.white),
            Container(height: 30, width: 1, color: Colors.white.withOpacity(0.3)),
            _statCard('${_distributions.length}', 'distributions', Colors.white),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Rechercher un bénéficiaire...',
              prefixIcon: const Icon(Icons.search, color: Color(0xFF12305A)),
              filled: true, fillColor: Colors.white, contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(child: Column(
            mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.wifi_off, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: Colors.grey.shade500)),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _charger, child: const Text('Réessayer')),
        ]))
            : _filtered.isEmpty
            ? const Center(child: Text('Aucune distribution trouvée'))
            : RefreshIndicator(
          onRefresh: _charger,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _filtered.length,
            itemBuilder: (_, i) {
              final d       = _filtered[i];
              final nom     = d['membre']?['nom'] ?? '—';
              final montant = d['montant'] as int? ?? 0;
              final date    = d['date_distribution'] ?? '';
              final note    = d['note'] ?? '';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8, offset: const Offset(0, 2))]),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: Colors.green.withOpacity(0.1),
                    child: Text(nom.isNotEmpty ? nom[0] : '?',
                        style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold)),
                  ),
                  title: Text(nom,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Remis le $date',
                            style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12)),
                        if (note.isNotEmpty)
                          Text(note, style: TextStyle(
                              color: Colors.grey.shade400,
                              fontSize: 11,
                              fontStyle: FontStyle.italic)),
                      ]),
                  trailing: Text('${fmt.format(montant)} CFA',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green, fontSize: 14)),
                ),
              );
            },
          ),
        )),
      ]),
    );
  }

  Widget _statCard(String val, String label, Color color) =>
      Column(children: [
        Text(val, style: TextStyle(
            color: color, fontWeight: FontWeight.bold, fontSize: 16)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
      ]);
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

  static const Color _redDark = Color(0xFFB71C1C);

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

  // ✅ Marquer payé avec confirmation — identique à SanctionsPage
  Future<void> _marquerPaye(Map<String, dynamic> s) async {
    final nom = s['membre']?['nom'] ?? '—';
    final fmt = NumberFormat('#,###', 'fr_FR');
    final montant = s['montant'] as int? ?? 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(children: [
          Icon(Icons.check_circle_rounded, color: Colors.green),
          SizedBox(width: 10),
          Text('Sanction payée ?'),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('$nom a réglé sa sanction ?'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Montant encaissé :',
                  style: TextStyle(fontWeight: FontWeight.w500)),
              Text('${fmt.format(montant)} CFA',
                  style: const TextStyle(
                      color: Colors.green, fontWeight: FontWeight.bold, fontSize: 15)),
            ]),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('NON'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.check_rounded, color: Colors.white, size: 16),
            label: const Text('OUI, CONFIRMER',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ) ?? false;

    if (!ok) return;

    try {
      await ApiService().marquerSanctionPayee(s['id'] as int);
      setState(() => s['statut'] = 'paye');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Sanction de $nom marquée comme payée ✓',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  List<Map<String, dynamic>> get _filtered => _sanctions.where((s) =>
      (s['membre']?['nom'] ?? '').toString().toLowerCase()
          .contains(_searchQuery.toLowerCase())).toList();

  int get _totalEncaisse => _sanctions.where((s) => s['statut'] == 'paye')
      .fold(0, (sum, s) => sum + (s['montant'] as int? ?? 0));
  int get _totalAttente  => _sanctions.where((s) => s['statut'] != 'paye')
      .fold(0, (sum, s) => sum + (s['montant'] as int? ?? 0));

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,###', 'fr_FR');
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Historique Sanctions',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: _redDark,
        centerTitle: true,
        elevation: 0,
        // ✅ Même bouton retour que SanctionsPage
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _charger),
        ],
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(0))),
      ),
      body: Column(children: [
        // ── Résumé stats ────────────────────────────────────
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [Colors.red.shade800, Colors.red.shade600]),
              borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _statCard('${fmt.format(_totalEncaisse)} CFA', 'encaissés', Colors.greenAccent),
            Container(height: 30, width: 1, color: Colors.white.withOpacity(0.3)),
            _statCard('${fmt.format(_totalAttente)} CFA', 'en attente', Colors.orangeAccent),
            Container(height: 30, width: 1, color: Colors.white.withOpacity(0.3)),
            _statCard('${_sanctions.length}', 'sanctions', Colors.white),
          ]),
        ),

        // ── Recherche ───────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Chercher un membre...',
              prefixIcon: const Icon(Icons.search, color: _redDark),
              filled: true, fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // ── Liste ───────────────────────────────────────────
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.wifi_off, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Colors.grey.shade500)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _charger,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ]))
              : _filtered.isEmpty
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.gavel_rounded, size: 60, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text('Aucune sanction trouvée',
                style: TextStyle(color: Colors.grey.shade400)),
          ]))
              : RefreshIndicator(
            onRefresh: _charger,
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              itemCount: _filtered.length,
              itemBuilder: (_, i) {
                final s         = _filtered[i];
                final nom       = s['membre']?['nom'] ?? '—';
                final motif     = (s['motif'] as String? ?? '').replaceAll('_', ' ');
                final montant   = s['montant'] as int? ?? 0;
                final date      = s['date_sanction'] ?? '';
                final isPaid    = s['statut'] == 'paye';
                final isAbsence = motif.toLowerCase().contains('absence');

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  child: ListTile(
                    // ✅ Tap → confirmation avant marquage
                    onTap: isPaid ? null : () => _marquerPaye(s),
                    leading: CircleAvatar(
                      backgroundColor:
                      (isPaid ? Colors.green : Colors.red).withOpacity(0.1),
                      child: Icon(
                        isPaid
                            ? Icons.check_circle_rounded
                            : isAbsence
                            ? Icons.person_off_rounded
                            : Icons.access_time_rounded,
                        color: isPaid ? Colors.green : Colors.red,
                      ),
                    ),
                    title: Text(nom,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(motif, style: const TextStyle(fontSize: 12)),
                      Text('Le $date',
                          style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                      if (!isPaid)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.orange.shade200)),
                          child: Text('Appuyer pour marquer payé',
                              style: TextStyle(
                                  color: Colors.orange.shade700,
                                  fontSize: 10, fontWeight: FontWeight.w500)),
                        ),
                    ]),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${fmt.format(montant)} CFA',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.red, fontSize: 13)),
                        const SizedBox(height: 2),
                        Text(isPaid ? 'Payé ✓' : 'En attente',
                            style: TextStyle(
                                color: isPaid ? Colors.green : Colors.orange,
                                fontSize: 10, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _statCard(String val, String label, Color color) => Column(children: [
    Text(val, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
    Text(label, style: const TextStyle(color: Colors.white70, fontSize: 9)),
  ]);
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

  static const Color _primary = Color(0xFF12305A);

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
    } catch (_) {}
    if (mounted) setState(() => _isLoadingData = false);
  }

  Future<void> _sauvegarder() async {
    final data = <String, dynamic>{};
    if (_nomCtrl.text.trim().isNotEmpty) data['nom'] = _nomCtrl.text.trim();
    if (_telCtrl.text.trim().isNotEmpty) data['telephone'] = _telCtrl.text.trim();
    if (_passCtrl.text.isNotEmpty) {
      if (_passCtrl.text != _passConfCtrl.text) {
        _showSnack('Les mots de passe ne correspondent pas', Colors.red);
        return;
      }
      data['password']              = _passCtrl.text;
      data['password_confirmation'] = _passConfCtrl.text;
    }

    setState(() => _isLoading = true);
    try {
      await ApiService().req('PUT', '/me', body: data);
      _passCtrl.clear(); _passConfCtrl.clear();
      _showSnack('Profil mis à jour avec succès ✓', Colors.green);
    } on ApiException catch (e) {
      _showSnack(e.firstError ?? e.message, Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)),
      backgroundColor: color, behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6F8),
      appBar: AppBar(
        title: const Text('Profil Administrateur',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: _primary, elevation: 0, centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _isLoadingData
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        child: Column(children: [
          Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Container(
              height: 100, width: double.infinity,
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      colors: [Color(0xFF0B1E3D), Color(0xFF12305A)]),
                  borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(0))),
            ),
            Positioned(
              top: 30,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: CircleAvatar(
                  radius: 58, backgroundColor: const Color(0xFFE3F2FD),
                  child: _nomCtrl.text.isNotEmpty
                      ? Text(_nomCtrl.text[0],
                      style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          color: _primary))
                      : const Icon(Icons.person_rounded,
                      size: 68, color: _primary),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 80),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _sectionLabel('INFORMATIONS PERSONNELLES'),
              _card([
                _textField(_nomCtrl, 'Nom complet', Icons.badge_outlined),
                const SizedBox(height: 16),
                _textField(_telCtrl, 'Téléphone', Icons.phone_android_rounded,
                    type: TextInputType.phone),
              ]),
              const SizedBox(height: 24),
              _sectionLabel('CHANGER LE MOT DE PASSE'),
              _card([
                _passField(_passCtrl, 'Nouveau mot de passe', _isObscure1,
                        () => setState(() => _isObscure1 = !_isObscure1),
                    hint: 'Laisser vide si inchangé'),
                const SizedBox(height: 16),
                _passField(_passConfCtrl, 'Confirmer le mot de passe',
                    _isObscure2,
                        () => setState(() => _isObscure2 = !_isObscure2)),
              ]),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  onPressed: _isLoading ? null : _sauvegarder,
                  child: _isLoading
                      ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                      : const Text('ENREGISTRER LES MODIFICATIONS',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 40),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 10),
    child: Text(text, style: TextStyle(
        fontSize: 11, fontWeight: FontWeight.bold,
        color: Colors.grey.shade600, letterSpacing: 1.3)),
  );

  Widget _card(List<Widget> children) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05),
            blurRadius: 10, offset: const Offset(0, 4))]),
    child: Column(children: children),
  );

  Widget _textField(TextEditingController ctrl, String label, IconData icon,
      {TextInputType type = TextInputType.text}) =>
      TextField(
        controller: ctrl, keyboardType: type,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: _primary),
          filled: true, fillColor: Colors.grey.shade50,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade200)),
        ),
      );

  Widget _passField(TextEditingController ctrl, String label, bool obscure,
      VoidCallback onToggle, {String? hint}) =>
      TextField(
        controller: ctrl, obscureText: obscure,
        decoration: InputDecoration(
          labelText: label, hintText: hint,
          hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
          prefixIcon: const Icon(Icons.lock_outline_rounded, color: _primary),
          suffixIcon: IconButton(
              icon: Icon(obscure
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined),
              onPressed: onToggle, color: Colors.grey),
          filled: true, fillColor: Colors.grey.shade50,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}

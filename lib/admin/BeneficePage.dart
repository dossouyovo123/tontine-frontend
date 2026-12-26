import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'choix_membre.dart';

/// Bénéfices de l'année : prélèvement d'une mise par membre.
class BeneficePage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(int annee)? charger;
  const BeneficePage({super.key, this.charger});
  @override
  State<BeneficePage> createState() => _BeneficePageState();
}

/// Premier cycle où le serveur prélève au premier paiement.
const kPremierCycleAuto = 2026;

class _BeneficePageState extends State<BeneficePage> {
  static final _fmt = NumberFormat('#,###', 'fr_FR');
  static final int _anneeCourante = DateTime.now().year;
  static final int _premiereAnnee = _anneeCourante - 5;

  Map<String, dynamic>? _data;
  bool _isLoading = true;
  bool _isCalculating = false;
  String? _error;
  int _annee = _anneeCourante;
  String _recherche = '';
  final _rechercheCtrl = TextEditingController();

  @override
  void dispose() {
    _rechercheCtrl.dispose();
    super.dispose();
  }

  bool get _enRecherche => _recherche.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await (widget.charger ?? (a) => ApiService().getBenefices(annee: a))(_annee);
      setState(() => _data = res);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _changerAnnee(int annee) {
    if (annee == _annee || _isLoading || _isCalculating) return;
    setState(() { _annee = annee; _data = null; });
    _charger();
  }

  Future<void> _calculer() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.calculate_outlined, color: AppColors.navy, size: 52),
        title: Text('Calculer les bénéfices $_annee ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
                'Cette action va calculer le bénéfice sur chaque membre après 52 semaines.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
            const SizedBox(height: 16),
            const AppCard(
              color: AppColors.background,
              padding: EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RÈGLE DU PRÉLÈVEMENT',
                    style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: AppColors.textMuted)),
                SizedBox(height: 8),
                _RegleLigne('Tontine 5 000 F', 'prélève 5 000 F'),
                _RegleLigne('Tontine 60 000 F', 'prélève 60 000 F'),
                SizedBox(height: 6),
                Text('Peu importe le nombre de semaines payées.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ]),
            ),
            const SizedBox(height: 10),
            const Row(children: [
              Icon(Icons.verified_user_outlined, size: 16, color: AppColors.success),
              SizedBox(width: 6),
              Expanded(
                child: Text('Opération idempotente : aucun risque de doublon.',
                    style: TextStyle(fontSize: 12, color: AppColors.success, fontWeight: FontWeight.w600)),
              ),
            ]),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Calculer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _isCalculating = true);
    try {
      final res = await ApiService().calculerBenefices(annee: _annee);
      final msg = res['message'] as String? ?? 'Calcul terminé';
      if (mounted) showAppSnack(context, msg);
      await _charger();
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _isCalculating = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: 'Bénéfices',
          subtitle: 'Prélèvements de l\'exercice $_annee',
          actions: [
            if (_isLoading || _isCalculating)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              )
            else
              AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger),
          ],
        ),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Fixée en haut : le clavier ne la cache pas et la page ne saute pas pendant la saisie.
          if (((_data?['benefices']) as List? ?? []).isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: TextField(
                controller: _rechercheCtrl,
                onChanged: (v) => setState(() => _recherche = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Nom ou n° de registre',
                  prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
                  suffixIcon: _enRecherche
                      ? IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                          onPressed: () {
                            _rechercheCtrl.clear();
                            FocusScope.of(context).unfocus();
                            setState(() => _recherche = '');
                          },
                        )
                      : null,
                ),
              ),
            ),
          Expanded(child: RefreshIndicator(onRefresh: _charger, child: _contenu())),
        ]),
      );

  Widget _contenu() {
    final tous = ((_data?['benefices']) as List? ?? []).cast<Map<String, dynamic>>();
    final benefices = [
      for (final b in tous)
        if (correspondRecherche(
            (b['membre']?['nom'] ?? '').toString(), b['membre']?['num_registre'] as int?, _recherche))
          b,
    ];
    final total = _data?['total_benefices'] ?? 0;
    final nb = _data?['nb_membres'] ?? 0;

    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
      if (!_enRecherche) ...[
      HeroCard(
        label: 'Total prélevé · $_annee',
        value: _isLoading && _data == null ? '...' : '${_fmt.format(total)} CFA',
        caption: '$nb membre${nb == 1 ? '' : 's'} prélevé${nb == 1 ? '' : 's'}',
        icon: Icons.account_balance_outlined,
        // Depuis 2026 le prélèvement se fait au premier paiement : le calcul manuel ne sert plus.
        footer: ApiService().estPrincipal && _annee == _anneeCourante && _annee < kPremierCycleAuto
            ? SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navyDark,
                    disabledBackgroundColor: Colors.white.withValues(alpha: 0.15),
                    disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                  ),
                  onPressed: _isCalculating ? null : _calculer,
                  icon: _isCalculating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.calculate_outlined, size: 18),
                  label: Text(_isCalculating ? 'Calcul en cours...' : 'Calculer les bénéfices'),
                ),
              )
            : null,
      ),
      const SectionLabel('Exercice'),
      _YearSelector(
        annee: _annee,
        min: _premiereAnnee,
        max: _anneeCourante,
        onChanged: _changerAnnee,
      ),
      ],
      SectionLabel(_enRecherche ? 'Résultats' : 'Prélèvements',
          trailing: tous.isEmpty
              ? null
              : Text(_enRecherche ? '${benefices.length} sur ${tous.length}' : '${tous.length}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
      if (_isLoading && _data == null)
        const Padding(
          padding: EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null)
        AppCard(
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Chargement impossible',
            message: _error,
            actionLabel: 'Réessayer',
            onAction: _charger,
          ),
        )
      else if (tous.isNotEmpty && benefices.isEmpty)
        const AppCard(
          child: EmptyState(icon: Icons.search_off_rounded, title: 'Aucun membre trouvé'),
        )
      else if (benefices.isEmpty)
        AppCard(
          child: EmptyState(
            icon: Icons.savings_outlined,
            title: 'Aucun prélèvement en $_annee',
            message: _annee >= kPremierCycleAuto
                ? 'Chaque membre est prélevé automatiquement à son premier paiement.'
                : 'Aucun bénéfice n\'a été enregistré pour cet exercice.',
          ),
        )
      else
        for (final b in benefices)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PrelevementCard(benefice: b, fmt: _fmt),
          ),
    ]);
  }
}

class _RegleLigne extends StatelessWidget {
  final String tontine;
  final String prelevement;
  const _RegleLigne(this.tontine, this.prelevement);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(
            child: Text(tontine,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
          ),
          Text(prelevement, style: const TextStyle(fontSize: 13, color: AppColors.textMuted)),
        ]),
      );
}

/// Sélecteur d'exercice : année précédente / suivante.
class _YearSelector extends StatelessWidget {
  final int annee;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  const _YearSelector({required this.annee, required this.min, required this.max, required this.onChanged});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          _StepButton(
            icon: Icons.west_rounded,
            tooltip: 'Exercice précédent',
            onTap: annee > min ? () => onChanged(annee - 1) : null,
          ),
          Expanded(
            child: Column(children: [
              Text('$annee',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
              Text(annee == max ? 'Exercice en cours' : 'Exercice clos',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
          _StepButton(
            icon: Icons.east_rounded,
            tooltip: 'Exercice suivant',
            onTap: annee < max ? () => onChanged(annee + 1) : null,
          ),
        ]),
      );
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _StepButton({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon,
              size: 16,
              color: enabled ? AppColors.navy : AppColors.textMuted.withValues(alpha: 0.4)),
        ),
      ),
    );
  }
}

class _PrelevementCard extends StatelessWidget {
  final Map<String, dynamic> benefice;
  final NumberFormat fmt;
  const _PrelevementCard({required this.benefice, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final b = benefice;
    final membre = b['membre'] as Map<String, dynamic>?;
    final nom = (membre?['nom'] ?? 'Membre supprimé') as String;
    final numReg = membre?['num_registre'];
    final tontine = (membre?['tontine'] as Map?)?['nom'] as String?;
    final total = b['total_cotise'] as int? ?? 0;
    final prelevement = b['montant_benefice'] as int? ?? 0;
    final net = b['benefice_net'] as int? ?? 0;
    final date = b['date_prelevement'] as String? ?? '';
    final automatique = (b['notes'] as String? ?? '').toLowerCase().contains('automatique');

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InitialsAvatar(name: nom, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
            const SizedBox(height: 2),
            Text(
              [
                if (numReg != null) 'N° $numReg',
                if (tontine != null) tontine,
                'Cotisé ${fmt.format(total)} CFA',
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              automatique
                  ? const StatusPill(label: 'Automatique', color: AppColors.navy, icon: Icons.bolt_rounded)
                  : const StatusPill(label: 'Fin de cycle', color: AppColors.warning, icon: Icons.flag_outlined),
              if (date.isNotEmpty)
                Text('Le $date', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${fmt.format(prelevement)} CFA',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
          const SizedBox(height: 2),
          const Text('prélevé', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
          const SizedBox(height: 6),
          Text('Net ${fmt.format(net)}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: net >= 0 ? AppColors.success : AppColors.danger)),
        ]),
      ]),
    );
  }
}

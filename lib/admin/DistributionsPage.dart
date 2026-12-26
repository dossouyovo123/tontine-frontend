import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'RecuDistribution.dart';
import 'Soldes.dart';
import '../main.dart' show HistoriqueDistributionsPage;

/// Onglet Distributions : saisie d'une remise et historique des versements.
class DistributionsPage extends StatefulWidget {
  const DistributionsPage({super.key});
  @override
  State<DistributionsPage> createState() => _DistributionsPageState();
}

class _DistributionsPageState extends State<DistributionsPage> {
  Membre? _selectedMembre;
  bool _isSaving = false;

  final _montantCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  List<Map<String, dynamic>> _historique = [];
  /// membreId -> cotisé / reçu, pour voir le solde avant de distribuer.
  Map<int, Solde> _soldes = {};
  bool _isLoading = true;
  String? _error;

  static final _fmt = NumberFormat('#,###', 'fr_FR');

  @override
  void initState() {
    super.initState();
    _dateCtrl.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (TontineStore().membres.isEmpty) await TontineStore().chargerMembres();
      await Future.wait([_chargerHistorique(), _chargerSoldes()]);
    });
  }

  Future<void> _chargerSoldes() async {
    try {
      final res = await ApiService().getSoldes();
      final membres = ((res['membres'] as List?) ?? const []).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _soldes = {for (final m in membres) m['id'] as int: Solde.fromJson(m)});
    } catch (_) {
      // Le solde est une aide : la distribution reste possible sans lui.
    }
  }

  @override
  void dispose() {
    _montantCtrl.dispose();
    _dateCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _chargerHistorique() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await ApiService().getDistributions();
      final data = (res['data'] as List?) ?? (res as List?) ?? [];
      setState(() => _historique = data.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _total => _historique.fold(0, (s, d) => s + (d['montant'] as int? ?? 0));

  Future<void> _creerDistribution() async {
    FocusScope.of(context).unfocus();

    if (_selectedMembre == null) {
      _showErreur('Bénéficiaire manquant', 'Veuillez sélectionner un bénéficiaire avant de continuer.');
      return;
    }

    final montantStr = _montantCtrl.text.trim();
    if (montantStr.isEmpty) {
      _showErreur('Montant manquant', 'Veuillez saisir un montant pour la distribution.');
      return;
    }

    final montant = int.tryParse(montantStr.replaceAll(RegExp(r'\s'), ''));
    if (montant == null || montant <= 0) {
      _showErreur('Montant invalide',
          'Le montant saisi ("$montantStr") n\'est pas valide.\nSaisissez un nombre entier supérieur à 0.');
      return;
    }

    if (montant > 10000000) {
      _showErreur('Montant trop élevé',
          'Le montant ${_fmt.format(montant)} CFA semble anormalement élevé.\n'
              'Veuillez vérifier et corriger.');
      return;
    }

    final dateSaisie = _dateCtrl.text.trim();
    if (dateSaisie.isEmpty) {
      _showErreur('Date manquante', 'Veuillez saisir la date de remise au format JJ/MM/AAAA.');
      return;
    }

    DateTime? dateParsed;
    try {
      dateParsed = DateFormat('dd/MM/yyyy').parseStrict(dateSaisie);
    } catch (_) {
      _showErreur('Format de date invalide',
          '"$dateSaisie" n\'est pas une date valide.\nUtilisez le format JJ/MM/AAAA (ex: 18/04/2026).');
      return;
    }

    if (dateParsed.isAfter(DateTime.now().add(const Duration(days: 365)))) {
      _showErreur('Date dans le futur',
          'La date saisie est dans plus d\'un an. Vérifiez que la date est correcte.');
      return;
    }

    final dateApi = DateFormat('yyyy-MM-dd').format(dateParsed);

    final recu = await signerRecu(context,
        nom: _selectedMembre!.nom, montant: montant, date: dateSaisie);
    if (recu == null) return;

    setState(() => _isSaving = true);
    try {
      await ApiService().creerDistribution(
        membreId: _selectedMembre!.id,
        montant: montant,
        date: dateApi,
        signature: recu.signature,
        membreNpi: recu.membreNpi,
        temoinNom: recu.temoinNom,
        temoinNpi: recu.temoinNpi,
        temoinSignature: recu.temoinSignature,
        temoin2Nom: recu.temoin2Nom,
        temoin2Npi: recu.temoin2Npi,
        temoin2Signature: recu.temoin2Signature,
        cipMembre: recu.cipMembre,
        cipTemoin: recu.cipTemoin,
        cipTemoin2: recu.cipTemoin2,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );
      if (mounted) {
        showAppSnack(context,
            'Distribution de ${_fmt.format(montant)} CFA enregistrée pour ${_selectedMembre!.nom}.');
      }
      setState(() => _selectedMembre = null);
      _montantCtrl.clear();
      _noteCtrl.clear();
      _dateCtrl.text = DateFormat('dd/MM/yyyy').format(DateTime.now());
      await Future.wait([_chargerHistorique(), _chargerSoldes()]);
    } on ApiException catch (e) {
      _showErreur('Erreur serveur', e.firstError ?? e.message);
    } catch (e) {
      _showErreur('Erreur réseau', 'Impossible de contacter le serveur.\nVérifiez votre connexion internet.\n\nDétail : $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showErreur(String titre, String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.error_outline_rounded, color: AppColors.danger, size: 48),
        title: Text(titre),
        content: Text(message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.textMuted)),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  // Localizations.override : la locale FR est injectée ici pour ne pas
  // dépendre des delegates déclarés au niveau de l'application.
  Future<void> _pickDate() async {
    final initial = (() {
      try { return DateFormat('dd/MM/yyyy').parse(_dateCtrl.text); }
      catch (_) { return DateTime.now(); }
    })();

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(DateTime.now().year, 1, 1),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (ctx, child) => Localizations.override(
        context: ctx,
        locale: const Locale('fr', 'FR'),
        delegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        child: Theme(
          data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: AppColors.navy)),
          child: child!,
        ),
      ),
    );

    if (picked != null) {
      setState(() => _dateCtrl.text = DateFormat('dd/MM/yyyy').format(picked));
    }
  }

  Future<void> _showMemberPicker() async {
    FocusScope.of(context).unfocus();
    final m = await showModalBottomSheet<Membre>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _MembrePickerSheet(),
    );
    if (m != null) setState(() => _selectedMembre = m);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppTopBar(
          title: 'Distributions',
          subtitle: 'Remises aux bénéficiaires',
          showBack: false,
          actions: [
            AppBarAction(
                icon: Icons.account_balance_rounded,
                tooltip: 'Soldes des membres',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SoldesPage()))),
            AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _chargerHistorique),
          ],
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            HeroCard(
              label: 'Total distribué',
              value: '${_fmt.format(_total)} CFA',
              caption: _isLoading
                  ? 'Chargement...'
                  : '${_historique.length} distribution${_historique.length > 1 ? 's' : ''} enregistrée${_historique.length > 1 ? 's' : ''}',
              icon: Icons.account_balance_wallet_outlined,
            ),
            // Le second admin consulte ; seul le principal sort de l'argent.
            if (ApiService().estPrincipal) ...[
              const SectionLabel('Nouvelle distribution'),
              _buildFormCard(),
            ],
            SectionLabel('Historique',
                trailing: Text('${_historique.length}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
            _buildHistorique(),
          ]),
        ),
      ),
    );
  }

  Widget _buildFormCard() {
    final m = _selectedMembre;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _MembreField(
            membre: m,
            placeholder: 'Sélectionner un bénéficiaire',
            details: m == null
                ? null
                : '${m.semainesCotisees} semaines payées · ${_fmt.format(m.totalCotiseCfa)} CFA cotisés',
            onTap: _showMemberPicker,
          ),
          if (m != null && _soldes[m.id] != null) ...[
            const SizedBox(height: 12),
            CarteSolde(
              solde: _soldes[m.id]!,
              alerte: alerteDistribution(_soldes[m.id]!, int.tryParse(_montantCtrl.text) ?? 0, m.nom),
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _montantCtrl,
            onChanged: (_) => setState(() {}),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Montant',
              hintText: 'Ex : 300000',
              suffixText: 'CFA',
              prefixIcon: Icon(Icons.payments_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _dateCtrl,
            readOnly: true,
            onTap: _pickDate,
            decoration: const InputDecoration(
              labelText: 'Date de remise',
              hintText: 'JJ/MM/AAAA',
              prefixIcon: Icon(Icons.event_outlined),
              suffixIcon: Icon(Icons.edit_calendar_outlined, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _noteCtrl,
            textInputAction: TextInputAction.done,
            onEditingComplete: () => FocusScope.of(context).unfocus(),
            decoration: const InputDecoration(
              labelText: 'Note (facultatif)',
              hintText: 'Motif ou commentaire',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: (_selectedMembre == null || _isSaving) ? null : _creerDistribution,
            icon: _isSaving
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: Text(_isSaving ? 'Enregistrement...' : 'Enregistrer la distribution'),
          ),
        ]),
      ),
    );
  }

  Widget _buildHistorique() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return AppCard(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Chargement impossible',
          message: _error,
          actionLabel: 'Réessayer',
          onAction: _chargerHistorique,
        ),
      );
    }
    if (_historique.isEmpty) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Aucune distribution',
          message: 'Les remises enregistrées apparaîtront ici.',
        ),
      );
    }
    return ApercuHistorique(
      lignes: [for (final d in _historique) _DistributionRow(distribution: d)],
      onVoirTout: () =>
          Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoriqueDistributionsPage())),
    );
  }
}

/// Ligne d'historique d'une distribution.
class _DistributionRow extends StatelessWidget {
  final Map<String, dynamic> distribution;
  const _DistributionRow({required this.distribution});

  @override
  Widget build(BuildContext context) {
    final d = distribution;
    final nom = (d['membre']?['nom'] ?? '—').toString();
    final montant = d['montant'] as int? ?? 0;
    final date = (d['date_distribution'] ?? '').toString();
    final note = d['note'] as String? ?? '';
    final signee = d['signee'] == true;

    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: d['id'] is int ? () => voirRecu(context, d['id'] as int) : null,
      child: Row(children: [
        InitialsAvatar(name: nom, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
            const SizedBox(height: 2),
            Text('Remis le ${_dateFr(date)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 6),
            StatusPill(
                label: signee ? 'Signée' : 'Non signée',
                color: signee ? AppColors.success : AppColors.warning),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted, fontStyle: FontStyle.italic)),
            ],
          ]),
        ),
        const SizedBox(width: 12),
        _Amount(montant),
      ]),
    );
  }
}

/// Montant aligné à droite, chiffre en gras et devise discrète.
class _Amount extends StatelessWidget {
  final int value;
  const _Amount(this.value);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(NumberFormat('#,###', 'fr_FR').format(value),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
          const Text('CFA',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.8)),
        ],
      );
}

/// Champ de sélection d'un membre, au style des champs de saisie.
class _MembreField extends StatelessWidget {
  final Membre? membre;
  final String placeholder;
  final String? details;
  final VoidCallback onTap;
  const _MembreField({required this.membre, required this.placeholder, required this.onTap, this.details});

  @override
  Widget build(BuildContext context) {
    final m = membre;
    return AppCard(
      onTap: onTap,
      color: AppColors.surface,
      borderColor: m != null ? AppColors.navy : AppColors.border,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        if (m != null)
          InitialsAvatar(name: m.nom, size: 38)
        else
          const IconBadge(icon: Icons.person_search_rounded, color: AppColors.textMuted, size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m?.nom ?? placeholder,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: m != null ? FontWeight.w600 : FontWeight.w400,
                    color: m != null ? AppColors.text : AppColors.textMuted)),
            if (details != null) ...[
              const SizedBox(height: 2),
              Text(details!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ]),
        ),
        const Icon(Icons.unfold_more_rounded, color: AppColors.textMuted, size: 20),
      ]),
    );
  }
}

/// Feuille de choix d'un membre actif, avec recherche par nom ou registre.
class _MembrePickerSheet extends StatefulWidget {
  const _MembrePickerSheet();

  @override
  State<_MembrePickerSheet> createState() => _MembrePickerSheetState();
}

class _MembrePickerSheetState extends State<_MembrePickerSheet> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final store = TontineStore();
    final fmt = NumberFormat('#,###', 'fr_FR');
    final filtered = store.membres
        .where((m) => m.isActive && !m.aAbandonne)
        .where((m) =>
            m.nom.toLowerCase().contains(_filter.toLowerCase()) ||
            m.numRegistre.toString().contains(_filter))
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.70,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Text('Choisir le bénéficiaire',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text('Seuls les membres actifs sont proposés.',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _filter = v),
              decoration: const InputDecoration(
                hintText: 'Nom ou n° de registre',
                prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: store.isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const EmptyState(icon: Icons.search_off_rounded, title: 'Aucun membre actif trouvé')
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(indent: 76),
                        itemBuilder: (_, i) {
                          final m = filtered[i];
                          return InkWell(
                            onTap: () => Navigator.pop(context, m),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              child: Row(children: [
                                InitialsAvatar(name: m.nom, size: 42),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(m.nom,
                                        style: const TextStyle(
                                            fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
                                    const SizedBox(height: 2),
                                    Text('N° ${m.numRegistre} · ${m.profession}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                                  ]),
                                ),
                                const SizedBox(width: 8),
                                Text('${fmt.format(m.totalCotiseCfa)} CFA',
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
                              ]),
                            ),
                          );
                        },
                      ),
          ),
        ]),
      ),
    );
  }
}

String _dateFr(String raw) {
  final d = DateTime.tryParse(raw);
  return d == null ? raw : DateFormat('d MMM yyyy', 'fr_FR').format(d);
}

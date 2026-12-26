import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import '../main.dart' show HistoriqueSanctionsPage;

class SanctionsPage extends StatefulWidget {
  const SanctionsPage({super.key});
  @override
  State<SanctionsPage> createState() => _SanctionsPageState();
}

class _SanctionsPageState extends State<SanctionsPage> {
  Membre? _selectedMembre;
  String? _selectedMotif;
  bool _isSaving = false;
  final _noteCtrl = TextEditingController();

  List<Map<String, dynamic>> _sanctions = [];
  bool _isLoading = true;
  String? _error;

  static final _fmt = NumberFormat('#,###', 'fr_FR');

  final _motifs = motifsSanction;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (TontineStore().membres.isEmpty) await TontineStore().chargerMembres();
      await _chargerSanctions();
    });
  }

  @override
  void dispose() { _noteCtrl.dispose(); super.dispose(); }

  Future<void> _chargerSanctions() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await ApiService().getSanctions();
      final data = (res['data'] as List?) ?? (res as List?) ?? [];
      setState(() => _sanctions = data.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _montantDuMotif {
    if (_selectedMotif == null) return 0;
    return _motifs.firstWhere((m) => m['api_key'] == _selectedMotif,
        orElse: () => {'montant': 0})['montant'] as int;
  }

  int get _encaisse => _sanctions
      .where((s) => s['statut'] == 'paye')
      .fold(0, (s, x) => s + (x['montant'] as int? ?? 0));

  int get _attente => _sanctions
      .where((s) => s['statut'] != 'paye' && sanctionComptee(s))
      .fold(0, (s, x) => s + (x['montant'] as int? ?? 0));

  Future<void> _appliquerSanction() async {
    FocusScope.of(context).unfocus();
    if (_selectedMembre == null || _selectedMotif == null) return;

    final motifLabel = _motifs.firstWhere((m) => m['api_key'] == _selectedMotif)['label'] as String;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirmer la sanction'),
        content: AppCard(
          color: AppColors.background,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _DetailRow(label: 'Membre', value: _selectedMembre!.nom),
            _DetailRow(label: 'Motif', value: motifLabel),
            _DetailRow(label: 'Montant', value: '${_fmt.format(_montantDuMotif)} CFA'),
            _DetailRow(label: 'Date', value: DateFormat('dd/MM/yyyy').format(DateTime.now())),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Appliquer'),
          ),
        ],
      ),
    ) ?? false;
    if (!ok) return;

    setState(() => _isSaving = true);
    try {
      await ApiService().creerSanction(
        membreId: _selectedMembre!.id,
        motif: _selectedMotif!,
        notes: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );
      if (mounted) showAppSnack(context, 'Sanction de ${_fmt.format(_montantDuMotif)} CFA enregistrée.');
      setState(() { _selectedMembre = null; _selectedMotif = null; });
      _noteCtrl.clear();
      await _chargerSanctions();
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Erreur réseau', error: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _marquerPaye(Map<String, dynamic> s) async {
    final nom = s['membre']?['nom'] ?? '—';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sanction réglée ?'),
        content: Text('Confirmez que $nom a réglé sa sanction.',
            style: const TextStyle(color: AppColors.textMuted, height: 1.4)),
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
      if (mounted) showAppSnack(context, 'Sanction marquée comme payée.');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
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
          title: 'Sanctions',
          subtitle: 'Amendes et règlements',
          actions: [
            AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _chargerSanctions),
          ],
        ),
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.of(context).viewInsets.bottom + 24),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionLabel('Synthèse'),
            StatGrid(children: [
              StatTile(
                  label: 'Encaissé',
                  value: '${_fmt.format(_encaisse)} CFA',
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.success),
              StatTile(
                  label: 'En attente',
                  value: '${_fmt.format(_attente)} CFA',
                  icon: Icons.hourglass_empty_rounded,
                  color: AppColors.warning),
            ]),
            if (ApiService().estPrincipal) ...[
              const SectionLabel('Appliquer une sanction'),
              _buildFormulaire(),
            ],
            SectionLabel('Historique',
                trailing: Text('${_sanctions.length}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
            _buildHistorique(),
          ]),
        ),
      ),
    );
  }

  Widget _buildFormulaire() {
    final m = _selectedMembre;
    final pret = _selectedMembre != null && _selectedMotif != null;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AppCard(
          onTap: _showMemberPicker,
          borderColor: m != null ? AppColors.navy : AppColors.border,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            if (m != null)
              InitialsAvatar(name: m.nom, size: 38)
            else
              const IconBadge(icon: Icons.person_search_rounded, color: AppColors.textMuted, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Text(m?.nom ?? 'Choisir le membre',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: m != null ? FontWeight.w600 : FontWeight.w400,
                      color: m != null ? AppColors.text : AppColors.textMuted)),
            ),
            const Icon(Icons.unfold_more_rounded, color: AppColors.textMuted, size: 20),
          ]),
        ),
        const SizedBox(height: 16),
        const Text('Motif',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
        const SizedBox(height: 8),
        for (final motif in _motifs) ...[
          _MotifOption(
            label: motif['label'] as String,
            icon: motif['icon'] as IconData,
            montant: '${_fmt.format(motif['montant'])} CFA',
            selected: _selectedMotif == motif['api_key'],
            onTap: () => setState(() => _selectedMotif = motif['api_key'] as String),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _noteCtrl,
          textInputAction: TextInputAction.done,
          onEditingComplete: () => FocusScope.of(context).unfocus(),
          decoration: const InputDecoration(
            labelText: 'Note (facultatif)',
            hintText: 'Commentaire',
            prefixIcon: Icon(Icons.notes_rounded),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: (!pret || _isSaving) ? null : _appliquerSanction,
          icon: _isSaving
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Icon(Icons.gavel_rounded, size: 18),
          label: Text(_isSaving
              ? 'Enregistrement...'
              : _selectedMotif == null
                  ? 'Appliquer'
                  : 'Appliquer · ${_fmt.format(_montantDuMotif)} CFA'),
        ),
      ]),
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
          onAction: _chargerSanctions,
        ),
      );
    }
    if (_sanctions.isEmpty) {
      return const AppCard(
        child: EmptyState(
          icon: Icons.gavel_rounded,
          title: 'Aucune sanction',
          message: 'Les amendes appliquées apparaîtront ici.',
        ),
      );
    }
    return ApercuHistorique(
      lignes: [
        for (final s in _sanctions)
          _SanctionRow(
            sanction: s,
            onMarquerPaye: !ApiService().estPrincipal || s['statut'] == 'paye' || s['etat'] == 'annulee'
                ? null
                : () => _marquerPaye(s),
          ),
      ],
      onVoirTout: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoriqueSanctionsPage())),
    );
  }
}

/// Option de motif sélectionnable, avec son montant.
class _MotifOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final String montant;
  final bool selected;
  final VoidCallback onTap;
  const _MotifOption({
    required this.label,
    required this.icon,
    required this.montant,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        color: selected ? AppColors.navy.withValues(alpha: 0.04) : AppColors.surface,
        borderColor: selected ? AppColors.navy : AppColors.border,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(icon, size: 20, color: selected ? AppColors.navy : AppColors.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: AppColors.text)),
          ),
          Text(montant,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text)),
          const SizedBox(width: 12),
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              size: 20, color: selected ? AppColors.navy : AppColors.border),
        ]),
      );
}

/// Ligne d'historique d'une sanction ; touchable tant qu'elle n'est pas réglée.
class _SanctionRow extends StatelessWidget {
  final Map<String, dynamic> sanction;
  final VoidCallback? onMarquerPaye;
  const _SanctionRow({required this.sanction, this.onMarquerPaye});

  @override
  Widget build(BuildContext context) {
    final s = sanction;
    final nom = (s['membre']?['nom'] ?? '—').toString();
    final motif = (s['motif'] as String? ?? '').replaceAll('_', ' ');
    final montant = s['montant'] as int? ?? 0;
    final date = (s['date_sanction'] ?? '').toString();
    final isPaid = s['statut'] == 'paye';

    return AppCard(
      onTap: onMarquerPaye,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        InitialsAvatar(name: nom, size: 42, muted: isPaid),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
            const SizedBox(height: 2),
            Text('${_capitalize(motif)} · ${_dateFr(date)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 8),
            isPaid
                ? const StatusPill(label: 'Payée', color: AppColors.success, icon: Icons.check_rounded)
                : sanctionComptee(s)
                    ? const StatusPill(label: 'En attente', color: AppColors.warning, icon: Icons.schedule_rounded)
                    : StatusPill(label: libelleSanction(s), color: AppColors.textMuted, icon: Icons.pause_rounded),
          ]),
        ),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(NumberFormat('#,###', 'fr_FR').format(montant),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
          const Text('CFA',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textMuted, letterSpacing: 0.8)),
          if (onMarquerPaye != null) ...[
            const SizedBox(height: 8),
            const Text('Marquer payée',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.navy)),
          ],
        ]),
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
    final filtered = store.membres
        .where((m) => m.isActive && !m.aAbandonne)
        .where((m) =>
            m.nom.toLowerCase().contains(_filter.toLowerCase()) ||
            m.numRegistre.toString().contains(_filter))
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Text('Sanctionner un membre',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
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
                    ? const EmptyState(icon: Icons.search_off_rounded, title: 'Aucun membre trouvé')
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

/// Ligne libellé / valeur d'un récapitulatif de confirmation.
class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.text)),
          ),
        ]),
      );
}

/// Pénalités manuelles du règlement (art. 13 et note sur le livret).
const List<Map<String, dynamic>> motifsSanction = [
  {'label': 'Absence non justifiée', 'api_key': 'absence_non_justifiee', 'montant': kSanctionAbsence, 'icon': Icons.person_off_outlined},
  {'label': 'Retard réunion', 'api_key': 'retard_reunion', 'montant': kSanctionRetard, 'icon': Icons.schedule_rounded},
  {'label': 'Retard cotisation', 'api_key': 'retard_cotisation', 'montant': kSanctionRetard, 'icon': Icons.event_busy_outlined},
  {'label': 'Livret perdu', 'api_key': 'livret_perdu', 'montant': kSanctionLivret, 'icon': Icons.menu_book_outlined},
];

String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _dateFr(String raw) {
  final d = DateTime.tryParse(raw);
  return d == null ? raw : DateFormat('d MMM yyyy', 'fr_FR').format(d);
}

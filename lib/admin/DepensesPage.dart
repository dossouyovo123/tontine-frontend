import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

final _fmt = NumberFormat('#,###', 'fr_FR');

/// Saisie d'une nouvelle dépense (multipart avec justificatif optionnel).
class DepensesGestionPage extends StatefulWidget {
  const DepensesGestionPage({super.key});
  @override
  State<DepensesGestionPage> createState() => _DepensesGestionPageState();
}

class _DepensesGestionPageState extends State<DepensesGestionPage> {
  final _motifCtrl = TextEditingController();
  final _montantCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime _dateDepense = DateTime.now();
  File? _imageFile;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _motifCtrl.dispose();
    _montantCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (picked != null) setState(() => _imageFile = File(picked.path));
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _dateDepense,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _dateDepense = d);
  }

  Future<void> _soumettre() async {
    if (_motifCtrl.text.trim().isEmpty) {
      showAppSnack(context, 'Motif obligatoire', error: true);
      return;
    }
    final montant = int.tryParse(_montantCtrl.text.trim());
    if (montant == null || montant <= 0) {
      showAppSnack(context, 'Montant invalide', error: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ApiService().creerDepense(
        motif: _motifCtrl.text.trim(),
        montant: montant,
        dateDepense: DateFormat('yyyy-MM-dd').format(_dateDepense),
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        imageFile: _imageFile,
      );

      _motifCtrl.clear();
      _montantCtrl.clear();
      _notesCtrl.clear();
      setState(() { _imageFile = null; _dateDepense = DateTime.now(); });
      if (mounted) showAppSnack(context, 'Dépense enregistrée');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const AppTopBar(title: 'Nouvelle dépense', subtitle: 'Sortie de caisse'),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionLabel('Détails'),
            TextField(
              controller: _motifCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Motif de la dépense',
                hintText: 'Achat fournitures, transport...',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _montantCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Montant',
                suffixText: 'CFA',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Date de la dépense',
                  prefixIcon: Icon(Icons.event_outlined),
                  suffixIcon: Icon(Icons.edit_calendar_outlined, color: AppColors.textMuted, size: 20),
                ),
                child: Text(DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(_dateDepense),
                    style: const TextStyle(fontSize: 15, color: AppColors.text)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes (facultatif)',
                hintText: 'Informations supplémentaires...',
                alignLabelWithHint: true,
              ),
            ),
            const SectionLabel('Justificatif'),
            _JustificatifPicker(
              file: _imageFile,
              onPick: _pickImage,
              onRemove: () => setState(() => _imageFile = null),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _isSubmitting ? null : _soumettre,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded),
              label: Text(_isSubmitting ? 'Enregistrement...' : 'Enregistrer la dépense'),
            ),
          ]),
        ),
      );
}

class _JustificatifPicker extends StatelessWidget {
  final File? file;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  const _JustificatifPicker({required this.file, required this.onPick, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    if (file == null) {
      return AppCard(
        onTap: onPick,
        child: const Row(children: [
          IconBadge(icon: Icons.add_photo_alternate_outlined, size: 40),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ajouter une image',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
              SizedBox(height: 2),
              Text('Photo du reçu ou de la facture (facultatif)',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
        ]),
      );
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Image.file(file!, height: 200, fit: BoxFit.cover),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(children: [
            const Icon(Icons.check_circle_outline_rounded, size: 18, color: AppColors.success),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Image jointe',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text)),
            ),
            TextButton(onPressed: onPick, child: const Text('Changer')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: onRemove,
              child: const Text('Retirer'),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Historique des dépenses avec modification et suppression.
class HistoriqueDepensesPage extends StatefulWidget {
  const HistoriqueDepensesPage({super.key});
  @override
  State<HistoriqueDepensesPage> createState() => _HistoriqueDepensesPageState();
}

class _HistoriqueDepensesPageState extends State<HistoriqueDepensesPage> {
  List<Map<String, dynamic>> _depenses = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await ApiService().getDepenses();
      setState(() => _depenses = ((res['depenses'] as List?) ?? []).cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filtered => _depenses
      .where((d) => (d['motif'] as String? ?? '').toLowerCase().contains(_searchQuery.toLowerCase()))
      .toList();

  int get _total => _depenses.fold(0, (s, d) => s + (d['montant'] as int? ?? 0));

  Future<void> _supprimer(Map<String, dynamic> d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const IconBadge(icon: Icons.delete_outline_rounded, color: AppColors.danger, size: 52),
        title: const Text('Supprimer cette dépense ?'),
        content: Text('« ${d['motif']} » sera supprimée définitivement.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().supprimerDepense(d['id'] as int);
      setState(() => _depenses.removeWhere((x) => x['id'] == d['id']));
      if (mounted) showAppSnack(context, 'Dépense supprimée');
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _modifier(Map<String, dynamic> d) async {
    final updated = await showFormSheet<Map<String, dynamic>>(
      context: context,
      title: 'Modifier la dépense',
      subtitle: 'Enregistrée le ${d['date_depense'] ?? ''}',
      builder: (_) => _DepenseEditForm(depense: d),
    );
    if (updated == null || !mounted) return;
    final idx = _depenses.indexWhere((x) => x['id'] == d['id']);
    if (idx >= 0) setState(() => _depenses[idx] = updated);
    showAppSnack(context, 'Dépense modifiée');
  }

  void _voirImage(String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
            child: Row(children: [
              const Expanded(
                child: Text('Justificatif',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text)),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
              ),
            ]),
          ),
          const Divider(),
          Flexible(child: InteractiveViewer(child: Image.network(imageUrl, fit: BoxFit.contain))),
        ]),
      ),
    );
  }

  void _ouvrirActions(Map<String, dynamic> d) {
    final imageUrl = d['image_url'] as String?;
    final hasImage = d['has_image'] == true;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              Expanded(
                child: Text(d['motif'] as String? ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
              ),
              const SizedBox(width: 12),
              Text('${_fmt.format(d['montant'] ?? 0)} CFA',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
            ]),
          ),
          if ((d['notes'] as String?)?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(d['notes'] as String,
                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.4)),
            ),
          const SizedBox(height: 16),
          TileGroup(children: [
            if (hasImage && imageUrl != null)
              ActionTile(
                icon: Icons.image_outlined,
                title: 'Voir le justificatif',
                onTap: () {
                  Navigator.pop(ctx);
                  _voirImage(imageUrl);
                },
              ),
            if (ApiService().estPrincipal) ...[
              ActionTile(
                icon: Icons.edit_outlined,
                title: 'Modifier',
                onTap: () {
                  Navigator.pop(ctx);
                  _modifier(d);
                },
              ),
              ActionTile(
                icon: Icons.delete_outline_rounded,
                title: 'Supprimer',
                color: AppColors.danger,
                onTap: () {
                  Navigator.pop(ctx);
                  _supprimer(d);
                },
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: 'Dépenses',
          subtitle: 'Historique des sorties de caisse',
          actions: [AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger)],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const DepensesGestionPage()))
              .then((_) => _charger()),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nouvelle dépense', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        body: RefreshIndicator(onRefresh: _charger, child: _contenu()),
      );

  Widget _contenu() {
    if (_isLoading && _depenses.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(children: [
        const SizedBox(height: 80),
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Chargement impossible',
          message: _error,
          actionLabel: 'Réessayer',
          onAction: _charger,
        ),
      ]);
    }

    final items = _filtered;
    final rows = <Widget>[];
    String? mois;
    for (final d in items) {
      final m = _libelleMois(d['date_depense'] as String?);
      if (m != mois) {
        mois = m;
        rows.add(SectionLabel(m));
      }
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _DepenseCard(depense: d, onTap: () => _ouvrirActions(d)),
      ));
    }

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
      HeroCard(
        label: 'Total des dépenses',
        value: '${_fmt.format(_total)} CFA',
        caption: '${_depenses.length} dépense${_depenses.length > 1 ? 's' : ''} enregistrée${_depenses.length > 1 ? 's' : ''}',
        icon: Icons.receipt_long_outlined,
      ),
      const SizedBox(height: 16),
      AppSearchField(
        hint: 'Rechercher un motif...',
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
      if (items.isEmpty) ...[
        const SizedBox(height: 16),
        AppCard(
          child: EmptyState(
            icon: Icons.receipt_long_outlined,
            title: _searchQuery.isEmpty ? 'Aucune dépense' : 'Aucune dépense trouvée',
            message: _searchQuery.isEmpty
                ? 'Les dépenses enregistrées apparaîtront ici.'
                : 'Aucun motif ne correspond à « $_searchQuery ».',
          ),
        ),
      ] else
        ...rows,
    ]);
  }

  /// `date_depense` arrive au format jj/mm/aaaa.
  static String _libelleMois(String? raw) {
    final parts = (raw ?? '').split('/');
    if (parts.length == 3) {
      final mois = int.tryParse(parts[1]);
      final annee = int.tryParse(parts[2]);
      if (mois != null && annee != null) {
        return DateFormat('MMMM yyyy', 'fr_FR').format(DateTime(annee, mois));
      }
    }
    return 'Sans date';
  }
}

class _DepenseCard extends StatelessWidget {
  final Map<String, dynamic> depense;
  final VoidCallback onTap;
  const _DepenseCard({required this.depense, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final d = depense;
    final hasImage = d['has_image'] == true && d['image_url'] != null;
    final notes = d['notes'] as String?;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Row(children: [
        const IconBadge(icon: Icons.receipt_long_outlined, color: AppColors.navy, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d['motif'] as String? ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
            const SizedBox(height: 2),
            Text(
              notes?.isNotEmpty == true ? '${d['date_depense'] ?? ''} · $notes' : 'Le ${d['date_depense'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
            if (hasImage) ...[
              const SizedBox(height: 8),
              const StatusPill(label: 'Justificatif', color: AppColors.success, icon: Icons.attach_file_rounded),
            ],
          ]),
        ),
        const SizedBox(width: 12),
        Text('${_fmt.format(d['montant'] ?? 0)} CFA',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
      ]),
    );
  }
}

/// Formulaire de modification ; renvoie la dépense mise à jour par le serveur.
class _DepenseEditForm extends StatefulWidget {
  final Map<String, dynamic> depense;
  const _DepenseEditForm({required this.depense});

  @override
  State<_DepenseEditForm> createState() => _DepenseEditFormState();
}

class _DepenseEditFormState extends State<_DepenseEditForm> {
  late final _motifCtrl = TextEditingController(text: widget.depense['motif'] as String? ?? '');
  late final _montantCtrl =
      TextEditingController(text: (widget.depense['montant'] as int? ?? 0).toString());
  late final _notesCtrl = TextEditingController(text: widget.depense['notes'] as String? ?? '');
  File? _newImage;
  bool _isSaving = false;

  @override
  void dispose() {
    _motifCtrl.dispose();
    _montantCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final p = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (p != null && mounted) setState(() => _newImage = File(p.path));
  }

  Future<void> _enregistrer() async {
    final montant = int.tryParse(_montantCtrl.text.trim());
    if (_motifCtrl.text.trim().isEmpty || montant == null) {
      showAppSnack(context, 'Motif et montant requis', error: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      final updated = await ApiService().modifierDepense(
        id: widget.depense['id'] as int,
        motif: _motifCtrl.text.trim(),
        montant: montant,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        imageFile: _newImage,
      );
      if (mounted) Navigator.pop(context, updated);
    } on ApiException catch (e) {
      if (mounted) {
        showAppSnack(context, e.firstError ?? e.message, error: true);
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hadImage = widget.depense['has_image'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _motifCtrl,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Motif', prefixIcon: Icon(Icons.edit_note_rounded)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _montantCtrl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
            labelText: 'Montant', suffixText: 'CFA', prefixIcon: Icon(Icons.payments_outlined)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _notesCtrl,
        maxLines: 2,
        decoration: const InputDecoration(labelText: 'Notes', alignLabelWithHint: true),
      ),
      const SizedBox(height: 12),
      AppCard(
        onTap: _pickImage,
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          IconBadge(
              icon: _newImage != null ? Icons.check_rounded : Icons.image_outlined,
              color: _newImage != null ? AppColors.success : AppColors.navy,
              size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _newImage != null
                  ? 'Nouvelle image sélectionnée'
                  : (hadImage ? 'Remplacer l\'image existante' : 'Ajouter une image'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text),
            ),
          ),
          if (_newImage != null)
            IconButton(
              tooltip: 'Annuler la sélection',
              onPressed: () => setState(() => _newImage = null),
              icon: const Icon(Icons.close_rounded, color: AppColors.textMuted, size: 20),
            ),
        ]),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: _isSaving ? null : _enregistrer,
        icon: _isSaving
            ? const SizedBox(
                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.check_rounded),
        label: Text(_isSaving ? 'Enregistrement...' : 'Enregistrer'),
      ),
    ]);
  }
}

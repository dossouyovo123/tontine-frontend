import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Core/Tontine_store.dart';
import '../Core/brouillon.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

/// Inscription ou modification d'un membre sur une page fixe : le bouton reste au-dessus du clavier
/// et la tontine se choisit sur place. Renvoie le membre enregistré.
class FormulaireMembrePage extends StatefulWidget {
  final Membre? membre;
  /// Réinscription d'un ancien membre au registre de la nouvelle année : seuls la tontine et le paiement se choisissent.
  final bool reinscription;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> data)? creer;
  const FormulaireMembrePage({super.key, this.membre, this.reinscription = false, this.creer});

  @override
  State<FormulaireMembrePage> createState() => _FormulaireMembrePageState();
}

class _FormulaireMembrePageState extends State<FormulaireMembrePage> {
  static const _ordre = ['petits', 'moyens', 'grands', 'premium'];
  static const _libelles = {'petits': 'Petits', 'moyens': 'Moyens', 'grands': 'Grands', 'premium': 'Premium'};

  late final _nom = TextEditingController(text: widget.membre?.nom);
  late final _tel = TextEditingController(text: widget.membre?.telephone);
  late final _profession = TextEditingController(text: widget.membre?.profession);
  late final _adresse = TextEditingController(text: widget.membre?.adresse);
  final _montantLibre = TextEditingController();
  static const _brouillon = Brouillon('membre');
  bool _libre = false;
  final _fmt = NumberFormat('#,###', 'fr_FR');

  late TontineModel? _tontine = widget.membre?.tontine;
  late String? _categorie = widget.membre?.tontine?.categorie;
  late String _frequence = widget.membre?.frequence ?? 'hebdo';
  final _erreurs = <String, String>{};
  bool _enCours = false;

  bool get _creation => widget.membre == null;
  int get _anneeRegistre => anneeRegistre(DateTime.now());
  int? get _montantSaisi => int.tryParse(_montantLibre.text.replaceAll(RegExp(r'[^0-9]'), ''));

  @override
  void initState() {
    super.initState();
    if (TontineStore().tontines.isEmpty) TontineStore().chargerTontines();
    if (_creation) {
      _reprendreBrouillon();
      for (final c in [_nom, _tel, _profession, _adresse, _montantLibre]) {
        c.addListener(_garderBrouillon);
      }
    }
  }

  Future<void> _reprendreBrouillon() async {
    final b = await _brouillon.lire();
    if (b == null || !mounted) return;
    setState(() {
      _nom.text = b['nom'] as String? ?? '';
      _tel.text = b['telephone'] as String? ?? '';
      _profession.text = b['profession'] as String? ?? '';
      _adresse.text = b['adresse'] as String? ?? '';
      _montantLibre.text = b['montant_libre'] as String? ?? '';
      _libre = b['libre'] == true;
      _frequence = b['frequence'] as String? ?? 'hebdo';
      final id = b['tontine_id'] as int?;
      _tontine = id == null ? null : TontineStore().tontines.where((t) => t.id == id).firstOrNull;
      _categorie = _tontine?.categorie ?? _categorie;
    });
  }

  void _garderBrouillon() {
    if (!_creation) return;
    _brouillon.ecrire({
      'nom': _nom.text, 'telephone': _tel.text, 'profession': _profession.text, 'adresse': _adresse.text,
      'montant_libre': _montantLibre.text, 'libre': _libre, 'frequence': _frequence, 'tontine_id': _tontine?.id,
    });
  }

  @override
  void dispose() {
    for (final c in [_nom, _tel, _profession, _adresse, _montantLibre]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _valider() {
    _erreurs
      ..clear()
      ..addAll({
        if (!widget.reinscription && _nom.text.trim().isEmpty) 'nom': 'Le nom est obligatoire.',
        if (!widget.reinscription && _profession.text.trim().isEmpty) 'profession': 'La profession est obligatoire.',
        if (_libre && (_montantSaisi ?? 0) < 100)
          'tontine': 'Saisissez le montant par semaine (100 F au moins).'
        else if (_creation && !_libre && _tontine == null)
          'tontine': 'Choisissez la tontine du membre.',
      });
    setState(() {});
    return _erreurs.isEmpty;
  }

  Future<void> _enregistrer() async {
    FocusScope.of(context).unfocus();
    if (!_valider()) return;
    final data = {
      if (!widget.reinscription) ...{
        'nom': _nom.text.trim(),
        'telephone': _tel.text.trim(),
        'adresse': _adresse.text.trim(),
        'profession': _profession.text.trim(),
      },
      if (_libre) 'montant_libre': _montantSaisi else if (_tontine != null) 'tontine_id': _tontine!.id,
      'frequence': _frequence,
    };
    setState(() => _enCours = true);
    Membre? aReinscrire;
    try {
      final res = widget.reinscription
          ? await ApiService().reinscrireMembre(widget.membre!.id, data)
          : _creation
              ? await (widget.creer ?? ApiService().creerMembre)(data)
              : await ApiService().modifierMembre(widget.membre!.id, data);
      if (_creation) await _brouillon.effacer();
      final membre = Membre.fromJson(res);
      if (_creation) {
        TontineStore().ajouterMembre(membre);
      } else if (widget.reinscription) {
        TontineStore()
          ..membres.removeWhere((m) => m.id == membre.id)
          ..ajouterMembre(membre);
      } else {
        TontineStore().mettreAJourMembre(membre);
      }
      if (mounted) Navigator.pop(context, membre);
    } on ApiException catch (e) {
      final existant = e.body?['membre_existant'];
      if (_creation && existant is Map<String, dynamic> && existant['peut_reinscrire'] == true) {
        aReinscrire = Membre.fromJson(existant);
      } else if (mounted) {
        showAppSnack(context, e.firstError ?? e.message, error: true);
      }
    } catch (_) {
      if (mounted) showAppSnack(context, 'Impossible de joindre le serveur.', error: true);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
    if (aReinscrire != null && mounted) await _proposerReinscription(aReinscrire);
  }

  // Un ancien membre ne se recrée pas : on bascule sur sa réinscription, il garde sa fiche et son historique.
  Future<void> _proposerReinscription(Membre ancien) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Membre déjà connu'),
        content: Text('${ancien.nom} est déjà membre (registre ${ancien.anneeRegistre ?? ''}). '
            'Le réinscrire au registre $_anneeRegistre ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Réinscrire pour $_anneeRegistre')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _brouillon.effacer();
    if (!mounted) return;
    final membre = await Navigator.push<Membre>(context,
        MaterialPageRoute(builder: (_) => FormulaireMembrePage(membre: ancien, reinscription: true)));
    if (membre != null && mounted) Navigator.pop(context, membre);
  }

  @override
  Widget build(BuildContext context) {
    final store = TontineStore();
    // Chaque année a son registre : le numéro repart de 1.
    final duRegistre = store.membres.where((m) => m.anneeRegistre == _anneeRegistre).map((m) => m.numRegistre);
    final prochainNumero = (duRegistre.isEmpty ? 0 : duRegistre.reduce((a, b) => a > b ? a : b)) + 1;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppTopBar(
        title: widget.reinscription
            ? 'Réinscrire ${widget.membre!.nom}'
            : _creation
                ? 'Nouveau membre'
                : 'Modifier le membre',
        subtitle: _creation || widget.reinscription
            ? 'Registre $_anneeRegistre · N° #$prochainNumero · ${DateFormat('dd/MM/yyyy').format(DateTime.now())}'
            : 'N° de registre #${widget.membre!.numRegistre}',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (!widget.reinscription) ...[
          _champ(_nom, 'Nom complet *', Icons.person_outline_rounded,
              erreur: _erreurs['nom'], caps: TextCapitalization.words),
          const SizedBox(height: 12),
          _champ(_tel, 'Téléphone (WhatsApp)', Icons.phone_outlined, type: TextInputType.phone),
          const SizedBox(height: 12),
          _champ(_profession, 'Profession *', Icons.work_outline_rounded, erreur: _erreurs['profession']),
          const SizedBox(height: 12),
          _champ(_adresse, 'Adresse / Quartier', Icons.place_outlined, dernier: true),
          ],
          SectionLabel(_creation || widget.reinscription ? 'Tontine *' : 'Tontine'),
          ListenableBuilder(listenable: store, builder: (context, _) => _choixTontine(store)),
          if (_erreurs['tontine'] != null) ...[
            const SizedBox(height: 8),
            Text(_erreurs['tontine']!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
          ],
          const SectionLabel('Paiement'),
          Wrap(spacing: 8, children: [
            for (final (valeur, libelle) in [('hebdo', 'Par semaine'), ('mensuel', 'Par mois'), ('journalier', 'Par jour')])
              ChoiceChip(
                label: Text(libelle),
                selected: _frequence == valeur,
                onSelected: (_) {
                  setState(() => _frequence = valeur);
                  _garderBrouillon();
                },
              ),
          ]),
          const SizedBox(height: 8),
          Text(
              _frequence == 'mensuel'
                  ? 'Paie chaque mois les samedis du 2e samedi du mois au 1er samedi du mois suivant, au plus tard ce jour-là.'
                  : _frequence == 'journalier'
                      ? 'Paie du lundi au samedi (6 jours). Le montant saisi est pris chaque jour ; la semaine complète vaut 6 fois ce montant.'
                      : 'Paie chaque samedi.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _enCours ? null : _enregistrer,
            icon: _enCours
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(widget.reinscription
                ? 'Réinscrire pour $_anneeRegistre'
                : _creation
                    ? 'Inscrire le membre'
                    : 'Enregistrer les modifications'),
          ),
        ),
      ),
    );
  }

  Widget _champ(TextEditingController ctrl, String label, IconData icon,
          {String? erreur,
          TextInputType type = TextInputType.text,
          TextCapitalization caps = TextCapitalization.sentences,
          bool dernier = false}) =>
      TextField(
        controller: ctrl,
        keyboardType: type,
        textCapitalization: caps,
        textInputAction: dernier ? TextInputAction.done : TextInputAction.next,
        onChanged: (_) {
          if (erreur != null) setState(() => _erreurs.removeWhere((_, v) => v == erreur));
        },
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon, size: 20), errorText: erreur),
      );

  Widget _choixTontine(TontineStore store) {
    final groupes = store.tontinesParCategorie;
    final categories = _ordre.where(groupes.containsKey).toList();
    if (categories.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final categorie = _categorie ?? categories.first;
    final options = [...?groupes[categorie]]..sort((a, b) => a.montant.compareTo(b.montant));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in categories)
          ChoiceChip(
            label: Text(_libelles[c] ?? c),
            selected: c == categorie,
            showCheckmark: false,
            onSelected: (_) => setState(() => _categorie = c),
          ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in options)
          ChoiceChip(
            label: Text('${_fmt.format(t.montant)} F'),
            selected: _tontine?.id == t.id,
            showCheckmark: false,
            selectedColor: AppColors.gold,
            labelStyle: TextStyle(
                fontWeight: FontWeight.w700,
                color: _tontine?.id == t.id ? AppColors.navyDark : AppColors.text),
            onSelected: (_) {
              setState(() {
                _tontine = t;
                _libre = false;
                _erreurs.remove('tontine');
              });
              _garderBrouillon();
            },
          ),
        ChoiceChip(
          label: const Text('Autre montant'),
          selected: _libre,
          showCheckmark: false,
          selectedColor: AppColors.gold,
          labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _libre ? AppColors.navyDark : AppColors.text),
          onSelected: (_) {
            setState(() {
              _libre = true;
              _tontine = null;
            });
            _garderBrouillon();
          },
        ),
      ]),
      if (_libre) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _montantLibre,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() => _erreurs.remove('tontine')),
          decoration: const InputDecoration(
              labelText: 'Montant par semaine (F)', prefixIcon: Icon(Icons.edit_outlined, size: 20)),
        ),
      ],
      if (_libre && (_montantSaisi ?? 0) >= 100) ...[
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Montant libre · ${_fmt.format(_montantSaisi)} F par semaine',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
            ),
          ]),
        ),
      ],
      if (!_libre && _tontine != null) ...[
        const SizedBox(height: 12),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text('${_tontine!.nom} · ${_fmt.format(_tontine!.montant)} F par semaine',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.text)),
            ),
          ]),
        ),
      ],
    ]);
  }
}

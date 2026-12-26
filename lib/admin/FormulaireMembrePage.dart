import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

/// Inscription ou modification d'un membre sur une page fixe : le bouton reste au-dessus du clavier
/// et la tontine se choisit sur place. Renvoie le membre enregistré.
class FormulaireMembrePage extends StatefulWidget {
  final Membre? membre;
  const FormulaireMembrePage({super.key, this.membre});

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
  final _fmt = NumberFormat('#,###', 'fr_FR');

  late TontineModel? _tontine = widget.membre?.tontine;
  late String? _categorie = widget.membre?.tontine?.categorie;
  late String _frequence = widget.membre?.frequence ?? 'hebdo';
  final _erreurs = <String, String>{};
  bool _enCours = false;

  bool get _creation => widget.membre == null;

  @override
  void initState() {
    super.initState();
    if (TontineStore().tontines.isEmpty) TontineStore().chargerTontines();
  }

  @override
  void dispose() {
    for (final c in [_nom, _tel, _profession, _adresse]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _valider() {
    _erreurs
      ..clear()
      ..addAll({
        if (_nom.text.trim().isEmpty) 'nom': 'Le nom est obligatoire.',
        if (_profession.text.trim().isEmpty) 'profession': 'La profession est obligatoire.',
        if (_creation && _tontine == null) 'tontine': 'Choisissez la tontine du membre.',
      });
    setState(() {});
    return _erreurs.isEmpty;
  }

  Future<void> _enregistrer() async {
    FocusScope.of(context).unfocus();
    if (!_valider()) return;
    final data = {
      'nom': _nom.text.trim(),
      'telephone': _tel.text.trim(),
      'adresse': _adresse.text.trim(),
      'profession': _profession.text.trim(),
      if (_tontine != null) 'tontine_id': _tontine!.id,
      'frequence': _frequence,
    };
    setState(() => _enCours = true);
    try {
      final res = _creation
          ? await ApiService().creerMembre(data)
          : await ApiService().modifierMembre(widget.membre!.id, data);
      final membre = Membre.fromJson(res);
      if (_creation) {
        TontineStore().ajouterMembre(membre);
      } else {
        TontineStore().mettreAJourMembre(membre);
      }
      if (mounted) Navigator.pop(context, membre);
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Impossible de joindre le serveur.', error: true);
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = TontineStore();
    final prochainNumero = (store.membres.isEmpty
            ? 0
            : store.membres.map((m) => m.numRegistre).reduce((a, b) => a > b ? a : b)) +
        1;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppTopBar(
        title: _creation ? 'Nouveau membre' : 'Modifier le membre',
        subtitle: _creation
            ? 'N° de registre #$prochainNumero · ${DateFormat('dd/MM/yyyy').format(DateTime.now())}'
            : 'N° de registre #${widget.membre!.numRegistre}',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          _champ(_nom, 'Nom complet *', Icons.person_outline_rounded,
              erreur: _erreurs['nom'], caps: TextCapitalization.words),
          const SizedBox(height: 12),
          _champ(_tel, 'Téléphone (WhatsApp)', Icons.phone_outlined, type: TextInputType.phone),
          const SizedBox(height: 12),
          _champ(_profession, 'Profession *', Icons.work_outline_rounded, erreur: _erreurs['profession']),
          const SizedBox(height: 12),
          _champ(_adresse, 'Adresse / Quartier', Icons.place_outlined, dernier: true),
          SectionLabel(_creation ? 'Tontine *' : 'Tontine'),
          ListenableBuilder(listenable: store, builder: (context, _) => _choixTontine(store)),
          if (_erreurs['tontine'] != null) ...[
            const SizedBox(height: 8),
            Text(_erreurs['tontine']!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
          ],
          const SectionLabel('Paiement'),
          Wrap(spacing: 8, children: [
            for (final (valeur, libelle) in [('hebdo', 'Par semaine'), ('mensuel', 'Par mois')])
              ChoiceChip(
                label: Text(libelle),
                selected: _frequence == valeur,
                onSelected: (_) => setState(() => _frequence = valeur),
              ),
          ]),
          const SizedBox(height: 8),
          Text(
              _frequence == 'mensuel'
                  ? 'Paie chaque mois la mise × le nombre de samedis du mois (4 ou 5), au plus tard le dernier samedi.'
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
            label: Text(_creation ? 'Inscrire le membre' : 'Enregistrer les modifications'),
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
            onSelected: (_) => setState(() {
              _tontine = t;
              _erreurs.remove('tontine');
            }),
          ),
      ]),
      if (_tontine != null) ...[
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

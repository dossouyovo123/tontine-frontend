import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

String _normaliser(String s) {
  const avec = 'àâäáãçéèêëíìîïñóòôöõúùûüýÿœ';
  const sans = 'aaaaaceeeeiiiinooooouuuuyyo';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = avec.indexOf(c);
    b.write(i < 0 ? c : sans[i]);
  }
  return b.toString();
}

/// Vrai si chaque mot cherché apparaît dans le nom (sans accents, dans n'importe quel ordre)
/// ou est le début du n° de registre.
bool correspondRecherche(String nom, int? registre, String requete) {
  final n = _normaliser(nom), r = registre?.toString() ?? '';
  return _normaliser(requete)
      .split(RegExp(r'\s+'))
      .where((m) => m.isNotEmpty)
      .every((mot) => n.contains(mot) || (r.isNotEmpty && r.startsWith(mot)));
}

/// Membres actifs (non abandonnés), triés par nom : seuls concernés par une distribution ou une sanction.
/// Un n° de registre exact passe en premier.
List<Membre> rechercherMembresActifs(Iterable<Membre> membres, String requete) {
  final mots = _normaliser(requete).split(RegExp(r'\s+')).where((m) => m.isNotEmpty).toList();
  final trouves = membres
      .where((m) => m.isActive && !m.aAbandonne && correspondRecherche(m.nom, m.numRegistre, requete))
      .toList()
    ..sort((a, b) => _normaliser(a.nom).compareTo(_normaliser(b.nom)));
  final exact = trouves.indexWhere((m) => mots.length == 1 && '${m.numRegistre}' == mots.first);
  if (exact > 0) trouves.insert(0, trouves.removeAt(exact));
  return trouves;
}

/// Écran plein de choix d'un membre actif ; null si on revient en arrière.
Future<Membre?> choisirMembre(BuildContext context, {required String titre, Iterable<Membre> Function()? membres}) =>
    Navigator.push<Membre>(
        context,
        MaterialPageRoute(builder: (_) => _ChoixMembre(titre: titre, membres: membres ?? () => TontineStore().membres)));

class _ChoixMembre extends StatefulWidget {
  final String titre;
  final Iterable<Membre> Function() membres;
  const _ChoixMembre({required this.titre, required this.membres});

  @override
  State<_ChoixMembre> createState() => _ChoixMembreState();
}

class _ChoixMembreState extends State<_ChoixMembre> {
  static final _fmt = NumberFormat('#,###', 'fr_FR');
  String _requete = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(title: widget.titre, subtitle: 'Membres actifs uniquement'),
        body: ListenableBuilder(
          listenable: TontineStore(),
          builder: (context, _) {
            final liste = rechercherMembresActifs(widget.membres(), _requete);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  onChanged: (v) => setState(() => _requete = v),
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    hintText: 'Nom, prénom ou n° de registre',
                    prefixIcon: Icon(Icons.search_rounded, color: AppColors.textMuted),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                child: Text('${liste.length} membre${liste.length > 1 ? 's' : ''} actif${liste.length > 1 ? 's' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              ),
              Expanded(
                child: liste.isEmpty
                    ? const EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Aucun membre trouvé',
                        message: 'Essayez une partie du nom ou le n° de registre.')
                    : ListView.separated(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: liste.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, indent: 76),
                        itemBuilder: (_, i) {
                          final m = liste[i];
                          return InkWell(
                            onTap: () => Navigator.pop(context, m),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              child: Row(children: [
                                InitialsAvatar(name: m.nom, size: 44),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(m.nom,
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text)),
                                    const SizedBox(height: 3),
                                    Text('N° ${m.numRegistre} · ${_fmt.format(m.totalCotiseCfa)} CFA cotisés',
                                        style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                                  ]),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]);
          },
        ),
      );
}

import 'dart:math';

import 'package:flutter/material.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

/// Gestion des comptes admins, réservée au principal.
class AdminsPage extends StatefulWidget {
  const AdminsPage({super.key});

  @override
  State<AdminsPage> createState() => _AdminsPageState();
}

class _AdminsPageState extends State<AdminsPage> {
  List<Map<String, dynamic>> _admins = [];
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await ApiService().getAdmins();
      setState(() => _admins = res.cast<Map<String, dynamic>>());
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Impossible de joindre le serveur.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _actifs => _admins.where((a) => a['is_active'] == true).length;

  Future<void> _basculer(Map<String, dynamic> admin) async {
    final actif = admin['is_active'] == true;
    if (actif) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Désactiver ${admin['nom']} ?'),
          content: const Text(
              'Sa session est fermée immédiatement et il ne pourra plus se connecter. '
              'Ses encaissements restent dans l\'historique.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger, minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Désactiver'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      if (actif) {
        await ApiService().desactiverAdmin(admin['id'] as int);
      } else {
        await ApiService().reactiverAdmin(admin['id'] as int);
      }
      if (!mounted) return;
      showAppSnack(context, actif ? '${admin['nom']} est désactivé.' : '${admin['nom']} est réactivé.');
      _charger();
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    }
  }

  Future<void> _creer() async {
    final cree = await showFormSheet<Map<String, String>>(
      context: context,
      title: 'Nouvel administrateur',
      subtitle: 'Il pourra encaisser et ajouter des membres. '
          'Il choisira son propre mot de passe à la première connexion.',
      builder: (ctx) => const _AdminForm(),
    );
    if (cree == null || !mounted) return;
    _charger();
    await showDialog<void>(
      context: context,
      builder: (ctx) => _AccesDialog(nom: cree['nom']!, email: cree['email']!, motDePasse: cree['password']!),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: 'Administrateurs',
          subtitle: _isLoading ? null : '$_actifs actif${_actifs > 1 ? 's' : ''} sur ${_admins.length}',
          actions: [AppBarAction(icon: Icons.refresh_rounded, tooltip: 'Actualiser', onPressed: _charger)],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _creer,
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Nouvel admin', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        body: RefreshIndicator(onRefresh: _charger, child: _contenu()),
      );

  Widget _contenu() {
    if (_isLoading && _admins.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ListView(children: [
        const SizedBox(height: 80),
        EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Chargement impossible',
            message: _error,
            actionLabel: 'Réessayer',
            onAction: _charger),
      ]);
    }
    final principal = _admins.where((a) => a['role'] == 'principal').toList();
    final secondaires = _admins.where((a) => a['role'] != 'principal').toList();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
      const SectionLabel('Principal'),
      for (final a in principal) _AdminCard(admin: a),
      SectionLabel('Équipe', trailing: Text('${secondaires.length}',
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w600))),
      if (secondaires.isEmpty)
        const AppCard(
          child: EmptyState(
            icon: Icons.group_add_rounded,
            title: 'Aucun administrateur secondaire',
            message: 'Ajoutez les personnes qui encaissent avec vous.',
          ),
        )
      else
        for (final a in secondaires)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _AdminCard(admin: a, onToggle: () => _basculer(a)),
          ),
    ]);
  }
}

class _AdminCard extends StatelessWidget {
  final Map<String, dynamic> admin;
  final VoidCallback? onToggle;
  const _AdminCard({required this.admin, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final actif = admin['is_active'] == true;
    final principal = admin['role'] == 'principal';
    final provisoire = admin['must_change_password'] == true;
    final nom = (admin['nom'] ?? '') as String;
    final telephone = (admin['telephone'] ?? '') as String;

    return AppCard(
      color: actif ? null : const Color(0xFFFAFAFB),
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Row(children: [
        InitialsAvatar(name: nom, size: 46, muted: !actif),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nom,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: actif ? AppColors.text : AppColors.textMuted)),
            const SizedBox(height: 2),
            Text([admin['email'], if (telephone.isNotEmpty) telephone].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (principal)
                const StatusPill(label: 'Principal', color: AppColors.warning, icon: Icons.workspace_premium_rounded)
              else
                const StatusPill(label: 'Secondaire', color: AppColors.navy),
              if (!actif)
                const StatusPill(label: 'Désactivé', color: AppColors.textMuted, icon: Icons.block_rounded)
              else if (provisoire)
                const StatusPill(label: 'Première connexion attendue', color: AppColors.warning, icon: Icons.schedule_rounded)
              else
                const StatusPill(label: 'Actif', color: AppColors.success, icon: Icons.check_rounded),
            ]),
          ]),
        ),
        if (onToggle != null)
          Switch.adaptive(
            value: actif,
            activeTrackColor: AppColors.success,
            onChanged: (_) => onToggle!(),
          ),
      ]),
    );
  }
}

class _AdminForm extends StatefulWidget {
  const _AdminForm();

  @override
  State<_AdminForm> createState() => _AdminFormState();
}

class _AdminFormState extends State<_AdminForm> {
  final _formKey = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _tel = TextEditingController();
  final _email = TextEditingController();
  late final _mdp = TextEditingController(text: _genererMotDePasse());
  bool _envoi = false;

  // Sans caractères ambigus (0/O, 1/l) : le mot de passe est dicté ou recopié.
  static String _genererMotDePasse() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
  }

  @override
  void dispose() {
    for (final c in [_nom, _tel, _email, _mdp]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _envoi = true);
    final data = {
      'nom': _nom.text.trim(),
      'telephone': _tel.text.trim(),
      'email': _email.text.trim(),
      'password': _mdp.text,
    };
    try {
      await ApiService().creerAdmin(data);
      if (mounted) Navigator.pop(context, data);
    } on ApiException catch (e) {
      if (mounted) showAppSnack(context, e.firstError ?? e.message, error: true);
    } catch (_) {
      if (mounted) showAppSnack(context, 'Impossible de joindre le serveur.', error: true);
    } finally {
      if (mounted) setState(() => _envoi = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _nom,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline_rounded)),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Le nom est obligatoire' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
                labelText: 'Email de connexion', prefixIcon: Icon(Icons.alternate_email_rounded)),
            validator: (v) => (v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()))
                ? 'Email invalide'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _tel,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'Téléphone (facultatif)', prefixIcon: Icon(Icons.phone_outlined)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _mdp,
            decoration: InputDecoration(
              labelText: 'Mot de passe provisoire',
              helperText: 'Généré automatiquement, modifiable.',
              prefixIcon: const Icon(Icons.key_rounded),
              suffixIcon: IconButton(
                tooltip: 'Générer un autre',
                icon: const Icon(Icons.autorenew_rounded),
                onPressed: () => setState(() => _mdp.text = _genererMotDePasse()),
              ),
            ),
            validator: (v) => (v == null || v.length < 6) ? 'Au moins 6 caractères' : null,
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _envoi ? null : _valider,
            icon: _envoi
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(_envoi ? 'Création...' : 'Créer le compte'),
          ),
        ]),
      );
}

/// Récapitulatif des accès à transmettre au nouvel administrateur.
class _AccesDialog extends StatelessWidget {
  final String nom;
  final String email;
  final String motDePasse;
  const _AccesDialog({required this.nom, required this.email, required this.motDePasse});

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const IconBadge(icon: Icons.verified_rounded, color: AppColors.success, size: 52),
        title: const Text('Compte créé'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Transmettez ces accès à $nom. Il devra choisir son mot de passe à la première connexion.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
          const SizedBox(height: 16),
          AppCard(
            color: AppColors.background,
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('EMAIL', style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              SelectableText(email, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              const Text('MOT DE PASSE PROVISOIRE',
                  style: TextStyle(fontSize: 10, letterSpacing: 1.1, color: AppColors.textMuted)),
              const SizedBox(height: 2),
              SelectableText(motDePasse,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, letterSpacing: 1.5)),
            ]),
          ),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () => copyWithSnack(context, 'Email : $email\nMot de passe provisoire : $motDePasse',
                'Accès copiés'),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copier'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Terminé'),
          ),
        ],
      );
}

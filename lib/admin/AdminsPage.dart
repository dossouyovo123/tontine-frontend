import 'package:flutter/material.dart';
import '../Core/Tontine_store.dart';

/// Gestion des comptes admins, réservée au principal.
class AdminsPage extends StatefulWidget {
  const AdminsPage({super.key});

  @override
  State<AdminsPage> createState() => _AdminsPageState();
}

class _AdminsPageState extends State<AdminsPage> {
  List<dynamic> _admins = [];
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
      setState(() => _admins = res);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _snack(String msg, Color color) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));

  Future<void> _basculer(Map<String, dynamic> admin) async {
    final actif = admin['is_active'] == true;
    try {
      if (actif) {
        await ApiService().desactiverAdmin(admin['id'] as int);
      } else {
        await ApiService().reactiverAdmin(admin['id'] as int);
      }
      _snack(actif ? '${admin['nom']} désactivé' : '${admin['nom']} réactivé', Colors.green);
      _charger();
    } on ApiException catch (e) {
      _snack(e.message, Colors.red);
    }
  }

  Future<void> _creer() async {
    final nom = TextEditingController();
    final tel = TextEditingController();
    final email = TextEditingController();
    final mdp = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvel administrateur'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: nom, decoration: const InputDecoration(labelText: 'Nom'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Obligatoire' : null),
              TextFormField(controller: tel, decoration: const InputDecoration(labelText: 'Téléphone'),
                  keyboardType: TextInputType.phone),
              TextFormField(controller: email, decoration: const InputDecoration(labelText: 'Email'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => (v == null || !v.contains('@')) ? 'Email invalide' : null),
              TextFormField(controller: mdp,
                  decoration: const InputDecoration(
                      labelText: 'Mot de passe provisoire',
                      helperText: 'À changer au premier login'),
                  validator: (v) => (v == null || v.length < 6) ? 'Au moins 6 caractères' : null),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ANNULER')),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('CRÉER'),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        await ApiService().creerAdmin({
          'nom': nom.text.trim(),
          'telephone': tel.text.trim(),
          'email': email.text.trim(),
          'password': mdp.text,
        });
        _snack('Compte créé. Transmettez le mot de passe provisoire à ${nom.text.trim()}.', Colors.green);
        _charger();
      } on ApiException catch (e) {
        _snack(e.firstError ?? e.message, Colors.red);
      }
    }
    for (final c in [nom, tel, email, mdp]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Administrateurs')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _creer,
          icon: const Icon(Icons.person_add_rounded),
          label: const Text('Ajouter'),
        ),
        body: RefreshIndicator(
          onRefresh: _charger,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ListView(children: [Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!, style: const TextStyle(color: Colors.red)))])
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 88), children: [
                      for (final a in _admins.cast<Map<String, dynamic>>())
                        Card(
                          child: ListTile(
                            leading: Icon(
                              a['role'] == 'principal'
                                  ? Icons.workspace_premium_rounded
                                  : Icons.person_rounded,
                              color: a['is_active'] == true ? Colors.blue : Colors.grey,
                            ),
                            title: Text(a['nom'] as String),
                            subtitle: Text([
                              a['email'],
                              a['role'] == 'principal' ? 'Principal' : 'Secondaire',
                              if (a['must_change_password'] == true) 'mot de passe provisoire',
                              if (a['is_active'] != true) 'désactivé',
                            ].join(' · ')),
                            trailing: a['role'] == 'principal'
                                ? null
                                : Switch(
                                    value: a['is_active'] == true,
                                    onChanged: (_) => _basculer(a),
                                  ),
                          ),
                        ),
                    ]),
        ),
      );
}

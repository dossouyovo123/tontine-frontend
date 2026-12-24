import 'package:flutter/material.dart';
import 'Core/Tontine_store.dart';

/// Affichée après le premier login d'un compte créé avec un mot de passe provisoire.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey      = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl  = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await ApiService().changerMotDePasse(_passwordCtrl.text, _confirmCtrl.text);
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/main');
    } on ApiException catch (e) {
      _erreur(e.firstError ?? e.message);
    } catch (_) {
      _erreur('Erreur réseau. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _erreur(String msg) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.red.shade700));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Nouveau mot de passe'),
          automaticallyImplyLeading: false,
          actions: [
            TextButton(
              onPressed: () async {
                await ApiService().logout();
                TontineStore().reset();
                if (context.mounted) Navigator.pushReplacementNamed(context, '/login');
              },
              child: const Text('Annuler'),
            ),
          ],
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(padding: const EdgeInsets.all(24), children: [
              const Text(
                'Votre compte a été créé avec un mot de passe provisoire. '
                'Choisissez votre propre mot de passe pour continuer.',
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Nouveau mot de passe', border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.length < 6) ? 'Au moins 6 caractères' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'Confirmer le mot de passe', border: OutlineInputBorder()),
                validator: (v) => v != _passwordCtrl.text
                    ? 'Les deux mots de passe sont différents'
                    : null,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isLoading ? null : _valider,
                child: _isLoading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Enregistrer'),
              ),
            ]),
          ),
        ),
      );
}

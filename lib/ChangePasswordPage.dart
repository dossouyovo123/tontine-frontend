import 'package:flutter/material.dart';
import 'Core/Tontine_store.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';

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
  bool _obscure1 = true;
  bool _obscure2 = true;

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

  void _erreur(String msg) => showAppSnack(context, msg, error: true);

  Widget _toggle(bool obscure, VoidCallback onTap) => IconButton(
        tooltip: obscure ? 'Afficher' : 'Masquer',
        icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 20, color: AppColors.textMuted),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppTopBar(
          title: 'Nouveau mot de passe',
          subtitle: 'Première connexion',
          showBack: false,
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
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
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: Form(
              key: _formKey,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 28, 20, 32), children: [
                const IconBadge(icon: Icons.key_rounded, size: 56),
                const SizedBox(height: 20),
                const Text('Choisissez votre mot de passe',
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: AppColors.text)),
                const SizedBox(height: 8),
                const Text(
                  'Votre compte a été créé avec un mot de passe provisoire. '
                  'Choisissez votre propre mot de passe pour continuer.',
                  style: TextStyle(fontSize: 14, color: AppColors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 28),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: _obscure1,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Nouveau mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline_rounded,
                        size: 20, color: AppColors.textMuted),
                    suffixIcon: _toggle(_obscure1, () => setState(() => _obscure1 = !_obscure1)),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 6) ? 'Au moins 6 caractères' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmCtrl,
                  obscureText: _obscure2,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Confirmer le mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline_rounded,
                        size: 20, color: AppColors.textMuted),
                    suffixIcon: _toggle(_obscure2, () => setState(() => _obscure2 = !_obscure2)),
                  ),
                  validator: (v) => v != _passwordCtrl.text
                      ? 'Les deux mots de passe sont différents'
                      : null,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _isLoading ? null : _valider,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Enregistrer', style: TextStyle(fontSize: 16)),
                ),
              ]),
            ),
          ),
        ),
      );
}

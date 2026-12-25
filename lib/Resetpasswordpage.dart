import 'package:flutter/material.dart';
import '../Core/Tontine_store.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';

/// Étape 3 : saisir le nouveau mot de passe.
class ResetPasswordPage extends StatefulWidget {
  final String email;
  final String resetToken;

  const ResetPasswordPage({
    super.key,
    required this.email,
    required this.resetToken,
  });

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl  = TextEditingController();
  bool  _isObscure1   = true;
  bool  _isObscure2   = true;
  bool  _isLoading    = false;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  bool get _isValid {
    final p = _passwordCtrl.text;
    final c = _confirmCtrl.text;
    return p.length >= 6 && p == c;
  }

  Future<void> _resetPassword() async {
    if (!_isValid) {
      if (_passwordCtrl.text.length < 6) {
        _showError('Le mot de passe doit faire au moins 6 caractères');
      } else {
        _showError('Les mots de passe ne correspondent pas');
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ApiService().resetPassword(
        email:                widget.email,
        resetToken:           widget.resetToken,
        password:             _passwordCtrl.text,
        passwordConfirmation: _confirmCtrl.text,
      );

      if (!mounted) return;
      _showSuccessDialog();
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        content: const Column(mainAxisSize: MainAxisSize.min, children: [
          IconBadge(icon: Icons.check_rounded, color: AppColors.success, size: 60),
          SizedBox(height: 20),
          Text(
            'Mot de passe réinitialisé',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppColors.text),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8),
          Text(
            'Votre mot de passe a été mis à jour. '
            'Connectez-vous avec vos nouveaux identifiants.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 13.5, height: 1.5),
          ),
        ]),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            // Vide toute la pile et retourne au login.
            onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false),
            child: const Text('Se connecter'),
          ),
        ],
      ),
    );
  }

  void _showError(String msg) => showAppSnack(context, msg, error: true);

  Widget _toggle(bool obscure, VoidCallback onTap) => IconButton(
        tooltip: obscure ? 'Afficher' : 'Masquer',
        icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 20, color: AppColors.textMuted),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) {
    final confirmSaisie = _confirmCtrl.text.isNotEmpty;
    final identiques = _confirmCtrl.text == _passwordCtrl.text;

    return Scaffold(
      appBar: const AppTopBar(title: 'Nouveau mot de passe', subtitle: 'Étape 3 sur 3'),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
          children: [
            const IconBadge(icon: Icons.lock_reset_rounded, size: 56),
            const SizedBox(height: 20),
            const Text('Définissez votre mot de passe',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: AppColors.text)),
            const SizedBox(height: 8),
            const Text('Choisissez un mot de passe sécurisé d\'au moins 6 caractères.',
                style: TextStyle(fontSize: 14, color: AppColors.textMuted, height: 1.5)),
            const SizedBox(height: 28),

            TextField(
              controller: _passwordCtrl,
              obscureText: _isObscure1,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Nouveau mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.textMuted),
                suffixIcon: _toggle(_isObscure1, () => setState(() => _isObscure1 = !_isObscure1)),
              ),
            ),

            if (_passwordCtrl.text.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildStrengthIndicator(),
            ],
            const SizedBox(height: 16),

            TextField(
              controller: _confirmCtrl,
              obscureText: _isObscure2,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Confirmer le mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.textMuted),
                suffixIcon: _toggle(_isObscure2, () => setState(() => _isObscure2 = !_isObscure2)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: confirmSaisie
                        ? (identiques ? AppColors.success : AppColors.danger)
                        : AppColors.border,
                  ),
                ),
              ),
            ),
            if (confirmSaisie)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Row(children: [
                  Icon(identiques ? Icons.check_rounded : Icons.close_rounded,
                      size: 14, color: identiques ? AppColors.success : AppColors.danger),
                  const SizedBox(width: 6),
                  Text(
                      identiques
                          ? 'Les mots de passe correspondent'
                          : 'Les mots de passe ne correspondent pas',
                      style: TextStyle(
                          fontSize: 12,
                          color: identiques ? AppColors.success : AppColors.danger)),
                ]),
              ),
            const SizedBox(height: 28),

            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: (_isLoading || !_isValid) ? null : _resetPassword,
              child: _isLoading
                  ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                  : const Text('Réinitialiser le mot de passe', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStrengthIndicator() {
    final p   = _passwordCtrl.text;
    int score = 0;
    if (p.length >= 6)                            score++;
    if (p.length >= 10)                           score++;
    if (p.contains(RegExp(r'[A-Z]')))             score++;
    if (p.contains(RegExp(r'[0-9]')))             score++;
    if (p.contains(RegExp(r'[!@#\$%^&*(),.?]'))) score++;

    const colors = [
      AppColors.danger, AppColors.danger, AppColors.warning, AppColors.success, AppColors.success,
    ];
    const labels = ['Très faible', 'Faible', 'Moyen', 'Bon', 'Excellent'];
    final idx    = (score - 1).clamp(0, 4);
    final color  = colors[idx];

    return Row(children: [
      for (var i = 0; i < 5; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: Container(
            height: 4,
            decoration: BoxDecoration(
              color: i < score ? color : AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ],
      const SizedBox(width: 12),
      Text(labels[idx],
          style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
    ]);
  }
}

import 'package:flutter/material.dart';
import '../Core/Tontine_store.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';
import 'Otpverificationpage.dart';

/// Étape 1 : saisir l'email pour recevoir l'OTP.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailCtrl = TextEditingController();
  bool  _isLoading = false;

  @override
  void dispose() { _emailCtrl.dispose(); super.dispose(); }

  Future<void> _envoyerOtp() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _showError('Veuillez entrer une adresse email valide');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ApiService().forgotPassword(email);

      if (!mounted) return;

      // Le backend répond pareil que l'email existe ou non : on passe toujours à l'OTP.
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => OtpVerificationPage(email: email)),
      );
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Erreur réseau. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) => showAppSnack(context, msg, error: true);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppTopBar(title: 'Mot de passe oublié', subtitle: 'Étape 1 sur 3'),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
          children: [
            const _AuthIntro(
              icon: Icons.mark_email_unread_outlined,
              title: 'Réinitialiser l\'accès',
              message: 'Entrez votre email administrateur. '
                  'Vous recevrez un code de vérification à 6 chiffres.',
            ),
            const SizedBox(height: 28),

            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _isLoading ? null : _envoyerOtp(),
              decoration: const InputDecoration(
                labelText: 'Adresse email',
                hintText: 'admin@tontine.com',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 20, color: AppColors.textMuted),
              ),
            ),
            const SizedBox(height: 24),

            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _isLoading ? null : _envoyerOtp,
              child: _isLoading
                  ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                  : const Text('Envoyer le code', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 20),

            const _InfoNote(
              icon: Icons.info_outline_rounded,
              text: 'Le code expire dans 15 minutes. Vérifiez également vos spams.',
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthIntro extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  const _AuthIntro({required this.icon, required this.title, required this.message});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, size: 56),
          const SizedBox(height: 20),
          Text(title,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: AppColors.text)),
          const SizedBox(height: 8),
          Text(message,
              style: const TextStyle(fontSize: 14, color: AppColors.textMuted, height: 1.5)),
        ],
      );
}

class _InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoNote({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.navy.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          Icon(icon, size: 18, color: AppColors.navy),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.4)),
          ),
        ]),
      );
}

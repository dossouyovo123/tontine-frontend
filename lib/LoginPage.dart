import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../Core/Tontine_store.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';
import 'ForgotPasswordPage.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  bool _isObscure = true;
  bool _isLoading = false;

  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _formKey      = GlobalKey<FormState>();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final res = await ApiService().login(
        _emailCtrl.text.trim(),
        _passwordCtrl.text,
      );

      if (!mounted) return;

      // Ne pas charger les membres ici : MainNavigation le fait après la première frame,
      // et le faire aux deux endroits provoquait une course qui renvoyait des 401.
      final provisoire = res['admin']?['must_change_password'] == true;
      Navigator.pushReplacementNamed(context, provisoire ? '/changer-mot-de-passe' : '/main');
    } on ApiException catch (e) {
      _showError(e.firstError ?? e.message);
    } catch (_) {
      _showError('Erreur réseau. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) => showAppSnack(context, msg, error: true);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.navyDark,
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.navyDark, AppColors.navy],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: CustomScrollView(slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(children: [
                  const Expanded(child: SafeArea(bottom: false, child: _Brand())),
                  _sheet(context),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(24, 32, 24, 24 + MediaQuery.of(context).padding.bottom),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Connexion',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: AppColors.text)),
            const SizedBox(height: 6),
            const Text('Accédez à votre espace administrateur.',
                style: TextStyle(fontSize: 14, color: AppColors.textMuted)),
            const SizedBox(height: 28),

            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Email requis';
                if (!v.contains('@')) return 'Email invalide';
                return null;
              },
              decoration: const InputDecoration(
                labelText: 'Adresse email',
                hintText: 'admin@tontine.com',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 20, color: AppColors.textMuted),
              ),
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _passwordCtrl,
              obscureText: _isObscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onEditingComplete: _login,
              validator: (v) {
                if (v == null || v.isEmpty) return 'Mot de passe requis';
                if (v.length < 6) return 'Minimum 6 caractères';
                return null;
              },
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.textMuted),
                suffixIcon: IconButton(
                  tooltip: _isObscure ? 'Afficher' : 'Masquer',
                  icon: Icon(
                      _isObscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppColors.textMuted),
                  onPressed: () => setState(() => _isObscure = !_isObscure),
                ),
              ),
            ),

            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ForgotPasswordPage())),
                child: const Text('Mot de passe oublié ?',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 12),

            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: _isLoading ? null : _login,
              child: _isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                  : const Text('Se connecter', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 24),

            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.shield_outlined, size: 14, color: AppColors.textMuted),
              SizedBox(width: 6),
              Text('Connexion chiffrée et sécurisée',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ]),
          ]),
        ),
      );
}

/// En-tête de marque sur fond bleu nuit.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 48, 24, 40),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 68,
            height: 68,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Image.asset('assets/images/logo.jpeg', fit: BoxFit.cover),
          ),
          const SizedBox(height: 22),
          const Text('J-solution',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6)),
          const SizedBox(height: 14),
          Container(width: 36, height: 2, color: AppColors.gold),
          const SizedBox(height: 14),
          Text('GESTION DE TONTINE',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2.4)),
        ]),
      );
}

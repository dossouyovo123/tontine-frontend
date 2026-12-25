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
        backgroundColor: AppColors.navy,
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Stack(children: [
            // Formes organiques en arrière-plan, comme une signature visuelle.
            const Positioned(top: -70, right: -90, child: _Blob(size: 260, color: AppColors.gold)),
            Positioned(
                top: 120, right: -40,
                child: _Blob(size: 120, color: AppColors.navyLight.withValues(alpha: 0.9))),
            Positioned(
                bottom: -120, left: -100,
                child: _Blob(size: 280, color: AppColors.navyDark.withValues(alpha: 0.6))),
            SafeArea(
              child: CustomScrollView(slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                    child: _form(context),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) => Form(
        key: _formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _Brand(),
          const Spacer(flex: 2),
          const Text('Bonjour,',
              style: TextStyle(
                  color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
          const Text('connectez-vous.',
              style: TextStyle(
                  color: Colors.white, fontSize: 34, fontWeight: FontWeight.w300, letterSpacing: -0.8)),
          const SizedBox(height: 10),
          Text('Votre espace de gestion de tontine.',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 15)),
          const SizedBox(height: 36),

          _GlassField(
            controller: _emailCtrl,
            hint: 'Adresse email',
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Email requis';
              if (!v.contains('@')) return 'Email invalide';
              return null;
            },
          ),
          const SizedBox(height: 14),
          _GlassField(
            controller: _passwordCtrl,
            hint: 'Mot de passe',
            icon: Icons.lock_outline_rounded,
            obscureText: _isObscure,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onEditingComplete: _login,
            validator: (v) {
              if (v == null || v.isEmpty) return 'Mot de passe requis';
              if (v.length < 6) return 'Minimum 6 caractères';
              return null;
            },
            suffix: IconButton(
              tooltip: _isObscure ? 'Afficher' : 'Masquer',
              icon: Icon(_isObscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20, color: Colors.white.withValues(alpha: 0.8)),
              onPressed: () => setState(() => _isObscure = !_isObscure),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ForgotPasswordPage())),
              child: const Text('Mot de passe oublié ?', style: TextStyle(fontWeight: FontWeight.w500)),
            ),
          ),
          const SizedBox(height: 18),

          SizedBox(
            height: 56,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.navy,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.7),
                shape: const StadiumBorder(),
                elevation: 0,
              ),
              onPressed: _isLoading ? null : _login,
              child: _isLoading
                  ? const SizedBox(
                      width: 22, height: 22,
                      child: CircularProgressIndicator(color: AppColors.navy, strokeWidth: 2.2))
                  : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('Se connecter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      SizedBox(width: 10),
                      Icon(Icons.east_rounded, size: 20),
                    ]),
            ),
          ),
          const Spacer(flex: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.shield_outlined, size: 14, color: Colors.white.withValues(alpha: 0.6)),
            const SizedBox(width: 6),
            Text('Connexion chiffrée et sécurisée',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12)),
          ]),
        ]),
      );
}

/// Champ translucide sur fond bleu.
class _GlassField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final VoidCallback? onEditingComplete;
  final FormFieldValidator<String>? validator;
  final Widget? suffix;

  const _GlassField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onEditingComplete,
    this.validator,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: c, width: w));
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onEditingComplete: onEditingComplete,
      validator: validator,
      cursorColor: AppColors.gold,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, size: 20, color: Colors.white.withValues(alpha: 0.8)),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.12),
        contentPadding: const EdgeInsets.symmetric(vertical: 18),
        errorStyle: const TextStyle(color: Color(0xFFFFD7A8)),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.white.withValues(alpha: 0.14)),
        focusedBorder: border(AppColors.gold, 1.4),
        errorBorder: border(const Color(0xFFFFB27A)),
        focusedErrorBorder: border(const Color(0xFFFFB27A), 1.4),
      ),
    );
  }
}

/// Forme organique floue.
class _Blob extends StatelessWidget {
  final double size;
  final Color color;
  const _Blob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(size * 0.62),
            topRight: Radius.circular(size * 0.38),
            bottomLeft: Radius.circular(size * 0.45),
            bottomRight: Radius.circular(size * 0.58),
          ),
        ),
      );
}

/// Logo et nom de l'app, en haut à gauche.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 44,
          height: 44,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
          child: Image.asset('assets/images/logo.jpeg', fit: BoxFit.cover),
        ),
        const SizedBox(width: 12),
        const Text('J-solution',
            style: TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
      ]);
}

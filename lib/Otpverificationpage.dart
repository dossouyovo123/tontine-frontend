import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../Core/Tontine_store.dart';
import 'Core/app_theme.dart';
import 'Core/ui_kit.dart';
import 'Resetpasswordpage.dart';

/// Étape 2 : saisir l'OTP à 6 chiffres.
class OtpVerificationPage extends StatefulWidget {
  final String email;
  const OtpVerificationPage({super.key, required this.email});

  @override
  State<OtpVerificationPage> createState() => _OtpVerificationPageState();
}

class _OtpVerificationPageState extends State<OtpVerificationPage> {
  final List<TextEditingController> _ctrls =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _nodes = List.generate(6, (_) => FocusNode());

  bool _isLoading   = false;
  bool _isResending = false;
  int  _countdown   = 60; // secondes avant de pouvoir renvoyer
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
    WidgetsBinding.instance.addPostFrameCallback((_) => _nodes[0].requestFocus());
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _ctrls) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _startCountdown() {
    _countdown = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_countdown <= 0) { t.cancel(); return; }
      setState(() => _countdown--);
    });
  }

  String get _otp => _ctrls.map((c) => c.text).join();

  Future<void> _verifierOtp() async {
    if (_otp.length < 6) {
      _showSnack('Entrez les 6 chiffres du code', error: true);
      return;
    }
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().verifyOtp(widget.email, _otp);

      if (!mounted) return;

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ResetPasswordPage(
          email:      widget.email,
          resetToken: res['reset_token'],
        )),
      );
    } on ApiException catch (e) {
      _showSnack(e.message, error: true);
      for (final c in _ctrls) {
        c.clear();
      }
      _nodes[0].requestFocus();
    } catch (_) {
      _showSnack('Erreur réseau', error: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _renvoyer() async {
    if (_countdown > 0) return;
    setState(() => _isResending = true);
    try {
      await ApiService().forgotPassword(widget.email);
      _showSnack('Nouveau code envoyé');
      _startCountdown();
      for (final c in _ctrls) {
        c.clear();
      }
      _nodes[0].requestFocus();
    } on ApiException catch (e) {
      _showSnack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    showAppSnack(context, msg, error: error);
  }

  void _onChanged(int index, String value) {
    if (value.isNotEmpty && index < 5) {
      _nodes[index + 1].requestFocus();
    }
    if (value.isEmpty && index > 0) {
      _nodes[index - 1].requestFocus();
    }
    setState(() {}); // met à jour l'état du bouton
  }

  @override
  Widget build(BuildContext context) {
    final complet = _otp.length == 6;
    return Scaffold(
      appBar: const AppTopBar(title: 'Vérification', subtitle: 'Étape 2 sur 3'),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
          children: [
            const IconBadge(icon: Icons.verified_user_outlined, size: 56),
            const SizedBox(height: 20),
            const Text('Saisissez le code',
                style: TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: AppColors.text)),
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 14, color: AppColors.textMuted, height: 1.5),
                children: [
                  const TextSpan(text: 'Un code à 6 chiffres a été envoyé à '),
                  TextSpan(
                    text: widget.email,
                    style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
            const SizedBox(height: 28),

            Row(children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) SizedBox(width: i == 3 ? 16 : 8),
                Expanded(child: _buildOtpBox(i)),
              ],
            ]),
            const SizedBox(height: 28),

            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: (_isLoading || !complet) ? null : _verifierOtp,
              child: _isLoading
                  ? const SizedBox(width: 22, height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2))
                  : const Text('Vérifier le code', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 12),

            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('Pas reçu le code ?',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              _isResending
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : TextButton(
                      onPressed: _countdown == 0 ? _renvoyer : null,
                      child: Text(
                        _countdown > 0 ? 'Renvoyer dans ${_countdown}s' : 'Renvoyer',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
            ]),
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(children: [
                Icon(Icons.schedule_rounded, size: 18, color: AppColors.navy),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Ce code expire dans 15 minutes.',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpBox(int index) {
    final rempli = _ctrls[index].text.isNotEmpty;
    final radius = BorderRadius.circular(12);
    return SizedBox(
      height: 58,
      child: TextField(
        controller: _ctrls[index],
        focusNode: _nodes[index],
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 1,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.navy),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
          filled: true,
          fillColor: rempli ? AppColors.navy.withValues(alpha: 0.05) : AppColors.surface,
          border: OutlineInputBorder(borderRadius: radius),
          enabledBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: rempli ? AppColors.navy : AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: const BorderSide(color: AppColors.navy, width: 1.8),
          ),
        ),
        onChanged: (v) => _onChanged(index, v),
      ),
    );
  }
}

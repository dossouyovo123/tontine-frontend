import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Core/app_theme.dart';

/// Prend le relais de l'écran de lancement Android (même fond, même logo, même place),
/// pour que l'ouverture reste douce, puis s'efface en fondu vers [suivante].
class SplashPage extends StatefulWidget {
  final WidgetBuilder suivante;
  /// Reprend la session enregistrée pendant l'animation : renvoie la page où entrer, ou null pour [suivante].
  final Future<WidgetBuilder?> Function()? reprise;
  const SplashPage({super.key, required this.suivante, this.reprise});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with SingleTickerProviderStateMixin {
  static const _tailleLogo = 140.0;

  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  late final _montee = CurvedAnimation(parent: _anim, curve: const Interval(0, 0.6, curve: Curves.easeOutCubic));
  late final _texte = CurvedAnimation(parent: _anim, curve: const Interval(0.3, 0.75, curve: Curves.easeOut));
  late final _trait = CurvedAnimation(parent: _anim, curve: const Interval(0.55, 1, curve: Curves.easeInOut));
  late final Timer _depart;
  late final Future<WidgetBuilder?> _destination;

  @override
  void initState() {
    super.initState();
    // Lancée tout de suite : la vérification de session se fait pendant l'animation.
    _destination = (widget.reprise?.call() ?? Future.value(null)).catchError((Object _) => null);
    _depart = Timer(const Duration(milliseconds: 2000), _partir);
  }

  Future<void> _partir() async {
    final page = await _destination ?? widget.suivante;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (context, _, _) => page(context),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut), child: child),
    ));
  }

  @override
  void dispose() {
    _depart.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: AnimatedBuilder(
          animation: _anim,
          // SizedBox.expand : sans lui, la pile se réduit à son contenu et se cale en haut à gauche.
          builder: (context, _) => SizedBox.expand(child: Stack(alignment: Alignment.center, children: [
            // Au départ le logo est exactement au centre, comme sur l'écran Android : aucun saut.
            Transform.translate(
              offset: Offset(0, -36 * _montee.value),
              child: Container(
                key: const ValueKey('logo-tontine'),
                width: _tailleLogo,
                height: _tailleLogo,
                decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: 0.28 * _montee.value),
                    blurRadius: 36 * _montee.value,
                    spreadRadius: 2 * _montee.value,
                  ),
                ]),
                child: Image.asset('assets/images/logo_rond.png', width: _tailleLogo, height: _tailleLogo),
              ),
            ),
            Transform.translate(
              offset: Offset(0, _tailleLogo / 2 + 12 + 10 * (1 - _texte.value)),
              child: Opacity(
                opacity: _texte.value,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('J-solution',
                      style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                  const SizedBox(height: 4),
                  Text('Tontine · Association Jésus La Solution',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
                  const SizedBox(height: 18),
                  Container(
                    width: 56 * _trait.value,
                    height: 3,
                    decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
                  ),
                ]),
              ),
            ),
          ])),
        ),
      ),
    );
  }
}

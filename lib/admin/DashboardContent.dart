import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';
import 'CaissePage.dart';
import 'Sanctions.dart';

/// Contenu de l'accueil, séparé de la page pour pouvoir le tester sans API.
class DashboardContent extends StatelessWidget {
  final Map<String, dynamic> data;
  final String nomAdmin;
  final int? caisseDuJour;
  final int semaine;
  final int joursAvantSamedi;
  final bool actualisation;
  final Future<void> Function() onActualiser;
  final ValueChanged<int>? onOnglet;

  const DashboardContent({
    super.key,
    required this.data,
    required this.nomAdmin,
    required this.caisseDuJour,
    required this.semaine,
    required this.joursAvantSamedi,
    required this.actualisation,
    required this.onActualiser,
    this.onOnglet,
  });

  static int _int(dynamic v) {
    if (v is int) return v;
    if (v is double) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  static final _fmt = NumberFormat('#,###', 'fr_FR');
  static String f(int v) => '${_fmt.format(v)} F';

  void _ouvrir(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final m = (data['membres'] as Map?) ?? const {};
    final cs = (data['cotisations_semaine'] as Map?) ?? const {};
    final t = (data['totaux'] as Map?) ?? const {};
    final actifs = _int(m['actifs']);
    final nbPayes = _int(cs['payes']);
    final nbRetard = _int(cs['retard']);
    final sem = data['semaine_courante'] != null ? _int(data['semaine_courante']) : semaine;
    final evolution = ((data['evolution'] as List?) ?? const [])
        .map((e) => (semaine: _int(e['semaine']), montant: _int(e['montant'])))
        .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
      children: [
        _Entete(nom: nomAdmin, actualisation: actualisation, onActualiser: onActualiser),
        const SizedBox(height: 18),
        _HeroSemaine(
          semaine: sem,
          collecte: _int(cs['collecte']),
          payes: nbPayes,
          attendus: nbPayes + nbRetard > 0 ? nbPayes + nbRetard : actifs,
          joursAvantSamedi: joursAvantSamedi,
        ),
        const SizedBox(height: 20),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _ActionRonde(icon: Icons.payments_rounded, label: 'Encaisser', principale: true,
              onTap: () => onOnglet?.call(2)),
          _ActionRonde(icon: Icons.groups_rounded, label: 'Membres',
              onTap: () => onOnglet?.call(1)),
          _ActionRonde(icon: Icons.account_balance_wallet_rounded, label: 'Distribution',
              onTap: () => onOnglet?.call(3)),
          _ActionRonde(icon: Icons.gavel_rounded, label: 'Sanction',
              onTap: () => _ouvrir(context, const SanctionsPage())),
        ]),
        const SizedBox(height: 22),
        Row(children: [
          Expanded(child: _TuileMembres(actifs: actifs, total: _int(m['total']))),
          const SizedBox(width: 12),
          Expanded(
            child: _Tuile(
              icon: Icons.schedule_rounded,
              color: nbRetard > 0 ? AppColors.danger : AppColors.success,
              valeur: '$nbRetard',
              libelle: nbRetard > 1 ? 'membres en retard' : 'membre en retard',
              onTap: () => onOnglet?.call(2),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: _Tuile(
              icon: Icons.gavel_rounded,
              color: AppColors.warning,
              valeur: f(_int(t['sanctions_en_attente'])),
              libelle: 'sanctions en attente',
              onTap: () => _ouvrir(context, const SanctionsPage()),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Tuile(
              icon: Icons.point_of_sale_rounded,
              color: AppColors.navy,
              valeur: caisseDuJour == null ? '…' : f(caisseDuJour!),
              libelle: 'caisse du jour',
              onTap: () => _ouvrir(context, const CaissePage()),
            ),
          ),
        ]),
        if (evolution.isNotEmpty) ...[
          const SizedBox(height: 22),
          _CarteEvolution(points: evolution, courante: sem),
        ],
        const SizedBox(height: 22),
        const _Titre('Bilan de l\'année'),
        const SizedBox(height: 10),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(children: [
            _LigneBilan(icon: Icons.south_west_rounded, color: AppColors.success,
                libelle: 'Cotisations', valeur: f(_int(t['cotisations']))),
            _LigneBilan(icon: Icons.north_east_rounded, color: AppColors.navy,
                libelle: 'Distributions', valeur: f(_int(t['distributions']))),
            _LigneBilan(icon: Icons.task_alt_rounded, color: AppColors.success,
                libelle: 'Sanctions payées', valeur: f(_int(t['sanctions_encaisse']))),
            _LigneBilan(icon: Icons.receipt_long_rounded, color: AppColors.danger,
                libelle: 'Dépenses', valeur: f(_int(data['depenses']?['total']))),
            _LigneBilan(icon: Icons.trending_up_rounded, color: AppColors.gold,
                libelle: 'Bénéfices', valeur: f(_int(data['benefices']?['total'])), derniere: true),
          ]),
        ),
      ],
    );
  }
}

class _Titre extends StatelessWidget {
  final String texte;
  const _Titre(this.texte);
  @override
  Widget build(BuildContext context) => Text(texte,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text));
}

class _Entete extends StatelessWidget {
  final String nom;
  final bool actualisation;
  final Future<void> Function() onActualiser;
  const _Entete({required this.nom, required this.actualisation, required this.onActualiser});

  @override
  Widget build(BuildContext context) {
    final prenom = nom.trim().split(RegExp(r'\s+')).first;
    final date = DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now());
    return Row(children: [
      InitialsAvatar(name: nom.isEmpty ? 'Admin' : nom, size: 46),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${date[0].toUpperCase()}${date.substring(1)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text(prenom.isEmpty ? 'Bonjour' : 'Bonjour, $prenom',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.text, letterSpacing: -0.3)),
        ]),
      ),
      Material(
        color: Colors.white,
        shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: actualisation ? null : onActualiser,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: actualisation
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.navy))
                  : const Icon(Icons.refresh_rounded, color: AppColors.navy, size: 22),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _HeroSemaine extends StatelessWidget {
  final int semaine, collecte, payes, attendus, joursAvantSamedi;
  const _HeroSemaine({
    required this.semaine,
    required this.collecte,
    required this.payes,
    required this.attendus,
    required this.joursAvantSamedi,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = attendus > 0 ? (payes / attendus).clamp(0.0, 1.0) : 0.0;
    final samedi = joursAvantSamedi == 0
        ? 'Collecte aujourd\'hui'
        : 'Samedi dans $joursAvantSamedi j';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
        ),
        boxShadow: [
          BoxShadow(color: AppColors.navy.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 12)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: _Pastille('Semaine $semaine / 52')),
          const SizedBox(width: 8),
          Flexible(child: _Pastille(samedi, icone: Icons.event_rounded)),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          SizedBox(
            width: 104,
            height: 104,
            child: CustomPaint(
              painter: _Anneau(ratio),
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${(ratio * 100).round()} %',
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                  Text('ont payé',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Collecté cette semaine',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12.5)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(DashboardContent.f(collecte),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Container(width: 8, height: 8,
                    decoration: const BoxDecoration(color: AppColors.gold, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('$payes sur $attendus membres',
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
            ]),
          ),
        ]),
      ]),
    );
  }
}

class _Pastille extends StatelessWidget {
  final String texte;
  final IconData? icone;
  const _Pastille(this.texte, {this.icone});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icone != null) ...[
            Icon(icone, size: 13, color: AppColors.gold),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(texte,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

class _Anneau extends CustomPainter {
  final double ratio;
  _Anneau(this.ratio);

  @override
  void paint(Canvas canvas, Size size) {
    const trait = 10.0;
    final rect = Offset.zero & size;
    final zone = rect.deflate(trait / 2);
    canvas.drawArc(zone, 0, 2 * math.pi, false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.14)
          ..style = PaintingStyle.stroke
          ..strokeWidth = trait);
    if (ratio > 0) {
      canvas.drawArc(zone, -math.pi / 2, 2 * math.pi * ratio, false,
          Paint()
            ..color = AppColors.gold
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = trait);
    }
  }

  @override
  bool shouldRepaint(_Anneau old) => old.ratio != ratio;
}

class _ActionRonde extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool principale;
  final VoidCallback onTap;
  const _ActionRonde({required this.icon, required this.label, required this.onTap, this.principale = false});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 76,
          child: Column(children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: principale ? AppColors.gold : Colors.white,
                shape: BoxShape.circle,
                border: principale ? null : Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                      color: (principale ? AppColors.gold : AppColors.navy).withValues(alpha: 0.14),
                      blurRadius: 14,
                      offset: const Offset(0, 6)),
                ],
              ),
              child: Icon(icon, color: principale ? AppColors.navyDark : AppColors.navy, size: 25),
            ),
            const SizedBox(height: 8),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.text)),
          ]),
        ),
      );
}

class _CarteBento extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _CarteBento({required this.child, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            height: 128,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: child,
          ),
        ),
      );
}

class _Tuile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String valeur, libelle;
  final VoidCallback? onTap;
  const _Tuile({required this.icon, required this.color, required this.valeur, required this.libelle, this.onTap});

  @override
  Widget build(BuildContext context) => _CarteBento(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBadge(icon: icon, color: color, size: 34),
            const Spacer(),
            const Icon(Icons.north_east_rounded, size: 16, color: AppColors.textMuted),
          ]),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(valeur,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
          ),
          const SizedBox(height: 2),
          Text(libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
      );
}

class _TuileMembres extends StatelessWidget {
  final int actifs, total;
  const _TuileMembres({required this.actifs, required this.total});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: TontineStore(),
        builder: (context, _) {
          final noms = TontineStore()
              .membres
              .where((m) => m.isActive && !m.aAbandonne)
              .take(3)
              .map((m) => m.nom)
              .toList();
          return _CarteBento(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 34,
                child: noms.isEmpty
                    ? const IconBadge(icon: Icons.groups_rounded, color: AppColors.success, size: 34)
                    : Stack(children: [
                        for (var i = 0; i < noms.length; i++)
                          Positioned(
                            left: i * 22.0,
                            child: Container(
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              padding: const EdgeInsets.all(2),
                              child: InitialsAvatar(name: noms[i], size: 30),
                            ),
                          ),
                      ]),
              ),
              const Spacer(),
              Text('$actifs',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
              const SizedBox(height: 2),
              Text('actifs sur $total membres',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          );
        },
      );
}

class _CarteEvolution extends StatelessWidget {
  final List<({int semaine, int montant})> points;
  final int courante;
  const _CarteEvolution({required this.points, required this.courante});

  @override
  Widget build(BuildContext context) {
    final max = points.map((p) => p.montant).fold<int>(0, math.max);
    final total = points.fold<int>(0, (a, p) => a + p.montant);
    final moyenne = points.isEmpty ? 0 : total ~/ points.length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Titre('Collecte des semaines'),
              SizedBox(height: 2),
              Text('8 dernières semaines',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(DashboardContent.f(moyenne),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.text)),
            const Text('moyenne', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ]),
        ]),
        const SizedBox(height: 18),
        SizedBox(
          height: 130,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final p in points)
              Expanded(
                child: _Barre(
                  semaine: p.semaine,
                  ratio: max > 0 ? p.montant / max : 0,
                  active: p.semaine == courante,
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _Barre extends StatelessWidget {
  final int semaine;
  final double ratio;
  final bool active;
  const _Barre({required this.semaine, required this.ratio, required this.active});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: math.max(ratio, 0.04),
                child: Container(
                  decoration: BoxDecoration(
                    color: active ? AppColors.gold : AppColors.navy.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text('S$semaine',
              style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? AppColors.text : AppColors.textMuted)),
        ]),
      );
}

class _LigneBilan extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String libelle, valeur;
  final bool derniere;
  const _LigneBilan({
    required this.icon,
    required this.color,
    required this.libelle,
    required this.valeur,
    this.derniere = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: derniere ? null : const Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(children: [
          IconBadge(icon: icon, color: color, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(libelle,
                style: const TextStyle(fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w500)),
          ),
          Text(valeur,
              style: const TextStyle(fontSize: 14, color: AppColors.text, fontWeight: FontWeight.w700)),
        ]),
      );
}

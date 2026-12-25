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
    final sem =
        data['semaine_courante'] != null
            ? _int(data['semaine_courante'])
            : semaine;
    final evolution =
        ((data['evolution'] as List?) ?? const [])
            .map(
              (e) => (semaine: _int(e['semaine']), montant: _int(e['montant'])),
            )
            .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 110),
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 14,
            18,
            22,
          ),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
          ),
          child: Column(
            children: [
              _Entete(
                nom: nomAdmin,
                actualisation: actualisation,
                onActualiser: onActualiser,
              ),
              const SizedBox(height: 20),
              _HeroSemaine(
                semaine: sem,
                collecte: _int(cs['collecte']),
                payes: nbPayes,
                attendus: nbPayes + nbRetard > 0 ? nbPayes + nbRetard : actifs,
                joursAvantSamedi: joursAvantSamedi,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _ActionRonde(
                    icon: Icons.payments_rounded,
                    label: 'Encaisser',
                    principale: true,
                    onTap: () => onOnglet?.call(2),
                  ),
                  _ActionRonde(
                    icon: Icons.groups_rounded,
                    label: 'Membres',
                    onTap: () => onOnglet?.call(1),
                  ),
                  _ActionRonde(
                    icon: Icons.account_balance_wallet_rounded,
                    label: 'Distribution',
                    onTap: () => onOnglet?.call(3),
                  ),
                  _ActionRonde(
                    icon: Icons.gavel_rounded,
                    label: 'Sanction',
                    onTap: () => _ouvrir(context, const SanctionsPage()),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: _TuileMembres(
                      actifs: actifs,
                      total: _int(m['total']),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Tuile(
                      icon: Icons.schedule_rounded,
                      color:
                          nbRetard > 0 ? AppColors.danger : AppColors.success,
                      valeur: '$nbRetard',
                      libelle:
                          nbRetard > 1
                              ? 'membres en retard'
                              : 'membre en retard',
                      onTap: () => onOnglet?.call(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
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
                      color: AppColors.gold,
                      valeur: caisseDuJour == null ? '…' : f(caisseDuJour!),
                      libelle: 'caisse du jour',
                      sombre: true,
                      onTap: () => _ouvrir(context, const CaissePage()),
                    ),
                  ),
                ],
              ),
              if (evolution.isNotEmpty) ...[
                const SizedBox(height: 14),
                _CarteEvolution(points: evolution, courante: sem),
              ],
              const SizedBox(height: 14),
              _CarteBilan(
                cotisations: _int(t['cotisations']),
                sanctions: _int(t['sanctions_encaisse']),
                distributions: _int(t['distributions']),
                depenses: _int(data['depenses']?['total']),
                benefices: _int(data['benefices']?['total']),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Entete extends StatelessWidget {
  final String nom;
  final bool actualisation;
  final Future<void> Function() onActualiser;
  const _Entete({
    required this.nom,
    required this.actualisation,
    required this.onActualiser,
  });

  static String _initiales(String nom) {
    final p =
        nom.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    if (p.isEmpty) return 'A';
    return (p.length == 1 ? p.first[0] : p.first[0] + p.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final prenom = nom.trim().split(RegExp(r'\s+')).first;
    final date = DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now());
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.gold,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 2,
            ),
          ),
          child: Text(
            _initiales(nom),
            style: const TextStyle(
              color: AppColors.navyDark,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${date[0].toUpperCase()}${date.substring(1)}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                prenom.isEmpty ? 'Bonjour' : 'Bonjour, $prenom',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
        Material(
          color: Colors.white.withValues(alpha: 0.12),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: actualisation ? null : onActualiser,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child:
                    actualisation
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
              ),
            ),
          ),
        ),
      ],
    );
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
    final samedi =
        joursAvantSamedi == 0
            ? 'Collecte aujourd\'hui'
            : 'Samedi dans $joursAvantSamedi j';
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        color: Colors.white.withValues(alpha: 0.07),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: _Pastille('Semaine $semaine / 52')),
              const SizedBox(width: 8),
              Flexible(child: _Pastille(samedi, icone: Icons.event_rounded)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 104,
                child: CustomPaint(
                  painter: _Anneau(ratio),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(ratio * 100).round()} %',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'ont payé',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Collecté cette semaine',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        DashboardContent.f(collecte),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '$payes sur $attendus membres',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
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
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icone != null) ...[
          Icon(icone, size: 13, color: AppColors.gold),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            texte,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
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
    canvas.drawArc(
      zone,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = trait,
    );
    if (ratio > 0) {
      canvas.drawArc(
        zone,
        -math.pi / 2,
        2 * math.pi * ratio,
        false,
        Paint()
          ..color = AppColors.gold
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = trait,
      );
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
  const _ActionRonde({
    required this.icon,
    required this.label,
    required this.onTap,
    this.principale = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      width: 76,
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: principale ? AppColors.gold : Colors.white,
              shape: BoxShape.circle,
              border: principale ? null : Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: (principale ? AppColors.gold : AppColors.navy)
                      .withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Icon(
              icon,
              color: principale ? AppColors.navyDark : AppColors.navy,
              size: 25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    ),
  );
}

const _ombre = [
  BoxShadow(color: Color(0x0F12305A), blurRadius: 24, offset: Offset(0, 10)),
];

class _Carte extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double? height;
  final bool sombre;
  final VoidCallback? onTap;
  const _Carte({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.height,
    this.sombre = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      color: sombre ? null : Colors.white,
      gradient:
          sombre
              ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navyDark],
              )
              : null,
      boxShadow: _ombre,
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(height: height, padding: padding, child: child),
      ),
    ),
  );
}

class _Tuile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String valeur, libelle;
  final bool sombre;
  final VoidCallback? onTap;
  const _Tuile({
    required this.icon,
    required this.color,
    required this.valeur,
    required this.libelle,
    this.sombre = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => _Carte(
    height: 128,
    sombre: sombre,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: sombre ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const Spacer(),
            Icon(
              Icons.north_east_rounded,
              size: 16,
              color: sombre ? Colors.white54 : AppColors.textMuted,
            ),
          ],
        ),
        const Spacer(),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valeur,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: sombre ? Colors.white : AppColors.text,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          libelle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: sombre ? Colors.white60 : AppColors.textMuted,
          ),
        ),
      ],
    ),
  );
}

class _TuileMembres extends StatelessWidget {
  final int actifs, total;
  const _TuileMembres({required this.actifs, required this.total});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TontineStore(),
    builder: (context, _) {
      final noms =
          TontineStore().membres
              .where((m) => m.isActive && !m.aAbandonne)
              .take(3)
              .map((m) => m.nom)
              .toList();
      return _Carte(
        height: 128,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 34,
              child:
                  noms.isEmpty
                      ? const IconBadge(
                        icon: Icons.groups_rounded,
                        color: AppColors.success,
                        size: 34,
                      )
                      : Stack(
                        children: [
                          for (var i = 0; i < noms.length; i++)
                            Positioned(
                              left: i * 22.0,
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                padding: const EdgeInsets.all(2),
                                child: InitialsAvatar(name: noms[i], size: 30),
                              ),
                            ),
                        ],
                      ),
            ),
            const Spacer(),
            Text(
              '$actifs',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'actifs sur $total membres',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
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
    return _Carte(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Collecte · 8 semaines',
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DashboardContent.f(total),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 118,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final p in points)
                  Expanded(
                    child: _Barre(
                      semaine: p.semaine,
                      montant: p.montant,
                      ratio: max > 0 ? p.montant / max : 0,
                      active: p.semaine == courante,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Barre extends StatelessWidget {
  final int semaine, montant;
  final double ratio;
  final bool active;
  const _Barre({
    required this.semaine,
    required this.montant,
    required this.ratio,
    required this.active,
  });

  static String _court(int v) =>
      v >= 1000000
          ? '${(v / 1000000).toStringAsFixed(1)}M'
          : v >= 1000
          ? '${(v / 1000).round()}k'
          : '$v';

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 18,
        child:
            active && montant > 0
                ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.navyDark,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _court(montant),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
                : null,
      ),
      const SizedBox(height: 4),
      Expanded(
        child: Container(
          width: 10,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(5),
          ),
          child:
              ratio > 0
                  ? FractionallySizedBox(
                    heightFactor: math.max(ratio, 0.08),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors:
                              active
                                  ? const [Color(0xFFB08A35), AppColors.gold]
                                  : [
                                    AppColors.navy.withValues(alpha: 0.55),
                                    AppColors.navyLight.withValues(alpha: 0.55),
                                  ],
                        ),
                      ),
                    ),
                  )
                  : null,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'S$semaine',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? AppColors.text : AppColors.textMuted,
        ),
      ),
    ],
  );
}

class _CarteBilan extends StatelessWidget {
  final int cotisations, sanctions, distributions, depenses, benefices;
  const _CarteBilan({
    required this.cotisations,
    required this.sanctions,
    required this.distributions,
    required this.depenses,
    required this.benefices,
  });

  @override
  Widget build(BuildContext context) {
    final postes = [
      (
        libelle: 'Cotisations',
        montant: cotisations,
        couleur: AppColors.success,
      ),
      (
        libelle: 'Sanctions payées',
        montant: sanctions,
        couleur: AppColors.gold,
      ),
      (
        libelle: 'Distributions',
        montant: distributions,
        couleur: AppColors.navy,
      ),
      (libelle: 'Dépenses', montant: depenses, couleur: AppColors.danger),
    ];
    final somme = postes.fold<int>(0, (a, p) => a + p.montant);
    return _Carte(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Bilan de l\'année',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                '${DateTime.now().year}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Flux(
                  libelle: 'Encaissé',
                  detail: 'cotisations + sanctions',
                  montant: cotisations + sanctions,
                  entree: true,
                ),
              ),
              Container(width: 1, height: 40, color: AppColors.border),
              const SizedBox(width: 16),
              Expanded(
                child: _Flux(
                  libelle: 'Décaissé',
                  detail: 'distributions + dépenses',
                  montant: distributions + depenses,
                  entree: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child:
                  somme == 0
                      ? Container(color: AppColors.background)
                      : Row(
                        children: [
                          for (final p in postes)
                            if (p.montant > 0)
                              Expanded(
                                flex: math.max(
                                  1,
                                  (p.montant * 1000 / somme).round(),
                                ),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 2),
                                  color: p.couleur,
                                ),
                              ),
                        ],
                      ),
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < postes.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(child: _Legende(poste: postes[i])),
                  const SizedBox(width: 12),
                  Expanded(child: _Legende(poste: postes[i + 1])),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.gold,
                  size: 18,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Bénéfices calculés',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  DashboardContent.f(benefices),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Flux extends StatelessWidget {
  final String libelle, detail;
  final int montant;
  final bool entree;
  const _Flux({
    required this.libelle,
    required this.detail,
    required this.montant,
    required this.entree,
  });

  @override
  Widget build(BuildContext context) {
    final couleur = entree ? AppColors.success : AppColors.danger;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              entree
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              size: 14,
              color: couleur,
            ),
            const SizedBox(width: 4),
            Text(
              libelle,
              style: TextStyle(
                fontSize: 12,
                color: couleur,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            DashboardContent.f(montant),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
              letterSpacing: -0.3,
            ),
          ),
        ),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _Legende extends StatelessWidget {
  final ({String libelle, int montant, Color couleur}) poste;
  const _Legende({required this.poste});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: poste.couleur,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              poste.libelle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
            Text(
              DashboardContent.f(poste.montant),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

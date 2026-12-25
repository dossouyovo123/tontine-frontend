import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';
import '../Core/app_theme.dart';
import '../Core/ui_kit.dart';

/// Encaissements du jour par admin. Le secondaire ne reçoit que sa propre ligne.
class CaissePage extends StatefulWidget {
  const CaissePage({super.key});

  @override
  State<CaissePage> createState() => _CaissePageState();
}

class _CaissePageState extends State<CaissePage> {
  final _fmt = NumberFormat('#,###', 'fr_FR');
  DateTime _jour = DateTime.now();
  Map<String, dynamic>? _data;
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final res = await ApiService().getCaisse(DateFormat('yyyy-MM-dd').format(_jour));
      setState(() => _data = res);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Erreur réseau');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _choisirJour() async {
    final jour = await showDatePicker(
      context: context,
      initialDate: _jour,
      firstDate: DateTime(2026),
      lastDate: DateTime.now(),
    );
    if (jour == null) return;
    _jour = jour;
    _charger();
  }

  int _nb(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  @override
  Widget build(BuildContext context) {
    final admins = (_data?['admins'] as List?) ?? [];
    final jour = DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(_jour);

    final List<Widget> contenu;
    if (_isLoading) {
      contenu = const [
        Padding(padding: EdgeInsets.only(top: 80), child: Center(child: CircularProgressIndicator())),
      ];
    } else if (_error != null) {
      contenu = [
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Chargement impossible',
          message: _error,
          actionLabel: 'Réessayer',
          onAction: _charger,
        ),
      ];
    } else if (admins.isEmpty) {
      contenu = [
        EmptyState(
          icon: Icons.point_of_sale_rounded,
          title: 'Aucun encaissement ce jour-là.',
          message: 'Choisissez un autre jour avec le calendrier.',
          actionLabel: 'Changer de jour',
          onAction: _choisirJour,
        ),
      ];
    } else {
      final nbTotal = admins.fold<int>(0, (s, a) => s + _nb(a['nb_encaissements']));
      contenu = [
        HeroCard(
          label: 'Total encaissé',
          value: '${_fmt.format(_data!['total'])} F',
          caption: '$nbTotal encaissement(s) · $jour',
          icon: Icons.account_balance_wallet_outlined,
        ),
        const SectionLabel('Par administrateur'),
        for (final a in admins) ...[
          AppCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(children: [
              InitialsAvatar(name: '${a['nom'] ?? ''}', size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['nom'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text('${a['nb_encaissements']} encaissement(s)',
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ]),
              ),
              const SizedBox(width: 12),
              Text('${_fmt.format(a['total'])} F',
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.text)),
            ]),
          ),
          const SizedBox(height: 8),
        ],
      ];
    }

    return Scaffold(
      appBar: AppTopBar(
        title: 'Caisse du jour',
        subtitle: jour[0].toUpperCase() + jour.substring(1),
        actions: [
          AppBarAction(
            icon: Icons.calendar_month_rounded,
            tooltip: 'Choisir un jour',
            onPressed: _choisirJour,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: contenu,
        ),
      ),
    );
  }
}

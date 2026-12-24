import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../Core/Tontine_store.dart';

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

  @override
  Widget build(BuildContext context) {
    final admins = (_data?['admins'] as List?) ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Caisse du jour'),
        actions: [
          IconButton(icon: const Icon(Icons.calendar_month_rounded), onPressed: _choisirJour),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(DateFormat('EEEE d MMMM yyyy', 'fr_FR').format(_jour),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red))
          else if (admins.isEmpty)
            const Text('Aucun encaissement ce jour-là.')
          else ...[
            for (final a in admins)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person_rounded),
                  title: Text(a['nom'] as String),
                  subtitle: Text('${a['nb_encaissements']} encaissement(s)'),
                  trailing: Text('${_fmt.format(a['total'])} F',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            const Divider(height: 32),
            ListTile(
              title: const Text('Total', style: TextStyle(fontWeight: FontWeight.bold)),
              trailing: Text('${_fmt.format(_data!['total'])} F',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            ),
          ],
        ]),
      ),
    );
  }
}

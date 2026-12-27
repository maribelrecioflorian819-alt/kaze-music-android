import 'package:flutter/material.dart';
import '../services/recap_service.dart';

class RecapScreen extends StatefulWidget {
  final RecapService recapService;
  const RecapScreen({super.key, required this.recapService});

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  List<String> _months = [];
  String? _selectedMonth;
  MonthlyRecap? _recap;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final months = await widget.recapService.getAvailableMonths();
    final selected = _selectedMonth ?? months.first;
    final recap = await widget.recapService.getRecap(selected);
    if (!mounted) return;
    setState(() {
      _months = months;
      _selectedMonth = selected;
      _recap = recap;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recap Mensual'),
        actions: [
          if (_months.isNotEmpty)
            DropdownButton<String>(
              value: _selectedMonth,
              underline: const SizedBox(),
              dropdownColor: const Color(0xFF1E1E2E),
              items: _months
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (val) async {
                if (val == null) return;
                setState(() {
                  _selectedMonth = val;
                  _loading = true;
                });
                await _load();
              },
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: _loading || _recap == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummaryCard(_recap!),
                const SizedBox(height: 16),
                _buildSectionTitle('Top 5 Canciones del Mes'),
                if (_recap!.topTracks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Aún no hay reproducciones este mes.'),
                  )
                else
                  ..._recap!.topTracks.asMap().entries.map((e) {
                    final idx = e.key + 1;
                    final t = e.value;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.deepPurpleAccent,
                        child: Text('#$idx'),
                      ),
                      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(t.artist),
                      trailing: Text('${t.plays}x'),
                    );
                  }),
                const SizedBox(height: 16),
                _buildSectionTitle('Top 5 Artistas'),
                if (_recap!.topArtists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('Escucha música para generar tu ranking.'),
                  )
                else
                  ..._recap!.topArtists.asMap().entries.map((e) {
                    final idx = e.key + 1;
                    final a = e.value;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.teal,
                        child: Text('#$idx'),
                      ),
                      title: Text(a.artist),
                      trailing: Text('${a.plays} plays'),
                    );
                  }),
              ],
            ),
    );
  }

  Widget _buildSummaryCard(MonthlyRecap recap) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6C63FF), Color(0xFF3F3D56)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tu Resumen • ${recap.monthKey}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _statCol('${recap.totalMinutes}', 'Minutos'),
              _statCol('${recap.totalPlays}', 'Reproducciones'),
              _statCol('${recap.uniqueTracks}', 'Canciones'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCol(String val, String label) {
    return Column(
      children: [
        Text(val, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
    );
  }
}

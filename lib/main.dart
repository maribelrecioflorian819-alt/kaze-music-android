import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'models/track.dart';
import 'screens/recap_screen.dart';
import 'services/music_service.dart';
import 'services/recap_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KazeMusicApp());
}

class KazeMusicApp extends StatelessWidget {
  const KazeMusicApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kaze Music',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF12121A),
      ),
      home: const PlayerHomeScreen(),
    );
  }
}

class PlayerHomeScreen extends StatefulWidget {
  const PlayerHomeScreen({super.key});

  @override
  State<PlayerHomeScreen> createState() => _PlayerHomeScreenState();
}

class _PlayerHomeScreenState extends State<PlayerHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  final MusicService _musicService = MusicService();
  final RecapService _recapService = RecapService();
  final AudioPlayer _player = AudioPlayer();

  List<Track> _tracks = [];
  int? _currentIndex;
  bool _searching = false;
  bool _bufferingTrack = false;
  String _statusText = 'Busca en YouTube o pega un enlace de Spotify';
  double _speed = 1.0;
  Timer? _sleepTimer;
  int _sleepMinutes = 0;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _playNext();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _player.dispose();
    _musicService.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _statusText = 'Buscando "$query"...';
    });
    try {
      final results = await _musicService.searchOrResolve(query);
      if (!mounted) return;
      setState(() {
        _tracks = results;
        _searching = false;
        _statusText = results.isEmpty
            ? 'Sin resultados'
            : '${results.length} pistas encontradas';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _statusText = 'Error: $e';
      });
    }
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _tracks.length) return;
    final track = _tracks[index];
    setState(() {
      _currentIndex = index;
      _bufferingTrack = true;
      _statusText = 'Cargando caché sin lag: ${track.title}...';
    });

    try {
      final file = await _musicService.ensureCached(track);
      await _player.setFilePath(file.path);
      await _player.setSpeed(_speed);
      await _player.play();

      await _recapService.recordPlay(
        track,
        seconds: track.duration.inSeconds > 0 ? track.duration.inSeconds : 180,
      );

      if (!mounted) return;
      setState(() {
        _bufferingTrack = false;
        _statusText = 'Reproduciendo: ${track.title}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bufferingTrack = false;
        _statusText = 'Error al reproducir: $e';
      });
    }
  }

  void _playNext() {
    if (_currentIndex == null) return;
    final next = _currentIndex! + 1;
    if (next < _tracks.length) {
      _playAt(next);
    }
  }

  void _playPrev() {
    if (_currentIndex == null) return;
    final prev = _currentIndex! - 1;
    if (prev >= 0) {
      _playAt(prev);
    }
  }

  void _cycleSpeed() async {
    final speeds = [1.0, 1.25, 1.5, 0.75];
    final nextIdx = (speeds.indexOf(_speed) + 1) % speeds.length;
    setState(() => _speed = speeds[nextIdx]);
    await _player.setSpeed(_speed);
  }

  void _setSleepTimer(int minutes) {
    _sleepTimer?.cancel();
    setState(() => _sleepMinutes = minutes);
    if (minutes > 0) {
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        _player.pause();
        if (mounted) {
          setState(() {
            _sleepMinutes = 0;
            _statusText = 'Temporizador finalizado (pausado)';
          });
        }
      });
    }
  }

  Future<void> _openSettingsDialog() async {
    final currentUrl = await _musicService.getBaseUrl();
    final currentKey = await _musicService.getApiKey();
    final urlCtrl = TextEditingController(text: currentUrl);
    final keyCtrl = TextEditingController(text: currentKey);

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Configurar API Sonica'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'URL del Servidor Sonica',
                hintText: 'http://192.168.1.10:3000',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyCtrl,
              decoration: const InputDecoration(
                labelText: 'API Key (opcional)',
                hintText: 'snk_live_...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              await _musicService.saveConfig(urlCtrl.text, keyCtrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                setState(() => _statusText = 'API Sonica guardada');
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTrack =
        (_currentIndex != null && _currentIndex! < _tracks.length)
            ? _tracks[_currentIndex!]
            : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kaze Music'),
        actions: [
          IconButton(
            tooltip: 'Configurar API Sonica',
            icon: const Icon(Icons.settings),
            onPressed: _openSettingsDialog,
          ),
          IconButton(
            tooltip: 'Recap Mensual',
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RecapScreen(recapService: _recapService),
                ),
              );
            },
          ),
          PopupMenuButton<int>(
            tooltip: 'Temporizador',
            icon: Icon(
              _sleepMinutes > 0 ? Icons.bedtime : Icons.bedtime_outlined,
              color: _sleepMinutes > 0 ? Colors.amber : null,
            ),
            onSelected: _setSleepTimer,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('Temporizador: Apagado')),
              PopupMenuItem(value: 15, child: Text('Pausar en 15 min')),
              PopupMenuItem(value: 30, child: Text('Pausar en 30 min')),
              PopupMenuItem(value: 60, child: Text('Pausar en 60 min')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      hintText: 'Buscar canción o URL YouTube / Spotify',
                      filled: true,
                      fillColor: const Color(0xFF1E1E2C),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _searching ? null : _search,
                  child: _searching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Ir'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _statusText,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView.builder(
              itemCount: _tracks.length,
              itemBuilder: (context, index) {
                final t = _tracks[index];
                final isPlaying = _currentIndex == index;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: t.source == TrackSource.spotify
                        ? Colors.green
                        : Colors.redAccent,
                    child: Icon(
                      t.source == TrackSource.spotify
                          ? Icons.music_note
                          : Icons.play_arrow,
                      color: Colors.white,
                    ),
                  ),
                  title: Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          isPlaying ? FontWeight.bold : FontWeight.normal,
                      color: isPlaying ? const Color(0xFF9D94FF) : null,
                    ),
                  ),
                  subtitle: Text(t.artist, maxLines: 1),
                  trailing: isPlaying && _bufferingTrack
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(isPlaying ? Icons.equalizer : Icons.play_circle_outline),
                  onTap: () => _playAt(index),
                );
              },
            ),
          ),
          if (currentTrack != null) _buildMiniPlayer(currentTrack),
        ],
      ),
    );
  }

  Widget _buildMiniPlayer(Track track) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF1D1D2B),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _cycleSpeed,
                child: Text('${_speed}x'),
              ),
              IconButton(
                icon: const Icon(Icons.skip_previous),
                onPressed: _playPrev,
              ),
              IconButton(
                iconSize: 36,
                icon: Icon(
                  _player.playing ? Icons.pause_circle : Icons.play_circle,
                ),
                onPressed: () {
                  if (_player.playing) {
                    _player.pause();
                  } else {
                    _player.play();
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.skip_next),
                onPressed: _playNext,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

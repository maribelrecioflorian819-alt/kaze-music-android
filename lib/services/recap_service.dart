import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/track.dart';

class TrackStat {
  final String title;
  final String artist;
  final int plays;
  final int seconds;

  TrackStat({
    required this.title,
    required this.artist,
    required this.plays,
    required this.seconds,
  });
}

class ArtistStat {
  final String artist;
  final int plays;
  final int seconds;

  ArtistStat({
    required this.artist,
    required this.plays,
    required this.seconds,
  });
}

class MonthlyRecap {
  final String monthKey;
  final int totalPlays;
  final int totalSeconds;
  final int uniqueTracks;
  final List<TrackStat> topTracks;
  final List<ArtistStat> topArtists;

  MonthlyRecap({
    required this.monthKey,
    required this.totalPlays,
    required this.totalSeconds,
    required this.uniqueTracks,
    required this.topTracks,
    required this.topArtists,
  });

  int get totalMinutes => (totalSeconds / 60).round();
}

class RecapService {
  static const _storageKey = 'kaze_monthly_recap_v1';

  String currentMonthKey([DateTime? now]) {
    final dt = now ?? DateTime.now();
    final m = dt.month.toString().padLeft(2, '0');
    return '${dt.year}-$m';
  }

  Future<Map<String, dynamic>> _loadRaw() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> _saveRaw(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(data));
  }

  Future<void> recordPlay(Track track, {int seconds = 180}) async {
    final data = await _loadRaw();
    final month = currentMonthKey();
    final monthMap = (data[month] as Map<String, dynamic>?) ?? {};
    final tracksMap = (monthMap['tracks'] as Map<String, dynamic>?) ?? {};

    final existing = (tracksMap[track.id] as Map<String, dynamic>?) ??
        {
          'title': track.title,
          'artist': track.artist,
          'plays': 0,
          'seconds': 0,
        };

    existing['plays'] = (existing['plays'] as int) + 1;
    existing['seconds'] = (existing['seconds'] as int) + seconds;
    tracksMap[track.id] = existing;
    monthMap['tracks'] = tracksMap;
    data[month] = monthMap;

    await _saveRaw(data);
  }

  Future<List<String>> getAvailableMonths() async {
    final data = await _loadRaw();
    final keys = data.keys.toList()..sort((a, b) => b.compareTo(a));
    if (keys.isEmpty) {
      keys.add(currentMonthKey());
    }
    return keys;
  }

  Future<MonthlyRecap> getRecap(String monthKey) async {
    final data = await _loadRaw();
    final monthMap = (data[monthKey] as Map<String, dynamic>?) ?? {};
    final tracksMap = (monthMap['tracks'] as Map<String, dynamic>?) ?? {};

    int totalPlays = 0;
    int totalSeconds = 0;
    final List<TrackStat> trackStats = [];
    final Map<String, ArtistStat> artistAgg = {};

    for (final entry in tracksMap.values) {
      final m = entry as Map<String, dynamic>;
      final title = m['title'] as String? ?? 'Desconocido';
      final artist = m['artist'] as String? ?? 'Artista';
      final plays = m['plays'] as int? ?? 0;
      final secs = m['seconds'] as int? ?? 0;

      totalPlays += plays;
      totalSeconds += secs;
      trackStats.add(TrackStat(
        title: title,
        artist: artist,
        plays: plays,
        seconds: secs,
      ));

      final prev = artistAgg[artist];
      artistAgg[artist] = ArtistStat(
        artist: artist,
        plays: (prev?.plays ?? 0) + plays,
        seconds: (prev?.seconds ?? 0) + secs,
      );
    }

    trackStats.sort((a, b) => b.plays.compareTo(a.plays));
    final artistList = artistAgg.values.toList()
      ..sort((a, b) => b.plays.compareTo(a.plays));

    return MonthlyRecap(
      monthKey: monthKey,
      totalPlays: totalPlays,
      totalSeconds: totalSeconds,
      uniqueTracks: trackStats.length,
      topTracks: trackStats.take(5).toList(),
      topArtists: artistList.take(5).toList(),
    );
  }
}

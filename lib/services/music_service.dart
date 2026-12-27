import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';

class MusicService {
  static const _prefBaseUrl = 'sonica_base_url';
  static const _prefApiKey = 'sonica_api_key';

  final YoutubeExplode _yt = YoutubeExplode();

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefBaseUrl) ?? 'http://10.0.2.2:3000';
  }

  Future<String> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefApiKey) ?? '';
  }

  Future<void> saveConfig(String baseUrl, String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    await prefs.setString(_prefBaseUrl, cleanUrl);
    await prefs.setString(_prefApiKey, apiKey.trim());
  }

  Future<Map<String, String>> _headers() async {
    final key = await getApiKey();
    if (key.isEmpty) return {};
    return {'x-api-key': key};
  }

  Future<Directory> _getCacheDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/kaze_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _cacheKey(String id) {
    return sha256.convert(utf8.encode(id)).toString().substring(0, 16);
  }

  Future<File?> getCachedFile(Track track) async {
    final dir = await _getCacheDir();
    for (final ext in ['wav', 'm4a']) {
      final file = File('${dir.path}/${_cacheKey(track.id)}.$ext');
      if (await file.exists() && await file.length() > 0) {
        return file;
      }
    }
    return null;
  }

  List<Track> _parseSonicaTracks(dynamic decoded, String baseUrl) {
    List<dynamic> rawList = [];
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic>) {
      if (decoded['tracks'] is List) {
        rawList = decoded['tracks'] as List;
      } else if (decoded['results'] is List) {
        rawList = decoded['results'] as List;
      } else if (decoded['data'] is List) {
        rawList = decoded['data'] as List;
      }
    }

    return rawList.map((item) {
      final m = item as Map<String, dynamic>;
      final id = (m['id'] ?? m['trackId'] ?? m['youtubeId'] ?? '').toString();
      final title = (m['title'] ?? 'Sin título').toString();
      final artist = (m['artist'] ?? m['author'] ?? 'Sonica').toString();
      final durationSec = (m['duration'] is num) ? (m['duration'] as num).toInt() : 180;
      final sourceStr = (m['source'] ?? '').toString().toLowerCase();
      final streamPath = (m['streamUrl'] ?? '/api/music/stream/$id').toString();
      final fullStreamUrl = streamPath.startsWith('http') ? streamPath : '$baseUrl$streamPath';

      return Track(
        id: id.isEmpty ? title : id,
        title: title,
        artist: artist,
        duration: Duration(seconds: durationSec),
        source: sourceStr.contains('spotify') ? TrackSource.spotify : TrackSource.youtube,
        queryOrUrl: fullStreamUrl,
        thumbnailUrl: m['thumbnailUrl'] as String?,
      );
    }).toList();
  }

  Future<List<Track>> getCatalog() async {
    final baseUrl = await getBaseUrl();
    final uri = Uri.parse('$baseUrl/api/music/catalog');
    final resp = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) {
      throw Exception('Sonica API error (${resp.statusCode})');
    }
    return _parseSonicaTracks(jsonDecode(resp.body), baseUrl);
  }

  Future<List<Track>> searchOrResolve(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return getCatalog();

    final baseUrl = await getBaseUrl();
    final uri = Uri.parse(
      '$baseUrl/api/music/search?q=${Uri.encodeComponent(trimmed)}&source=all',
    );
    final resp = await http.get(uri, headers: await _headers()).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception('Sonica API error (${resp.statusCode})');
    }
    return _parseSonicaTracks(jsonDecode(resp.body), baseUrl);
  }

  /// Descarga desde Sonica (/api/music/download/:id o /api/music/stream/:id) y guarda en caché local.
  Future<File> ensureCached(Track track) async {
    final existing = await getCachedFile(track);
    if (existing != null) return existing;

    final baseUrl = await getBaseUrl();
    final downloadUrl = track.queryOrUrl.startsWith('http')
        ? track.queryOrUrl.replaceFirst('/api/music/stream/', '/api/music/download/')
        : '$baseUrl/api/music/download/${track.id}';

    final resp = await http
        .get(Uri.parse(downloadUrl), headers: await _headers())
        .timeout(const Duration(seconds: 30));

    if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
      throw Exception('No se pudo descargar audio de Sonica (${resp.statusCode})');
    }

    final dir = await _getCacheDir();
    final finalFile = File('${dir.path}/${_cacheKey(track.id)}.wav');
    await finalFile.writeAsBytes(resp.bodyBytes, flush: true);
    return finalFile;
  }

  Future<void> clearCache() async {
    final dir = await _getCacheDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  void dispose() {
    _yt.close();
  }
}

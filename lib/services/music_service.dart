import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/track.dart';

class MusicService {
  final YoutubeExplode _yt = YoutubeExplode();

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
    final file = File('${dir.path}/${_cacheKey(track.id)}.m4a');
    if (await file.exists() && await file.length() > 0) {
      return file;
    }
    return null;
  }

  Future<List<Track>> searchOrResolve(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return [];

    if (trimmed.contains('open.spotify.com') || trimmed.startsWith('spotify:')) {
      final track = await _resolveSpotify(trimmed);
      return [track];
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final video = await _yt.videos.get(trimmed);
      return [
        Track(
          id: video.id.value,
          title: video.title,
          artist: video.author,
          duration: video.duration ?? Duration.zero,
          source: TrackSource.youtube,
          queryOrUrl: video.url,
          thumbnailUrl: video.thumbnails.highResUrl,
        )
      ];
    }

    final results = await _yt.search.search(trimmed);
    return results.take(12).map((v) {
      return Track(
        id: v.id.value,
        title: v.title,
        artist: v.author,
        duration: v.duration ?? Duration.zero,
        source: TrackSource.youtube,
        queryOrUrl: v.url,
        thumbnailUrl: v.thumbnails.mediumResUrl,
      );
    }).toList();
  }

  Future<Track> _resolveSpotify(String url) async {
    final uri = Uri.parse('https://open.spotify.com/oembed?url=${Uri.encodeComponent(url)}');
    final resp = await http.get(uri);
    if (resp.statusCode != 200) {
      throw Exception('No se pudo obtener información de Spotify (${resp.statusCode})');
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final title = (data['title'] as String?) ?? 'Spotify Track';
    final author = (data['author_name'] as String?) ?? 'Spotify';
    final thumb = data['thumbnail_url'] as String?;

    final searchResults = await _yt.search.search('$title $author audio');
    if (searchResults.isEmpty) {
      throw Exception('No se encontró el audio para "$title"');
    }
    final first = searchResults.first;
    return Track(
      id: first.id.value,
      title: title,
      artist: author,
      duration: first.duration ?? Duration.zero,
      source: TrackSource.spotify,
      queryOrUrl: first.url,
      thumbnailUrl: thumb ?? first.thumbnails.mediumResUrl,
    );
  }

  /// Descarga y guarda en caché local para reproducción sin lag y offline.
  Future<File> ensureCached(Track track) async {
    final existing = await getCachedFile(track);
    if (existing != null) return existing;

    final manifest = await _yt.videos.streamsClient.getManifest(track.id);
    StreamInfo? streamInfo;
    if (manifest.audioOnly.isNotEmpty) {
      final mp4Audio = manifest.audioOnly
          .where((s) => s.container.name.toLowerCase() == 'mp4')
          .toList();
      streamInfo = mp4Audio.isNotEmpty
          ? mp4Audio.withHighestBitrate()
          : manifest.audioOnly.withHighestBitrate();
    } else if (manifest.muxed.isNotEmpty) {
      streamInfo = manifest.muxed.withHighestBitrate();
    }

    if (streamInfo == null) {
      throw Exception('No se encontró flujo de audio disponible para ${track.title}');
    }

    final stream = _yt.videos.streamsClient.get(streamInfo);

    final dir = await _getCacheDir();
    final tempFile = File('${dir.path}/${_cacheKey(track.id)}.tmp');
    final finalFile = File('${dir.path}/${_cacheKey(track.id)}.m4a');

    final sink = tempFile.openWrite();
    await stream.pipe(sink);
    await sink.flush();
    await sink.close();

    if (!await tempFile.exists() || await tempFile.length() == 0) {
      throw Exception('El archivo de audio descargado está vacío');
    }

    await tempFile.rename(finalFile.path);
    return finalFile;
  }

  Future<int> getCacheSizeBytes() async {
    final dir = await _getCacheDir();
    int total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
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

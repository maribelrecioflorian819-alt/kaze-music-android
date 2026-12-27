enum TrackSource { youtube, spotify }

class Track {
  final String id;
  final String title;
  final String artist;
  final Duration duration;
  final TrackSource source;
  final String queryOrUrl;
  final String? thumbnailUrl;

  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.source,
    required this.queryOrUrl,
    this.thumbnailUrl,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'durationMs': duration.inMilliseconds,
        'source': source.name,
        'queryOrUrl': queryOrUrl,
        'thumbnailUrl': thumbnailUrl,
      };

  factory Track.fromJson(Map<String, dynamic> json) => Track(
        id: json['id'] as String,
        title: json['title'] as String,
        artist: json['artist'] as String,
        duration: Duration(milliseconds: (json['durationMs'] as num?)?.toInt() ?? 0),
        source: (json['source'] == 'spotify') ? TrackSource.spotify : TrackSource.youtube,
        queryOrUrl: json['queryOrUrl'] as String,
        thumbnailUrl: json['thumbnailUrl'] as String?,
      );
}

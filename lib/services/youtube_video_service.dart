import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class VideoStreamItem {
  final String id;
  final String title;
  final String channel;
  final String thumbnailUrl;
  final Duration duration;
  final DateTime? uploadDate;
  final String uploadDateText;

  const VideoStreamItem({
    required this.id,
    required this.title,
    required this.channel,
    required this.thumbnailUrl,
    required this.duration,
    this.uploadDate,
    this.uploadDateText = '',
  });
}

class ResolvedVideoStream {
  final Uri url;
  final Map<String, String> headers;
  final String qualityLabel;

  const ResolvedVideoStream({
    required this.url,
    required this.headers,
    required this.qualityLabel,
  });
}

class YoutubeVideoService {
  static final YoutubeVideoService instance = YoutubeVideoService._();
  YoutubeVideoService._();

  final YoutubeExplode _yt = YoutubeExplode();

  // Tokenless clients supporting muxed MP4 video+audio streams
  static const List<YoutubeApiClient> _videoClients = [
    YoutubeApiClient.android,
    YoutubeApiClient.visionOs,
  ];

  Future<List<VideoStreamItem>> searchVideos(String query, {int limit = 16}) async {
    try {
      var results = await _yt.search
          .search(query, filter: SortFilters.uploadDate)
          .timeout(const Duration(seconds: 12));
      if (results.isEmpty) {
        results = await _yt.search.search(query).timeout(const Duration(seconds: 12));
      }
      final items = results.take(limit).map((v) {
        return VideoStreamItem(
          id: v.id.value,
          title: v.title,
          channel: v.author,
          thumbnailUrl: v.thumbnails.highResUrl.isNotEmpty
              ? v.thumbnails.highResUrl
              : 'https://i.ytimg.com/vi/${v.id.value}/hqdefault.jpg',
          duration: v.duration ?? Duration.zero,
          uploadDate: v.uploadDate,
          uploadDateText: v.uploadDateRaw ?? '',
        );
      }).toList();

      // Sort strictly newest first, oldest below
      items.sort((a, b) {
        final da = a.uploadDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.uploadDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });
      return items;
    } catch (e) {
      print('YoutubeVideoService search error: $e');
      return [];
    }
  }

  Future<ResolvedVideoStream?> resolveMuxedStream(String videoId) async {
    for (final client in _videoClients) {
      try {
        final manifest = await _yt.videos.streams
            .getManifest(
              videoId,
              ytClients: [client],
              requireWatchPage: false,
            )
            .timeout(const Duration(seconds: 10));

        final muxed = manifest.muxed.toList();
        if (muxed.isEmpty) continue;

        // Prefer MP4 muxed stream up to 720p for smooth mobile ExoPlayer playback
        muxed.sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
        final chosen = muxed.firstWhere(
          (s) => s.container.name.toLowerCase() == 'mp4' && s.videoResolution.height <= 720,
          orElse: () => muxed.first,
        );

        final ua = client.payload['context']?['client']?['userAgent'];
        final headers = <String, String>{
          if (ua is String) 'User-Agent': ua,
          'Accept': '*/*',
          'Connection': 'keep-alive',
          for (final entry in client.headers.entries) entry.key: '${entry.value}',
        };

        return ResolvedVideoStream(
          url: chosen.url,
          headers: headers,
          qualityLabel: chosen.qualityLabel,
        );
      } catch (e) {
        print('YoutubeVideoService resolve error (${client.toString()}): $e');
      }
    }
    return null;
  }
}

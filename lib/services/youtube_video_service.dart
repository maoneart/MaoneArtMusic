import 'dart:io';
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

class VideoQualityOption {
  final String label; // e.g. "1080p", "720p", "480p", "360p"
  final int height;
  final Uri url;
  final bool isMuxed;
  final Map<String, String>? headers;

  const VideoQualityOption({
    required this.label,
    required this.height,
    required this.url,
    required this.isMuxed,
    this.headers,
  });
}

class VideoStreamBundle {
  final List<VideoQualityOption> options;
  final Uri? audioUrl;
  final Map<String, String> headers;

  const VideoStreamBundle({
    required this.options,
    required this.audioUrl,
    required this.headers,
  });

  VideoQualityOption get defaultOption {
    // Prefer 720p if available, otherwise highest <= 720p, otherwise first
    for (final opt in options) {
      if (opt.height == 720) return opt;
    }
    for (final opt in options) {
      if (opt.height <= 720) return opt;
    }
    return options.first;
  }
}

class YoutubeVideoService {
  static final YoutubeVideoService instance = YoutubeVideoService._();
  YoutubeVideoService._();

  final YoutubeExplode _yt = YoutubeExplode();

  // Clients supporting direct MP4 (H.264 avc1) + AAC audio & HLS fallback
  static const List<YoutubeApiClient> _videoClients = [
    YoutubeApiClient.android,
    YoutubeApiClient.tv,
    YoutubeApiClient.visionOs,
  ];

  Future<bool> _probeUrl(Uri url, Map<String, String> headers) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.getUrl(url).timeout(const Duration(seconds: 4));
      headers.forEach((k, v) {
        if (k.toLowerCase() != 'connection') {
          req.headers.set(k, v);
        }
      });
      req.headers.set('Range', 'bytes=0-1');
      final res = await req.close().timeout(const Duration(seconds: 4));
      await res.drain<void>().catchError((_) {});
      return res.statusCode >= 200 && res.statusCode < 400;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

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

  Future<VideoStreamBundle?> resolveStreamBundle(String videoId) async {
    VideoStreamBundle? fallbackBundle;

    for (final client in _videoClients) {
      try {
        final manifest = await _yt.videos.streams
            .getManifest(
              videoId,
              ytClients: [client],
              requireWatchPage: false,
            )
            .timeout(const Duration(seconds: 10));

        final ua = client.payload['context']?['client']?['userAgent'];
        final headers = <String, String>{
          if (ua is String) 'User-Agent': ua,
          'Accept': '*/*',
          for (final entry in client.headers.entries)
            if (entry.key.toLowerCase() != 'connection') entry.key: '${entry.value}',
        };

        // Pick best compatible AAC/M4A audio for adaptive HD streams
        Uri? audioUrl;
        final audios = manifest.audioOnly.toList();
        if (audios.isNotEmpty) {
          audios.sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
          final aac = audios.firstWhere(
            (a) => a.audioCodec.toLowerCase().contains('mp4a') || a.container.name.toLowerCase() == 'mp4',
            orElse: () => audios.first,
          );
          audioUrl = aac.url;
        }

        final Map<int, VideoQualityOption> byHeight = {};

        // 1. Highest priority: Adaptive videoOnly H.264 (avc1) MP4 + verified AAC audioOnly (reliable 480p/720p/1080p on Android ExoPlayer)
        if (audioUrl != null) {
          final vOnly = manifest.videoOnly
              .where((v) => !v.videoCodec.toLowerCase().contains('av01'))
              .toList();
          // Prefer H.264 (avc1) + MP4 for universal Android hardware decoder compatibility
          vOnly.sort((a, b) {
            final aAvc = a.videoCodec.toLowerCase().contains('avc1') ? 1 : 0;
            final bAvc = b.videoCodec.toLowerCase().contains('avc1') ? 1 : 0;
            if (aAvc != bAvc) return bAvc.compareTo(aAvc);
            final aMp4 = a.container.name.toLowerCase() == 'mp4' ? 1 : 0;
            final bMp4 = b.container.name.toLowerCase() == 'mp4' ? 1 : 0;
            if (aMp4 != bMp4) return bMp4.compareTo(aMp4);
            return b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond);
          });
          for (final v in vOnly) {
            final h = v.videoResolution.height;
            if (h >= 360 && h <= 1080 && !byHeight.containsKey(h)) {
              byHeight[h] = VideoQualityOption(
                label: '${h}p',
                height: h,
                url: v.url,
                isMuxed: false,
                headers: headers,
              );
            }
          }
        }

        // 2. Fallback: HLS streams (only muxed HLS or with verified audio)
        for (final hls in manifest.hls) {
          if (hls is! VideoStreamInfo) continue;
          final vHls = hls as VideoStreamInfo;
          final hasAudio = hls is AudioStreamInfo;
          if (!hasAudio && audioUrl == null) continue;
          final h = vHls.videoResolution.height;
          if (h >= 360 && h <= 1080 && !byHeight.containsKey(h)) {
            byHeight[h] = VideoQualityOption(
              label: '${h}p',
              height: h,
              url: hls.url,
              isMuxed: hasAudio,
              headers: headers,
            );
          }
        }

        // 3. Always include muxed streams (360p/720p single-URL fallback)
        for (final m in manifest.muxed) {
          final h = m.videoResolution.height;
          if (!byHeight.containsKey(h)) {
            byHeight[h] = VideoQualityOption(
              label: '${h}p',
              height: h,
              url: m.url,
              isMuxed: true,
              headers: headers,
            );
          }
        }

        if (byHeight.isEmpty) continue;

        final options = byHeight.values.toList()
          ..sort((a, b) => b.height.compareTo(a.height));

        final bundle = VideoStreamBundle(
          options: options,
          audioUrl: audioUrl,
          headers: headers,
        );
        fallbackBundle ??= bundle;

        // Verify both the default option URL AND audioUrl (if adaptive) are reachable
        final testOpt = bundle.defaultOption;
        Future<bool> checkReachable(Map<String, String> h) async {
          final videoOk = await _probeUrl(testOpt.url, h);
          if (!videoOk) return false;
          if (!testOpt.isMuxed && audioUrl != null) {
            return await _probeUrl(audioUrl, h);
          }
          return true;
        }

        if (await checkReachable(headers)) {
          return bundle;
        }
        // Retry probe with minimal headers (no User-Agent/custom headers)
        if (await checkReachable(const {})) {
          return VideoStreamBundle(
            options: options
                .map((o) => VideoQualityOption(
                      label: o.label,
                      height: o.height,
                      url: o.url,
                      isMuxed: o.isMuxed,
                      headers: const {},
                    ))
                .toList(),
            audioUrl: audioUrl,
            headers: const {},
          );
        }
      } catch (e) {
        print('YoutubeVideoService resolve error (${client.toString()}): $e');
      }
    }
    return fallbackBundle;
  }
}

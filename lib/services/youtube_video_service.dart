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
  final String sourceTag;

  const VideoQualityOption({
    required this.label,
    required this.height,
    required this.url,
    required this.isMuxed,
    this.headers,
    this.sourceTag = 'mp4',
  });

  String get uniqueKey => '${label}_${sourceTag}_${isMuxed ? "mux" : "dash"}';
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

  // Tokenless anti-throttle clients (visionOs first, same as locked audio engine)
  static const List<YoutubeApiClient> _videoClients = [
    YoutubeApiClient.visionOs,
    YoutubeApiClient.android,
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

        final List<VideoQualityOption> rawOptions = [];
        final Set<String> seenKeys = {};

        void addOpt(VideoQualityOption opt) {
          if (seenKeys.add(opt.uniqueKey)) {
            rawOptions.add(opt);
          }
        }

        // 1. Reliable single-URL muxed MP4 streams (360p/720p) - fastest startup & zero desync
        for (final m in manifest.muxed) {
          final h = m.videoResolution.height;
          if (h >= 240 && h <= 1080) {
            addOpt(VideoQualityOption(
              label: '${h}p',
              height: h,
              url: m.url,
              isMuxed: true,
              headers: headers,
              sourceTag: 'muxed',
            ));
          }
        }

        // 2. Adaptive videoOnly H.264 (avc1) MP4 + AAC audioOnly (480p/720p/1080p)
        if (audioUrl != null) {
          final vOnly = manifest.videoOnly
              .where((v) => !v.videoCodec.toLowerCase().contains('av01'))
              .toList();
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
            if (h >= 360 && h <= 1080) {
              addOpt(VideoQualityOption(
                label: '${h}p',
                height: h,
                url: v.url,
                isMuxed: false,
                headers: headers,
                sourceTag: 'dash',
              ));
            }
          }
        }

        // 3. HLS streams fallback (prefer muxed HLS)
        for (final hls in manifest.hls) {
          if (hls is! VideoStreamInfo) continue;
          final vHls = hls as VideoStreamInfo;
          final hasAudio = hls is AudioStreamInfo;
          if (!hasAudio && audioUrl == null) continue;
          final h = vHls.videoResolution.height;
          if (h >= 360 && h <= 1080) {
            addOpt(VideoQualityOption(
              label: '${h}p',
              height: h,
              url: hls.url,
              isMuxed: hasAudio,
              headers: headers,
              sourceTag: 'hls',
            ));
          }
        }

        if (rawOptions.isEmpty) continue;

        // Sort: higher resolution first, and for equal resolution prefer muxed -> dash -> hls
        int sourceRank(String tag) {
          if (tag == 'muxed') return 0;
          if (tag == 'dash') return 1;
          return 2;
        }

        rawOptions.sort((a, b) {
          final hCmp = b.height.compareTo(a.height);
          if (hCmp != 0) return hCmp;
          return sourceRank(a.sourceTag).compareTo(sourceRank(b.sourceTag));
        });

        // Keep unique labels for UI chip display while keeping muxed fallback if needed
        final Map<String, VideoQualityOption> displayByLabel = {};
        for (final o in rawOptions) {
          displayByLabel.putIfAbsent(o.label, () => o);
        }
        // Ensure at least one muxed option exists at the end as emergency fallback
        final muxedBackup = rawOptions.where((o) => o.isMuxed).toList();
        final options = displayByLabel.values.toList();
        for (final mb in muxedBackup) {
          if (!options.any((o) => o.uniqueKey == mb.uniqueKey)) {
            options.add(mb);
          }
        }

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
                      sourceTag: o.sourceTag,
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

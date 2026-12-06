import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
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
  final Uri? audioUrl;
  final bool isMuxed;
  final Map<String, String>? headers;
  final String sourceTag;

  const VideoQualityOption({
    required this.label,
    required this.height,
    required this.url,
    this.audioUrl,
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

  // Fast clients only (visionOs + android) + parallel Piped so resolve completes in ~2-4s
  static const List<YoutubeApiClient> _videoClients = [
    YoutubeApiClient.visionOs,
    YoutubeApiClient.android,
  ];

  String _clientTag(YoutubeApiClient client) {
    if (identical(client, YoutubeApiClient.visionOs)) return 'vos';
    if (identical(client, YoutubeApiClient.android)) return 'and';
    return 'yt';
  }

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

  static const List<String> _pipedInstances = [
    'https://pipedapi.kavin.rocks',
    'https://pipedapi.adminforge.de',
    'https://api.piped.yt',
  ];

  /// LibreTube / GoTube style Piped API extractor (parallel instances, 2.5s max)
  Future<({List<VideoQualityOption> opts, Uri? audioUrl, Map<String, String> headers})?> _fetchPipedOptions(
    String videoId,
  ) async {
    try {
      final results = await Future.wait(
        _pipedInstances.map((base) async {
          try {
            final res = await http
                .get(Uri.parse('$base/streams/$videoId'))
                .timeout(const Duration(milliseconds: 2500));
            if (res.statusCode != 200) return null;
            final data = json.decode(res.body);
            if (data is! Map) return null;

            final List<VideoQualityOption> opts = [];
            Uri? bestAudio;
            final audios = data['audioStreams'];
            if (audios is List && audios.isNotEmpty) {
              final sortedAud = List<Map>.from(audios.whereType<Map>())
                ..sort((a, b) => ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));
              final aUrl = sortedAud.first['url']?.toString();
              if (aUrl != null && aUrl.isNotEmpty) bestAudio = Uri.tryParse(aUrl);
            }

            final videos = data['videoStreams'];
            if (videos is List) {
              for (final v in videos.whereType<Map>()) {
                final urlStr = v['url']?.toString();
                final h = (v['height'] as num?)?.toInt() ??
                    int.tryParse((v['quality']?.toString() ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ??
                    0;
                final videoOnly = v['videoOnly'] == true;
                if (urlStr == null || urlStr.isEmpty || h < 360 || h > 1080) continue;
                if (videoOnly && bestAudio == null) continue;
                final uri = Uri.tryParse(urlStr);
                if (uri == null) continue;
                opts.add(VideoQualityOption(
                  label: '${h}p',
                  height: h,
                  url: uri,
                  audioUrl: videoOnly ? bestAudio : null,
                  isMuxed: !videoOnly,
                  headers: const {},
                  sourceTag: videoOnly ? 'pip_dash' : 'pip_mux',
                ));
              }
            }

            final hlsStr = data['hls']?.toString();
            if (hlsStr != null && hlsStr.isNotEmpty) {
              final hlsUri = Uri.tryParse(hlsStr);
              if (hlsUri != null) {
                opts.add(VideoQualityOption(
                  label: '720p',
                  height: 720,
                  url: hlsUri,
                  isMuxed: true,
                  headers: const {},
                  sourceTag: 'pip_hls',
                ));
              }
            }

            if (opts.isNotEmpty) {
              return (opts: opts, audioUrl: bestAudio, headers: const <String, String>{});
            }
          } catch (_) {}
          return null;
        }),
      );
      for (final r in results) {
        if (r != null) return r;
      }
    } catch (_) {}
    return null;
  }

  Future<VideoStreamBundle?> resolveStreamBundle(String videoId) async {
    final List<VideoQualityOption> allOptions = [];
    final Set<String> seenKeys = {};
    Uri? primaryAudioUrl;
    Map<String, String> primaryHeaders = const {};

    final pipedFuture = _fetchPipedOptions(videoId);

    // Fetch manifests from all clients concurrently (fast, ~3-6s total)
    final results = await Future.wait([
      pipedFuture,
      ..._videoClients.map((client) async {
        try {
          final manifest = await _yt.videos.streams
              .getManifest(
                videoId,
                ytClients: [client],
                requireWatchPage: false,
              )
              .timeout(const Duration(seconds: 4));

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

          final tag = _clientTag(client);
          final List<VideoQualityOption> clientOpts = [];

          // 1. Reliable single-URL muxed MP4 streams
          for (final m in manifest.muxed) {
            final h = m.videoResolution.height;
            if (h >= 240 && h <= 1080) {
              clientOpts.add(VideoQualityOption(
                label: '${h}p',
                height: h,
                url: m.url,
                isMuxed: true,
                headers: headers,
                sourceTag: '${tag}_mux',
              ));
            }
          }

          // 2. Adaptive videoOnly H.264 (avc1) MP4 + AAC audioOnly (reliable 480p/720p/1080p)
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
                clientOpts.add(VideoQualityOption(
                  label: '${h}p',
                  height: h,
                  url: v.url,
                  audioUrl: audioUrl,
                  isMuxed: false,
                  headers: headers,
                  sourceTag: '${tag}_dash',
                ));
              }
            }
          }

          // 3. HLS streams
          for (final hls in manifest.hls) {
            if (hls is! VideoStreamInfo) continue;
            final vHls = hls as VideoStreamInfo;
            final hasAudio = hls is AudioStreamInfo;
            if (!hasAudio && audioUrl == null) continue;
            final h = vHls.videoResolution.height;
            if (h >= 360 && h <= 1080) {
              clientOpts.add(VideoQualityOption(
                label: '${h}p',
                height: h,
                url: hls.url,
                audioUrl: hasAudio ? null : audioUrl,
                isMuxed: hasAudio,
                headers: headers,
                sourceTag: '${tag}_hls',
              ));
            }
          }

          return (opts: clientOpts, audioUrl: audioUrl, headers: headers);
        } catch (e) {
          print('YoutubeVideoService resolve error (${client.toString()}): $e');
          return null;
        }
      }),
    ]);

    for (final r in results) {
      if (r == null) continue;
      primaryAudioUrl ??= r.audioUrl;
      if (primaryHeaders.isEmpty && r.headers.isNotEmpty) {
        primaryHeaders = r.headers;
      }
      for (final opt in r.opts) {
        if (seenKeys.add(opt.uniqueKey)) {
          allOptions.add(opt);
        }
      }
    }

    if (allOptions.isEmpty) return null;

    int sourceRank(VideoQualityOption o) {
      if (o.sourceTag.endsWith('_mux')) return 0;
      if (o.sourceTag.endsWith('_hls') && o.isMuxed) return 1;
      if (o.sourceTag.endsWith('_dash')) return 2;
      return 3;
    }

    allOptions.sort((a, b) {
      final hCmp = b.height.compareTo(a.height);
      if (hCmp != 0) return hCmp;
      return sourceRank(a).compareTo(sourceRank(b));
    });

    return VideoStreamBundle(
      options: allOptions,
      audioUrl: primaryAudioUrl,
      headers: primaryHeaders,
    );
  }
}

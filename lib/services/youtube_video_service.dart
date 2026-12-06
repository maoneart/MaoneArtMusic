import 'dart:convert';
import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class _ProxyEntry {
  final Uri target;
  final Map<String, String> headers;
  const _ProxyEntry(this.target, this.headers);
}

/// Local HTTP stream proxy (yt-dlp / NewPipe style):
/// Preserves exact client User-Agent & headers across ExoPlayer redirects,
/// Range chunks, and HLS (.m3u8) sub-playlists/segments so 720p/1080p don't 403.
class _LocalVideoProxy {
  static final _LocalVideoProxy instance = _LocalVideoProxy._();
  _LocalVideoProxy._();

  HttpServer? _server;
  int _port = 0;
  int _seq = 0;
  final Map<String, _ProxyEntry> _entries = {};
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  Future<void> ensureStarted() async {
    if (_server != null) return;
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _port = _server!.port;
    _server!.listen(_handleRequest, onError: (_) {});
  }

  Uri register(Uri target, Map<String, String> headers, {bool isHls = false}) {
    if (_entries.length > 240) {
      final keysToDrop = _entries.keys.take(80).toList();
      for (final k in keysToDrop) {
        _entries.remove(k);
      }
    }
    final token = 'v${++_seq}_${DateTime.now().millisecondsSinceEpoch}';
    _entries[token] = _ProxyEntry(target, headers);
    final ext = isHls ? '.m3u8' : '.mp4';
    return Uri.parse('http://127.0.0.1:$_port/stream$ext?t=$token');
  }

  Future<void> _handleRequest(HttpRequest req) async {
    final res = req.response;
    try {
      final token = req.uri.queryParameters['t'];
      final entry = token != null ? _entries[token] : null;
      if (entry == null) {
        res.statusCode = HttpStatus.notFound;
        await res.close();
        return;
      }

      final upstreamReq = await _http.openUrl(req.method, entry.target);
      upstreamReq.followRedirects = true;
      upstreamReq.maxRedirects = 6;
      // Clear default dart:io User-Agent so exact client User-Agent applies
      upstreamReq.headers.removeAll(HttpHeaders.userAgentHeader);
      entry.headers.forEach((k, v) {
        if (k.toLowerCase() != 'connection' && k.toLowerCase() != 'host') {
          upstreamReq.headers.set(k, v);
        }
      });
      final range = req.headers.value(HttpHeaders.rangeHeader);
      if (range != null && range.isNotEmpty) {
        upstreamReq.headers.set(HttpHeaders.rangeHeader, range);
      }

      final upstreamRes = await upstreamReq.close();
      final ct = upstreamRes.headers.contentType?.mimeType.toLowerCase() ?? '';
      final isPlaylist = ct.contains('mpegurl') ||
          req.uri.path.endsWith('.m3u8') ||
          entry.target.path.endsWith('.m3u8');

      if (isPlaylist && upstreamRes.statusCode >= 200 && upstreamRes.statusCode < 300) {
        final body = await utf8.decodeStream(upstreamRes);
        final rewritten = _rewriteM3u8(body, entry.target, entry.headers);
        final bytes = utf8.encode(rewritten);
        res.statusCode = upstreamRes.statusCode;
        res.headers.set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl; charset=utf-8');
        res.headers.contentLength = bytes.length;
        res.add(bytes);
        await res.close();
        return;
      }

      res.statusCode = upstreamRes.statusCode;
      final copyHeaders = [
        HttpHeaders.contentTypeHeader,
        HttpHeaders.contentLengthHeader,
        HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader,
      ];
      for (final h in copyHeaders) {
        final val = upstreamRes.headers.value(h);
        if (val != null) res.headers.set(h, val);
      }
      await upstreamRes.pipe(res);
    } catch (_) {
      try {
        res.statusCode = HttpStatus.badGateway;
        await res.close();
      } catch (_) {}
    }
  }

  String _rewriteM3u8(String content, Uri baseUrl, Map<String, String> headers) {
    final lines = const LineSplitter().convert(content);
    final out = StringBuffer();
    final uriAttrRe = RegExp(r'URI="([^"]+)"');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        out.writeln(line);
      } else if (trimmed.startsWith('#')) {
        final replaced = line.replaceAllMapped(uriAttrRe, (m) {
          final raw = m.group(1)!;
          final resolved = baseUrl.resolve(raw);
          final subHls = resolved.path.contains('.m3u8') || resolved.path.contains('playlist');
          final proxied = register(resolved, headers, isHls: subHls);
          return 'URI="$proxied"';
        });
        out.writeln(replaced);
      } else {
        final resolved = baseUrl.resolve(trimmed);
        final subHls = resolved.path.contains('.m3u8') || resolved.path.contains('playlist');
        final proxied = register(resolved, headers, isHls: subHls);
        out.writeln(proxied.toString());
      }
    }
    return out.toString();
  }
}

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

  // yt-dlp 2026 client stack: visionOs (no-JS) + tvDowngraded + android + safari
  static const List<YoutubeApiClient> _videoClients = [
    YoutubeApiClient.visionOs,
    YoutubeApiClient.tvDowngraded,
    YoutubeApiClient.android,
    YoutubeApiClient.safari,
  ];

  String _clientTag(YoutubeApiClient client) {
    if (identical(client, YoutubeApiClient.visionOs)) return 'vos';
    if (identical(client, YoutubeApiClient.tvDowngraded)) return 'tvd';
    if (identical(client, YoutubeApiClient.android)) return 'and';
    if (identical(client, YoutubeApiClient.safari)) return 'saf';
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

  Future<VideoStreamBundle?> resolveStreamBundle(String videoId) async {
    final List<VideoQualityOption> allOptions = [];
    final Set<String> seenKeys = {};
    Uri? primaryAudioUrl;
    Map<String, String> primaryHeaders = const {};

    // Fetch manifests from all clients concurrently (fast, ~3-6s total)
    final results = await Future.wait(
      _videoClients.map((client) async {
        try {
          final manifest = await _yt.videos.streams
              .getManifest(
                videoId,
                ytClients: [client],
                requireWatchPage: false,
              )
              .timeout(const Duration(seconds: 7));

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
    );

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

    // Route streams through _LocalVideoProxy so ExoPlayer keeps exact client headers & HLS segments
    await _LocalVideoProxy.instance.ensureStarted();
    final proxiedOptions = allOptions.map((o) {
      final hdrs = o.headers ?? primaryHeaders;
      final isHls = o.sourceTag.endsWith('_hls');
      final proxiedVideoUrl = _LocalVideoProxy.instance.register(o.url, hdrs, isHls: isHls);
      final proxiedAudio = o.audioUrl != null
          ? _LocalVideoProxy.instance.register(o.audioUrl!, hdrs, isHls: false)
          : null;
      return VideoQualityOption(
        label: o.label,
        height: o.height,
        url: proxiedVideoUrl,
        audioUrl: proxiedAudio,
        isMuxed: o.isMuxed,
        headers: const {},
        sourceTag: o.sourceTag,
      );
    }).toList();

    final proxiedPrimaryAudio = primaryAudioUrl != null
        ? _LocalVideoProxy.instance.register(primaryAudioUrl, primaryHeaders, isHls: false)
        : null;

    return VideoStreamBundle(
      options: proxiedOptions,
      audioUrl: proxiedPrimaryAudio,
      headers: const {},
    );
  }
}

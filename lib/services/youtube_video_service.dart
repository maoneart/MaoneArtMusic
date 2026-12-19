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
  final String label; // e.g. "Auto HD", "1080p", "720p", "480p", "360p"
  final int height;
  final Uri url;
  final Uri? audioUrl;
  final bool isMuxed;
  final bool isHls;
  final Map<String, String>? headers;
  final String sourceTag;

  const VideoQualityOption({
    required this.label,
    required this.height,
    required this.url,
    this.audioUrl,
    required this.isMuxed,
    this.isHls = false,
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
    // Prioritas #1: Master HLS (Auto HD — 1 URL berisi 360p-1080p + audio AAC terintegrasi)
    for (final opt in options) {
      if (opt.isHls && opt.isMuxed) return opt;
    }
    // Prioritas #2: Muxed MP4 langsung (1 URL video+audio tanpa desync)
    for (final opt in options) {
      if (opt.isMuxed) return opt;
    }
    // Prioritas #3: 720p adaptive
    for (final opt in options) {
      if (opt.height == 720) return opt;
    }
    return options.first;
  }
}

class YoutubeVideoService {
  static final YoutubeVideoService instance = YoutubeVideoService._();
  YoutubeVideoService._();

  final YoutubeExplode _yt = YoutubeExplode();

  static const String _visionOsUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  static const String _androidVrUa =
      'com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';

  String? _cachedVisitorData;
  DateTime? _visitorDataFetchedAt;

  // Mini loopback HTTP server (RAM-only, hanya melayani teks mini-manifest .m3u8 per resolusi < 2 KB)
  HttpServer? _localHlsServer;
  final Map<String, String> _localManifests = {};

  Future<Uri?> _registerLocalManifest(String key, String m3u8Body) async {
    try {
      _localHlsServer ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((HttpRequest req) {
          final reqKey = req.uri.pathSegments.isNotEmpty ? req.uri.pathSegments.last : '';
          final body = _localManifests[reqKey];
          if (body != null) {
            req.response.statusCode = HttpStatus.ok;
            req.response.headers.set('Content-Type', 'application/vnd.apple.mpegurl');
            req.response.headers.set('Cache-Control', 'no-cache');
            req.response.write(body);
          } else {
            req.response.statusCode = HttpStatus.notFound;
          }
          req.response.close();
        });

      // Batasi cache RAM maksimal 40 manifest terakhir
      if (_localManifests.length > 40) {
        _localManifests.remove(_localManifests.keys.first);
      }
      final fileKey = '$key.m3u8';
      _localManifests[fileKey] = m3u8Body;
      return Uri.parse('http://127.0.0.1:${_localHlsServer!.port}/$fileKey');
    } catch (_) {
      return null;
    }
  }

  /// Pecah master HLS YouTube menjadi opsi per-resolusi (1080p, 720p, 480p, 360p)
  /// yang masing-masing tetap 100% HLS single-engine (video + audio AAC terintegrasi).
  Future<List<VideoQualityOption>> _buildPerResolutionHlsOptions(
    String videoId,
    Uri masterHlsUri,
    Map<String, String> headers,
  ) async {
    final List<VideoQualityOption> out = [];
    try {
      final res = await http
          .get(masterHlsUri, headers: headers)
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return out;

      final lines = const LineSplitter().convert(res.body);
      final List<String> headerLines = [];
      final Map<int, ({String inf, String url, bool isAvc, int bw})> bestByHeight = {};

      final resRegex = RegExp(r'RESOLUTION=\d+x(\d+)');
      final bwRegex = RegExp(r'BANDWIDTH=(\d+)');

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.isEmpty) continue;
        if (line.startsWith('#EXTM3U') ||
            line.startsWith('#EXT-X-INDEPENDENT-SEGMENTS') ||
            line.startsWith('#EXT-X-VERSION') ||
            line.startsWith('#EXT-X-MEDIA:')) {
          headerLines.add(line);
        } else if (line.startsWith('#EXT-X-STREAM-INF:') && i + 1 < lines.length) {
          final nextUrl = lines[i + 1].trim();
          if (!nextUrl.startsWith('http')) continue;
          final mRes = resRegex.firstMatch(line);
          if (mRes == null) continue;
          final h = int.tryParse(mRes.group(1)!) ?? 0;
          if (h < 360 || h > 1080) continue;

          final isAvc = line.toLowerCase().contains('avc1');
          final bw = int.tryParse(bwRegex.firstMatch(line)?.group(1) ?? '0') ?? 0;
          final prev = bestByHeight[h];

          // Utamakan H.264 (avc1) agar 100% hardware-decoded di semua HP Android
          if (prev == null ||
              (isAvc && !prev.isAvc) ||
              (isAvc == prev.isAvc && bw > prev.bw)) {
            bestByHeight[h] = (inf: line, url: nextUrl, isAvc: isAvc, bw: bw);
          }
        }
      }

      final sortedHeights = bestByHeight.keys.toList()..sort((a, b) => b.compareTo(a));
      final ts = DateTime.now().millisecondsSinceEpoch;
      for (final h in sortedHeights) {
        final pick = bestByHeight[h]!;
        final sb = StringBuffer();
        for (final hl in headerLines) {
          sb.writeln(hl);
        }
        sb.writeln(pick.inf);
        sb.writeln(pick.url);

        final localUri = await _registerLocalManifest('${videoId}_${h}p_$ts', sb.toString());
        if (localUri != null) {
          out.add(VideoQualityOption(
            label: '${h}p',
            height: h,
            url: localUri,
            isMuxed: true,
            isHls: true,
            headers: headers,
            sourceTag: 'vos_hls_${h}p',
          ));
        }
      }
    } catch (e) {
      print('YoutubeVideoService per-res HLS error: $e');
    }
    return out;
  }

  /// Ambil visitorData segar dari YouTube InnerTube (mencegah status LOGIN_REQUIRED pada video musik resmi)
  Future<String> _getVisitorData({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedVisitorData != null &&
        _cachedVisitorData!.isNotEmpty &&
        _visitorDataFetchedAt != null &&
        DateTime.now().difference(_visitorDataFetchedAt!).inMinutes < 15) {
      return _cachedVisitorData!;
    }

    try {
      final res = await http
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false'),
            headers: const {
              'Content-Type': 'application/json',
              'User-Agent': _visionOsUa,
            },
            body: jsonEncode({
              'context': {
                'client': {
                  'clientName': 'VISIONOS',
                  'clientVersion': '1.02',
                  'hl': 'id',
                  'gl': 'ID',
                }
              }
            }),
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final vd = data['responseContext']?['visitorData']?.toString() ?? '';
        if (vd.isNotEmpty) {
          _cachedVisitorData = vd;
          _visitorDataFetchedAt = DateTime.now();
          return vd;
        }
      }
    } catch (_) {}

    return _cachedVisitorData ?? '';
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

  /// Ekstraktor #1 (Tercepat & Terbukti HTTP 200 pada video musik resmi):
  /// Direct InnerTube VISIONOS + fresh visitorData -> Master HLS (360p-1080p + Audio AAC) + Adaptive H.264.
  Future<({List<VideoQualityOption> opts, Uri? audioUrl, Map<String, String> headers})?>
      _fetchVisionOsDirect(String videoId, {bool retryVisitor = true}) async {
    try {
      final vd = await _getVisitorData();
      final payload = {
        'videoId': videoId,
        'context': {
          'client': {
            'clientName': 'VISIONOS',
            'clientVersion': '1.02',
            'deviceMake': 'Apple',
            'deviceModel': 'RealityDevice17,1',
            'userAgent': _visionOsUa,
            'osName': 'visionOS',
            'osVersion': '26.5.23O471',
            'hl': 'id',
            'gl': 'ID',
            if (vd.isNotEmpty) 'visitorData': vd,
          }
        },
        'contentCheckOk': true,
        'racyCheckOk': true,
      };

      final reqHeaders = <String, String>{
        'Content-Type': 'application/json',
        'User-Agent': _visionOsUa,
        if (vd.isNotEmpty) 'X-Goog-Visitor-Id': vd,
      };

      final res = await http
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false'),
            headers: reqHeaders,
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map) return null;

      final status = data['playabilityStatus']?['status']?.toString() ?? '';
      if (status != 'OK') {
        if (retryVisitor && status == 'LOGIN_REQUIRED') {
          await _getVisitorData(forceRefresh: true);
          return _fetchVisionOsDirect(videoId, retryVisitor: false);
        }
        return null;
      }

      final sd = data['streamingData'];
      if (sd is! Map) return null;

      final playbackHeaders = <String, String>{
        'User-Agent': _visionOsUa,
        'Accept': '*/*',
      };

      final List<VideoQualityOption> opts = [];
      Uri? bestAudioUrl;

      // 1. Master HLS URL (Auto HD) + Sub-HLS per resolusi (1080p/720p/480p/360p) — 100% 1-engine ExoPlayer!
      final hlsUrlStr = sd['hlsManifestUrl']?.toString();
      if (hlsUrlStr != null && hlsUrlStr.isNotEmpty) {
        final hlsUri = Uri.tryParse(hlsUrlStr);
        if (hlsUri != null) {
          opts.add(VideoQualityOption(
            label: 'Auto HD',
            height: 720,
            url: hlsUri,
            isMuxed: true,
            isHls: true,
            headers: playbackHeaders,
            sourceTag: 'vos_hls_auto',
          ));

          final perResHls = await _buildPerResolutionHlsOptions(videoId, hlsUri, playbackHeaders);
          opts.addAll(perResHls);
        }
      }

      // 2. Cari audio AAC (itag 140 / mp4a) terbaik dari adaptiveFormats
      final adaptive = sd['adaptiveFormats'];
      if (adaptive is List) {
        final audioItems = adaptive
            .whereType<Map>()
            .where((f) =>
                f['url'] != null &&
                (f['mimeType']?.toString().toLowerCase().startsWith('audio/') ?? false))
            .toList();
        audioItems.sort((a, b) {
          final aMp4 = (a['mimeType']?.toString().contains('mp4a') ?? false) ? 1 : 0;
          final bMp4 = (b['mimeType']?.toString().contains('mp4a') ?? false) ? 1 : 0;
          if (aMp4 != bMp4) return bMp4.compareTo(aMp4);
          return ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0);
        });
        if (audioItems.isNotEmpty) {
          bestAudioUrl = Uri.tryParse(audioItems.first['url'].toString());
        }

        // 3. Adaptive H.264 (avc1) 1080p / 720p / 480p / 360p
        if (bestAudioUrl != null) {
          final videoItems = adaptive
              .whereType<Map>()
              .where((f) {
                final mime = f['mimeType']?.toString().toLowerCase() ?? '';
                final h = (f['height'] as num?)?.toInt() ?? 0;
                return f['url'] != null &&
                    mime.startsWith('video/mp4') &&
                    mime.contains('avc1') &&
                    h >= 360 &&
                    h <= 1080;
              })
              .toList()
            ..sort((a, b) =>
                ((b['height'] as num?) ?? 0).compareTo((a['height'] as num?) ?? 0));

          final seenHeights = <int>{};
          for (final v in videoItems) {
            final h = (v['height'] as num).toInt();
            if (seenHeights.contains(h)) continue;
            final uri = Uri.tryParse(v['url'].toString());
            if (uri == null) continue;
            seenHeights.add(h);
            opts.add(VideoQualityOption(
              label: '${h}p',
              height: h,
              url: uri,
              audioUrl: bestAudioUrl,
              isMuxed: false,
              isHls: false,
              headers: playbackHeaders,
              sourceTag: 'vos_dash',
            ));
          }
        }
      }

      // 4. Muxed MP4 jika ada
      final formats = sd['formats'];
      if (formats is List) {
        for (final f in formats.whereType<Map>()) {
          final urlStr = f['url']?.toString();
          final h = (f['height'] as num?)?.toInt() ?? 360;
          if (urlStr == null || urlStr.isEmpty || h < 240 || h > 1080) continue;
          final uri = Uri.tryParse(urlStr);
          if (uri == null) continue;
          opts.add(VideoQualityOption(
            label: '${h}p',
            height: h,
            url: uri,
            isMuxed: true,
            isHls: false,
            headers: playbackHeaders,
            sourceTag: 'vos_mux',
          ));
        }
      }

      if (opts.isNotEmpty) {
        return (opts: opts, audioUrl: bestAudioUrl, headers: playbackHeaders);
      }
    } catch (e) {
      print('YoutubeVideoService VisionOS direct error: $e');
    }
    return null;
  }

  /// Ekstraktor #2 (Fallback Cepat Muxed 360p MP4 + Adaptive 720p/1080p):
  /// Direct InnerTube ANDROID_VR + visitorData (terbukti HTTP 206 OK).
  Future<({List<VideoQualityOption> opts, Uri? audioUrl, Map<String, String> headers})?>
      _fetchAndroidVrDirect(String videoId) async {
    try {
      final vd = await _getVisitorData();
      final payload = {
        'videoId': videoId,
        'context': {
          'client': {
            'clientName': 'ANDROID_VR',
            'clientVersion': '1.60.19',
            'deviceMake': 'Oculus',
            'deviceModel': 'Quest 3',
            'osName': 'Android',
            'osVersion': '12L',
            'androidSdkVersion': 32,
            'hl': 'id',
            'gl': 'ID',
            if (vd.isNotEmpty) 'visitorData': vd,
          }
        },
        'contentCheckOk': true,
        'racyCheckOk': true,
      };

      final res = await http
          .post(
            Uri.parse('https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': _androidVrUa,
              'X-YouTube-Client-Name': '28',
              'X-YouTube-Client-Version': '1.60.19',
              if (vd.isNotEmpty) 'X-Goog-Visitor-Id': vd,
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 7));

      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map) return null;
      if (data['playabilityStatus']?['status']?.toString() != 'OK') return null;

      final sd = data['streamingData'];
      if (sd is! Map) return null;

      final playbackHeaders = <String, String>{
        'User-Agent': _androidVrUa,
        'Accept': '*/*',
      };

      final List<VideoQualityOption> opts = [];
      Uri? bestAudioUrl;

      final formats = sd['formats'];
      if (formats is List) {
        for (final f in formats.whereType<Map>()) {
          final urlStr = f['url']?.toString();
          final h = (f['height'] as num?)?.toInt() ?? 360;
          if (urlStr == null || urlStr.isEmpty || h < 240 || h > 1080) continue;
          final uri = Uri.tryParse(urlStr);
          if (uri == null) continue;
          opts.add(VideoQualityOption(
            label: '${h}p',
            height: h,
            url: uri,
            isMuxed: true,
            isHls: false,
            headers: playbackHeaders,
            sourceTag: 'vr_mux',
          ));
        }
      }

      final adaptive = sd['adaptiveFormats'];
      if (adaptive is List) {
        final audioItems = adaptive
            .whereType<Map>()
            .where((f) =>
                f['url'] != null &&
                (f['mimeType']?.toString().toLowerCase().contains('mp4a') ?? false))
            .toList()
          ..sort((a, b) =>
              ((b['bitrate'] as num?) ?? 0).compareTo((a['bitrate'] as num?) ?? 0));
        if (audioItems.isNotEmpty) {
          bestAudioUrl = Uri.tryParse(audioItems.first['url'].toString());
        }

        if (bestAudioUrl != null) {
          final seenHeights = <int>{};
          for (final f in adaptive.whereType<Map>()) {
            final mime = f['mimeType']?.toString().toLowerCase() ?? '';
            final h = (f['height'] as num?)?.toInt() ?? 0;
            if (f['url'] == null ||
                !mime.startsWith('video/mp4') ||
                !mime.contains('avc1') ||
                h < 360 ||
                h > 1080 ||
                seenHeights.contains(h)) {
              continue;
            }
            final uri = Uri.tryParse(f['url'].toString());
            if (uri == null) continue;
            seenHeights.add(h);
            opts.add(VideoQualityOption(
              label: '${h}p',
              height: h,
              url: uri,
              audioUrl: bestAudioUrl,
              isMuxed: false,
              isHls: false,
              headers: playbackHeaders,
              sourceTag: 'vr_dash',
            ));
          }
        }
      }

      if (opts.isNotEmpty) {
        return (opts: opts, audioUrl: bestAudioUrl, headers: playbackHeaders);
      }
    } catch (e) {
      print('YoutubeVideoService AndroidVR direct error: $e');
    }
    return null;
  }

  /// Ekstraktor #3 (Cadangan via vendored youtube_explode_dart jika direct JSON berubah)
  Future<({List<VideoQualityOption> opts, Uri? audioUrl, Map<String, String> headers})?>
      _fetchViaYoutubeExplode(String videoId) async {
    try {
      final manifest = await _yt.videos.streams
          .getManifest(
            videoId,
            ytClients: [YoutubeApiClient.visionOs, YoutubeApiClient.android],
            requireWatchPage: false,
          )
          .timeout(const Duration(seconds: 7));

      final playbackHeaders = <String, String>{
        'User-Agent': _visionOsUa,
        'Accept': '*/*',
      };

      final List<VideoQualityOption> opts = [];
      Uri? bestAudioUrl;

      final audios = manifest.audioOnly.toList();
      if (audios.isNotEmpty) {
        audios.sort((a, b) => b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
        final aac = audios.firstWhere(
          (a) => a.audioCodec.toLowerCase().contains('mp4a') || a.container.name.toLowerCase() == 'mp4',
          orElse: () => audios.first,
        );
        bestAudioUrl = aac.url;
      }

      for (final m in manifest.muxed) {
        final h = m.videoResolution.height;
        if (h >= 240 && h <= 1080) {
          opts.add(VideoQualityOption(
            label: '${h}p',
            height: h,
            url: m.url,
            isMuxed: true,
            isHls: false,
            headers: playbackHeaders,
            sourceTag: 'ye_mux',
          ));
        }
      }

      if (bestAudioUrl != null) {
        final vOnly = manifest.videoOnly
            .where((v) =>
                v.videoCodec.toLowerCase().contains('avc1') &&
                v.videoResolution.height >= 360 &&
                v.videoResolution.height <= 1080)
            .toList()
          ..sort((a, b) => b.videoResolution.height.compareTo(a.videoResolution.height));
        final seenHeights = <int>{};
        for (final v in vOnly) {
          final h = v.videoResolution.height;
          if (seenHeights.contains(h)) continue;
          seenHeights.add(h);
          opts.add(VideoQualityOption(
            label: '${h}p',
            height: h,
            url: v.url,
            audioUrl: bestAudioUrl,
            isMuxed: false,
            isHls: false,
            headers: playbackHeaders,
            sourceTag: 'ye_dash',
          ));
        }
      }

      if (opts.isNotEmpty) {
        return (opts: opts, audioUrl: bestAudioUrl, headers: playbackHeaders);
      }
    } catch (e) {
      print('YoutubeVideoService YE fallback error: $e');
    }
    return null;
  }

  Future<VideoStreamBundle?> resolveStreamBundle(String videoId) async {
    final List<VideoQualityOption> allOptions = [];
    final Set<String> seenKeys = {};
    Uri? primaryAudioUrl;
    Map<String, String> primaryHeaders = const {};

    // Jalankan VisionOS direct (HLS + adaptive) & AndroidVR direct (muxed 360p + adaptive) secara paralel
    final directResults = await Future.wait([
      _fetchVisionOsDirect(videoId),
      _fetchAndroidVrDirect(videoId),
    ]);

    for (final r in directResults) {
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

    // Jika keduanya kosong, gunakan jaring pengaman youtube_explode_dart
    if (allOptions.isEmpty) {
      final yeRes = await _fetchViaYoutubeExplode(videoId);
      if (yeRes != null) {
        primaryAudioUrl ??= yeRes.audioUrl;
        if (primaryHeaders.isEmpty && yeRes.headers.isNotEmpty) {
          primaryHeaders = yeRes.headers;
        }
        for (final opt in yeRes.opts) {
          if (seenKeys.add(opt.uniqueKey)) {
            allOptions.add(opt);
          }
        }
      }
    }

    if (allOptions.isEmpty) return null;

    // Urutkan: Auto HD pertama, lalu resolusi tinggi -> rendah, utamakan HLS/muxed single-engine pada resolusi sama
    allOptions.sort((a, b) {
      final aAuto = a.label == 'Auto HD' ? 1 : 0;
      final bAuto = b.label == 'Auto HD' ? 1 : 0;
      if (aAuto != bAuto) return bAuto.compareTo(aAuto);
      if (a.height != b.height) return b.height.compareTo(a.height);
      if (a.isHls != b.isHls) return a.isHls ? -1 : 1;
      if (a.isMuxed != b.isMuxed) return a.isMuxed ? -1 : 1;
      return 0;
    });

    return VideoStreamBundle(
      options: allOptions,
      audioUrl: primaryAudioUrl,
      headers: primaryHeaders,
    );
  }
}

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

      // 1. Master HLS URL (terintegrasi video 360p-1080p + audio AAC dalam 1 stream native ExoPlayer!)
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
            sourceTag: 'vos_hls',
          ));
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

    // Urutkan: Auto HD (HLS) pertama, lalu resolusi tinggi -> rendah, utamakan muxed pada tinggi sama
    allOptions.sort((a, b) {
      if (a.isHls != b.isHls) return a.isHls ? -1 : 1;
      if (a.height != b.height) return b.height.compareTo(a.height);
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

import 'dart:convert';

import 'package:meta/meta.dart';

import '../../youtube_explode_dart.dart';
import '../reverse_engineering/pages/watch_page.dart';
import '../reverse_engineering/player/player_response.dart';

@internal
class VideoController {
  @protected
  final YoutubeHttpClient httpClient;

  VideoController(this.httpClient);

  Future<PlayerResponse> getPlayerResponse(
      VideoId videoId, YoutubeApiClient client,
      {WatchPage? watchPage}) async {
    return _fetchPlayerResponse(videoId, client,
        watchPage: watchPage, allowVisitorRetry: true);
  }

  Future<PlayerResponse> _fetchPlayerResponse(
      VideoId videoId, YoutubeApiClient client,
      {WatchPage? watchPage, required bool allowVisitorRetry}) async {
    final payload = client.payload;
    assert(payload['context'] != null, 'client must contain a context');
    assert(payload['context']!['client'] != null,
        'client must contain a context.client');

    final rawContext = payload['context']! as Map;
    final rawClient = rawContext['client']! as Map;
    final clientMap = Map<String, dynamic>.from(rawClient);
    final contextMap = Map<String, dynamic>.from(rawContext)
      ..['client'] = clientMap;

    final userAgent = clientMap['userAgent'] as String?;
    final clientName = clientMap['clientName']?.toString() ?? '';
    final ytCfg = watchPage?.ytCfg;

    final body = <String, dynamic>{
      ...payload,
      'context': contextMap,
      'videoId': videoId.value,
      if (ytCfg?.containsKey('STS') ?? false)
        'playbackContext': {
          'contentPlaybackContext': {
            'html5Preference': 'HTML5_PREF_WANTS',
            'signatureTimestamp': ytCfg!['STS'].toString()
          }
        }
    };

    String? resolvedVisitorData =
        ytCfg?['INNERTUBE_CONTEXT']?['client']?['visitorData']?.toString();

    final needsVisitorData = clientName == 'IOS' ||
        clientName == 'VISIONOS' ||
        clientName == 'TVHTML5';

    if (needsVisitorData &&
        (resolvedVisitorData == null || resolvedVisitorData.isEmpty)) {
      resolvedVisitorData = await _extractVisitorData(httpClient, client);
      if (resolvedVisitorData.isNotEmpty) {
        clientMap['visitorData'] = resolvedVisitorData;
      }
    }

    final content = await httpClient.postString(
      client.apiUrl,
      body: body,
      headers: {
        if (userAgent != null) 'User-Agent': userAgent,
        'X-Youtube-Client-Name': clientName,
        'X-Youtube-Client-Version': clientMap['clientVersion'].toString(),
        if (resolvedVisitorData != null && resolvedVisitorData.isNotEmpty)
          'X-Goog-Visitor-Id': resolvedVisitorData,
        'Origin': 'https://www.youtube.com',
        'Sec-Fetch-Mode': 'navigate',
        'Content-Type': 'application/json',
        if (watchPage != null) 'Cookie': watchPage.cookieString,
        ...client.headers,
      },
    );
    final parsed = PlayerResponse.parse(content);

    // If cached visitorData got flagged (LOGIN_REQUIRED / bot check), refresh once and retry
    if (allowVisitorRetry &&
        needsVisitorData &&
        watchPage == null &&
        !parsed.isVideoPlayable) {
      final err = (parsed.videoPlayabilityError ?? '').toLowerCase();
      if (err.contains('bot') || err.contains('sign in')) {
        _visitorData = null;
        _visitorDataFetchedAt = null;
        return _fetchPlayerResponse(videoId, client,
            watchPage: watchPage, allowVisitorRetry: false);
      }
    }

    return parsed;
  }

  String? _visitorData;
  DateTime? _visitorDataFetchedAt;

  Future<String> _extractVisitorData(
      YoutubeHttpClient http, YoutubeApiClient client) async {
    if (_visitorData != null &&
        _visitorData!.isNotEmpty &&
        _visitorDataFetchedAt != null &&
        DateTime.now().difference(_visitorDataFetchedAt!).inMinutes < 15) {
      return _visitorData!;
    }

    final userAgent = client.payload['context']?['client']?['userAgent']
            ?.toString() ??
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';

    // Primary: fast InnerTube visitor_id endpoint (works reliably for VISIONOS/IOS/TV)
    try {
      final raw = await http.postString(
        'https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false',
        body: {
          'context': {
            'client': {
              'clientName': 'WEB',
              'clientVersion': '2.20260708.00.00',
              'hl': 'en',
              'gl': 'US',
            }
          }
        },
        headers: {
          'User-Agent': userAgent,
          'Origin': 'https://www.youtube.com',
          'Content-Type': 'application/json',
        },
      );
      final decoded = json.decode(raw) as Map<String, dynamic>;
      final vd = decoded['responseContext']?['visitorData']?.toString();
      if (vd != null && vd.isNotEmpty) {
        _visitorData = vd;
        _visitorDataFetchedAt = DateTime.now();
        return vd;
      }
    } catch (_) {}

    // Fallback: legacy sw.js_data endpoint
    try {
      var response =
          await http.getString('https://www.youtube.com/sw.js_data', headers: {
        'User-Agent': userAgent,
        'Content-Type': 'application/json',
      });

      if (response.startsWith(")]}'")) {
        response = response.substring(4);
      }

      final data = json.decode(response) as List<dynamic>;
      final value = data[0][2][0][0][13]?.toString() ?? '';
      if (value.isNotEmpty) {
        _visitorData = value;
        _visitorDataFetchedAt = DateTime.now();
        return value;
      }
    } catch (_) {}

    return _visitorData ?? '';
  }
}

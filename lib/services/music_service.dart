import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song.dart';
import '../models/artist.dart';
import '../models/album.dart';

const String _noiseTerms =
    'official music video|official lyric video|official lyrics video|'
    'official video|official 4k video|official audio|lyric video|'
    'lyrics video|official hd video|lyric visualizer|lyric vizualizer|'
    'official visualizer|official vizualizer|official visualiser|official vizualiser|lyrics|lyric|official song clip|'
    'official|karaoke|full audio';

final RegExp _bracketedNoisePattern = RegExp(
  r'[\(\[][^\)\]]*(?:' + _noiseTerms + r')[^\)\]]*[\)\]]',
  caseSensitive: false,
);

final RegExp _trailingNoisePattern = RegExp(
  r'\s*[-–—]?\s*\b(?:' + _noiseTerms + r'|audio)\b\s*$',
  caseSensitive: false,
);

class MusicService {
  static final YoutubeExplode _yt = YoutubeExplode();
  static String? _cachedYtmVisitorData;
  static DateTime? _ytmVisitorFetchedAt;

  /// Ambil visitorData segar dari YouTube Music / YouTube InnerTube (anti-403 pada /next Automix)
  static Future<String> _getYtmVisitorData({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedYtmVisitorData != null &&
        _cachedYtmVisitorData!.isNotEmpty &&
        _ytmVisitorFetchedAt != null &&
        DateTime.now().difference(_ytmVisitorFetchedAt!).inMinutes < 15) {
      return _cachedYtmVisitorData!;
    }
    try {
      final res = await http.post(
        Uri.parse('https://music.youtube.com/youtubei/v1/visitor_id?prettyPrint=false'),
        headers: const {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          'Origin': 'https://music.youtube.com',
        },
        body: json.encode({
          'context': {
            'client': {
              'clientName': 'WEB_REMIX',
              'clientVersion': '1.20260401.01.00',
            }
          }
        }),
      ).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final vd = data['responseContext']?['visitorData']?.toString() ?? '';
        if (vd.isNotEmpty) {
          _cachedYtmVisitorData = vd;
          _ytmVisitorFetchedAt = DateTime.now();
          return vd;
        }
      }
    } catch (_) {}
    return _cachedYtmVisitorData ?? '';
  }

  /// Musify Title Cleaner: Strips noise like '(Official Video)', '[4K]', 'Lyrics', etc.
  static String formatSongTitle(String title) {
    var t = title.replaceAll(_bracketedNoisePattern, '');
    t = t
        .replaceAll(RegExp(r'[\[\]()|]'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&quot;', '"')
        .trimLeft();

    String prev;
    do {
      prev = t;
      t = t.replaceAll(_trailingNoisePattern, '');
    } while (t != prev);

    return t.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  }

  /// Converts a YouTube Video object into a high quality Song model (Musify standard)
  static Song returnSongFromVideo(Video video, int index, {String? playlistImage}) {
    final sep = video.title.indexOf(' - ');
    final artist = sep != -1 ? video.title.substring(0, sep).trim() : video.author;
    final rawTitle = sep != -1 ? video.title.substring(sep + 3).trim() : video.title;
    final title = formatSongTitle(rawTitle);

    final String fallbackArt = video.thumbnails.maxResUrl.isNotEmpty
        ? video.thumbnails.maxResUrl
        : video.thumbnails.highResUrl;
    final artwork = (playlistImage != null && playlistImage.isNotEmpty)
        ? playlistImage
        : fallbackArt;

    return Song(
      id: 'yt_${video.id.value}',
      youtubeId: video.id.value,
      title: title.isEmpty ? rawTitle : title,
      artist: artist.isEmpty ? video.author : artist,
      album: 'YouTube Music',
      artworkUrl: artwork.isNotEmpty
          ? artwork
          : 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745?w=600&auto=format&fit=crop&q=80',
      durationSeconds: video.duration?.inSeconds ?? 0,
      isLive: video.isLive,
    );
  }

  /// Direct YouTube Search Engine (Fast, 100% Real-Time Official YouTube Results)
  Future<List<Song>> _searchDirectYouTube(String cleanQuery, {int limit = 30}) async {
    final List<Song> songList = [];
    final Set<String> seenIds = {};

    try {
      final uri = Uri.parse(
        'https://www.youtube.com/results?search_query=${Uri.encodeComponent(cleanQuery)}',
      );
      final res = await http.get(uri, headers: {
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        'Accept-Language': 'id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7',
      }).timeout(const Duration(seconds: 5));

      if (res.statusCode == 200) {
        final html = res.body;
        if (html.contains('var ytInitialData =')) {
          final start = html.indexOf('var ytInitialData =') + 'var ytInitialData ='.length;
          final end = html.indexOf(';</script>', start);
          if (end != -1) {
            final jsonStr = html.substring(start, end).trim();
            final data = json.decode(jsonStr);

            final contents = data['contents']?['twoColumnSearchResultsRenderer']?['primaryContents']?['sectionListRenderer']?['contents'] as List? ?? [];

            int index = 0;
            for (final sec in contents) {
              final itemSection = sec['itemSectionRenderer']?['contents'] as List? ?? [];
              for (final item in itemSection) {
                final v = item['videoRenderer'];
                if (v != null) {
                  final vid = v['videoId'] as String?;
                  final rawTitle = v['title']?['runs']?[0]?['text'] as String? ?? '';
                  final rawOwner = v['ownerText']?['runs']?[0]?['text'] as String? ?? '';
                  final lenText = v['lengthText']?['simpleText'] as String? ?? '';
                  final thumbnails = v['thumbnail']?['thumbnails'] as List? ?? [];
                  final thumb = thumbnails.isNotEmpty
                      ? (thumbnails.last['url'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
                      : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg';

                  if (vid == null || vid.isEmpty || rawTitle.isEmpty) continue;

                  final seconds = _parseDuration(lenText);
                  final titleLower = rawTitle.toLowerCase();

                  // Skip long compilations > 20 mins unless requested
                  if (seconds > 1200 || (seconds > 0 && seconds < 20)) continue;
                  if (titleLower.contains('full album') ||
                      titleLower.contains('kompilasi') ||
                      titleLower.contains('nonstop') ||
                      titleLower.contains('2 jam') ||
                      titleLower.contains('1 jam')) {
                    continue;
                  }

                  if (seenIds.add(vid)) {
                    final sep = rawTitle.indexOf(' - ');
                    final artist = sep != -1 ? rawTitle.substring(0, sep).trim() : rawOwner;
                    final titlePart = sep != -1 ? rawTitle.substring(sep + 3).trim() : rawTitle;
                    final formattedTitle = formatSongTitle(titlePart);

                    songList.add(Song(
                      id: 'yt_$vid',
                      youtubeId: vid,
                      title: formattedTitle.isNotEmpty ? formattedTitle : rawTitle,
                      artist: artist.isNotEmpty ? artist : rawOwner,
                      album: 'YouTube Music',
                      artworkUrl: thumb,
                      durationSeconds: seconds,
                      isLive: lenText.toLowerCase().contains('live'),
                    ));

                    if (songList.length >= limit) return songList;
                  }
                }
              }
            }
          }
        }
      }
    } catch (e) {
      print('Direct YouTube search notice: $e');
    }

    return songList;
  }

  static int _parseDuration(String lenText) {
    if (lenText.isEmpty) return 0;
    final parts = lenText.replaceAll('.', ':').split(':');
    try {
      if (parts.length == 2) {
        return (int.parse(parts[0]) * 60) + int.parse(parts[1]);
      } else if (parts.length == 3) {
        return (int.parse(parts[0]) * 3600) + (int.parse(parts[1]) * 60) + int.parse(parts[2]);
      }
    } catch (_) {}
    return 0;
  }

  /// Official YouTube InnerTube Search Engine (Pure JSON, 0 Blocks, 100% Complete & Fast)
  Future<List<Song>> _searchInnerTube(String cleanQuery, {int limit = 40}) async {
    final List<Song> songList = [];
    final Set<String> seenIds = {};

    try {
      final uri = Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false');
      final payload = json.encode({
        'context': {
          'client': {
            'clientName': 'WEB',
            'clientVersion': '2.20240401.01.00',
            'hl': 'id',
            'gl': 'ID',
          }
        },
        'query': cleanQuery,
      });

      final res = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        },
        body: payload,
      ).timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);

        void extractVideos(dynamic obj) {
          if (songList.length >= limit) return;
          if (obj is Map) {
            Map? v;
            if (obj.containsKey('videoRenderer')) {
              v = obj['videoRenderer'] as Map?;
            } else if (obj.containsKey('compactVideoRenderer')) {
              v = obj['compactVideoRenderer'] as Map?;
            }

            if (v != null) {
              final vid = v['videoId'] as String?;
              String rawTitle = '';
              if (v['title'] is Map) {
                final runs = v['title']['runs'] as List?;
                if (runs != null && runs.isNotEmpty) {
                  rawTitle = runs[0]['text'] as String? ?? '';
                } else if (v['title']['simpleText'] != null) {
                  rawTitle = v['title']['simpleText'] as String? ?? '';
                }
              }

              String rawOwner = '';
              if (v['ownerText'] is Map) {
                final runs = v['ownerText']['runs'] as List?;
                if (runs != null && runs.isNotEmpty) {
                  rawOwner = runs[0]['text'] as String? ?? '';
                }
              } else if (v['shortBylineText'] is Map) {
                final runs = v['shortBylineText']['runs'] as List?;
                if (runs != null && runs.isNotEmpty) {
                  rawOwner = runs[0]['text'] as String? ?? '';
                }
              }

              final lenText = v['lengthText']?['simpleText'] as String? ?? '';
              final thumbnails = v['thumbnail']?['thumbnails'] as List? ?? [];
              final thumb = thumbnails.isNotEmpty
                  ? (thumbnails.last['url'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
                  : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg';

              if (vid != null && vid.isNotEmpty && rawTitle.isNotEmpty && seenIds.add(vid)) {
                final seconds = _parseDuration(lenText);
                final titleLower = rawTitle.toLowerCase();

                // 🛡️ Strict Anti-Compilation Filter: Hanya izinkan single lagu asli (durasi wajar 1-8 menit)
                final isCompilation = seconds > 480 || seconds < 60 ||
                    titleLower.contains('full album') ||
                    titleLower.contains('kompilasi') ||
                    titleLower.contains('kumpulan lagu') ||
                    titleLower.contains('playlist') ||
                    titleLower.contains('nonstop') ||
                    titleLower.contains('2 jam') ||
                    titleLower.contains('3 jam') ||
                    titleLower.contains('1 jam');

                if (!isCompilation) {
                  final sep = rawTitle.indexOf(' - ');
                  final artist = sep != -1 ? rawTitle.substring(0, sep).trim() : rawOwner;
                  final titlePart = sep != -1 ? rawTitle.substring(sep + 3).trim() : rawTitle;
                  final formattedTitle = formatSongTitle(titlePart);

                  songList.add(Song(
                    id: 'yt_$vid',
                    youtubeId: vid,
                    title: formattedTitle.isNotEmpty ? formattedTitle : rawTitle,
                    artist: artist.isNotEmpty ? artist : (rawOwner.isNotEmpty ? rawOwner : 'Various Artists'),
                    album: 'YouTube Music',
                    artworkUrl: thumb,
                    durationSeconds: seconds,
                    isLive: lenText.toLowerCase().contains('live'),
                  ));
                }
              }
            } else {
              for (final val in obj.values) {
                extractVideos(val);
              }
            }
          } else if (obj is List) {
            for (final item in obj) {
              extractVideos(item);
            }
          }
        }

        extractVideos(data);
      }
    } catch (e) {
      print('InnerTube search notice: $e');
    }

    return songList;
  }

  /// Search songs using InnerTube YouTube search engine with Direct HTML and Explode fallbacks
  Future<List<Song>> searchSongs(String query, {int limit = 40}) async {
    final cleanQuery = query.replaceAll('*', '').trim();
    if (cleanQuery.isEmpty) return [];

    // Direct YouTube Video/Playlist URL support (Only run if query is an actual URL)
    if (cleanQuery.startsWith('http://') ||
        cleanQuery.startsWith('https://') ||
        cleanQuery.contains('youtube.com/') ||
        cleanQuery.contains('youtu.be/')) {
      try {
        final videoId = VideoId.parseVideoId(cleanQuery);
        if (videoId != null) {
          final video = await _yt.videos.get(videoId);
          return [returnSongFromVideo(video, 0)];
        }
      } catch (_) {}

      try {
        final playlistId = PlaylistId.parsePlaylistId(cleanQuery);
        if (playlistId != null) {
          return await getSongsFromPlaylist(playlistId, limit: limit);
        }
      } catch (_) {}
    }

    // 1. YouTube Official InnerTube API Engine (Fastest & 100% Reliable JSON)
    final innerTubeResults = await _searchInnerTube(cleanQuery, limit: limit);
    if (innerTubeResults.isNotEmpty) {
      return innerTubeResults;
    }

    // 2. Direct High-Speed YouTube Search Engine
    final directResults = await _searchDirectYouTube(cleanQuery, limit: limit);
    if (directResults.isNotEmpty) {
      return directResults;
    }

    // 3. Fallback to youtube_explode_dart
    final List<Song> songList = [];
    final Set<String> seenIds = {};

    try {
      final searchResults = await _yt.search.search(cleanQuery).timeout(const Duration(seconds: 6));
      int index = 0;
      for (final item in searchResults) {
        final seconds = item.duration?.inSeconds ?? 0;
        final titleLower = item.title.toLowerCase();

        // Skip compilation/1-hour loops
        if (seconds > 1200 || (seconds > 0 && seconds < 20)) continue;
        if (titleLower.contains('full album') ||
            titleLower.contains('kompilasi') ||
            titleLower.contains('nonstop') ||
            titleLower.contains('2 jam') ||
            titleLower.contains('1 jam')) {
          continue;
        }

        if (seenIds.add(item.id.value)) {
          final sep = item.title.indexOf(' - ');
          final artist = sep != -1 ? item.title.substring(0, sep).trim() : item.author;
          final rawTitle = sep != -1 ? item.title.substring(sep + 3).trim() : item.title;
          final title = formatSongTitle(rawTitle);

          songList.add(Song(
            id: 'yt_${item.id.value}',
            youtubeId: item.id.value,
            title: title.isEmpty ? rawTitle : title,
            artist: artist.isEmpty ? item.author : artist,
            album: 'YouTube Music',
            artworkUrl: item.thumbnails.highResUrl,
            durationSeconds: seconds,
            isLive: false,
          ));
          if (songList.length >= limit) break;
        }
      }
    } catch (e) {
      print('Explode search fallback notice: $e');
    }

    return songList;
  }

  /// Musify-Style Official YouTube Music Canonical Artist Search
  Future<List<Artist>> searchArtists(String query) async {
    final cleanQuery = query.replaceAll('*', '').trim();
    if (cleanQuery.isEmpty) return [];

    final List<Artist> artists = [];
    final Set<String> seenIds = {};

    try {
      final uri = Uri.parse('https://music.youtube.com/youtubei/v1/search?prettyPrint=false');
      final payload = json.encode({
        'context': {
          'client': {
            'clientName': 'WEB_REMIX',
            'clientVersion': '1.20240401.01.00',
            'hl': 'id',
            'gl': 'ID',
          }
        },
        'query': cleanQuery,
        'params': 'EgWKAQIgAWoMEA4QChADEAQQCRAF', // Musify canonical artist filter
      });

      final res = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        },
        body: payload,
      ).timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);

        void extractArtists(dynamic obj) {
          if (artists.length >= 6) return;
          if (obj is Map) {
            if (obj.containsKey('musicResponsiveListItemRenderer')) {
              final r = obj['musicResponsiveListItemRenderer'] as Map;
              final nav = r['navigationEndpoint']?['browseEndpoint'];
              final browseId = nav?['browseId'] as String?;
              if (browseId != null && browseId.isNotEmpty && seenIds.add(browseId)) {
                final flexCols = r['flexColumns'] as List? ?? [];
                String name = '';
                String subtitle = 'Artis Resmi';

                if (flexCols.isNotEmpty) {
                  final runs = flexCols[0]?['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    name = runs[0]['text'] as String? ?? '';
                  }
                }
                if (flexCols.length > 1) {
                  final runs = flexCols[1]?['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    subtitle = runs.map((e) => e['text'] ?? '').join('');
                  }
                }

                final thumbList = r['thumbnail']?['musicThumbnailRenderer']?['thumbnail']?['thumbnails'] as List? ?? [];
                String? thumbUrl;
                if (thumbList.isNotEmpty) {
                  thumbUrl = thumbList.last['url'] as String?;
                }

                if (name.isNotEmpty) {
                  artists.add(Artist(
                    id: browseId,
                    name: name,
                    avatarUrl: thumbUrl,
                    subtitle: subtitle.isNotEmpty ? subtitle : 'Artis Resmi',
                    isVerified: true,
                  ));
                }
              }
            } else {
              for (final val in obj.values) {
                extractArtists(val);
              }
            }
          } else if (obj is List) {
            for (final item in obj) {
              extractArtists(item);
            }
          }
        }

        extractArtists(data);
      }
    } catch (e) {
      print('YouTube Music searchArtists notice: $e');
    }

    return artists;
  }

  /// Fetches canonical top popular songs for a resolved artist browseId (Musify standard)
  Future<List<Song>> getArtistTopSongs(String browseId, String artistName, {int limit = 30}) async {
    final List<Song> songs = [];
    final Set<String> seenIds = {};

    if (browseId.isNotEmpty) {
      try {
        final uri = Uri.parse('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false');
        final payload = json.encode({
          'context': {
            'client': {
              'clientName': 'WEB_REMIX',
              'clientVersion': '1.20240401.01.00',
              'hl': 'id',
              'gl': 'ID',
            }
          },
          'browseId': browseId,
        });

        final res = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          },
          body: payload,
        ).timeout(const Duration(seconds: 4));

        if (res.statusCode == 200) {
          final data = json.decode(res.body);

          void extractSongs(dynamic obj) {
            if (songs.length >= limit) return;
            if (obj is Map) {
              if (obj.containsKey('musicResponsiveListItemRenderer')) {
                final r = obj['musicResponsiveListItemRenderer'] as Map;
                final vid = r['playlistItemData']?['videoId'] as String?;
                if (vid != null && vid.isNotEmpty && seenIds.add(vid)) {
                  final flexCols = r['flexColumns'] as List? ?? [];
                  String title = '';
                  String songArtist = artistName;

                  if (flexCols.isNotEmpty) {
                    final runs = flexCols[0]?['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List?;
                    if (runs != null && runs.isNotEmpty) {
                      title = runs[0]['text'] as String? ?? '';
                    }
                  }
                  if (flexCols.length > 1) {
                    final runs = flexCols[1]?['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List?;
                    if (runs != null && runs.isNotEmpty) {
                      songArtist = runs[0]['text'] as String? ?? artistName;
                    }
                  }

                  final thumbList = r['thumbnail']?['musicThumbnailRenderer']?['thumbnail']?['thumbnails'] as List? ?? [];
                  final thumb = thumbList.isNotEmpty
                      ? (thumbList.last['url'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
                      : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg';

                  if (title.isNotEmpty) {
                    songs.add(Song(
                      id: 'yt_$vid',
                      youtubeId: vid,
                      title: formatSongTitle(title),
                      artist: songArtist.isNotEmpty ? songArtist : artistName,
                      album: 'YouTube Music',
                      artworkUrl: thumb,
                      durationSeconds: 0,
                    ));
                  }
                }
              } else {
                for (final val in obj.values) {
                  extractSongs(val);
                }
              }
            } else if (obj is List) {
              for (final item in obj) {
                extractSongs(item);
              }
            }
          }

          extractSongs(data);

          // If there's a full playlist endpoint for "Lagu teratas" / "Top songs" (e.g. VLOLAK...), query it
          String? topSongsPlaylistId;
          void findTopSongsPlaylist(dynamic obj) {
            if (topSongsPlaylistId != null) return;
            if (obj is Map) {
              if (obj.containsKey('musicShelfRenderer')) {
                final shelf = obj['musicShelfRenderer'] as Map;
                final bp = shelf['bottomEndpoint']?['browseEndpoint']?['browseId'] as String?;
                if (bp != null && bp.isNotEmpty) {
                  topSongsPlaylistId = bp;
                  return;
                }
              }
              for (final val in obj.values) {
                findTopSongsPlaylist(val);
              }
            } else if (obj is List) {
              for (final item in obj) {
                findTopSongsPlaylist(item);
              }
            }
          }

          findTopSongsPlaylist(data);

          if (topSongsPlaylistId != null && songs.length < limit) {
            try {
              final plPayload = json.encode({
                'context': {
                  'client': {
                    'clientName': 'WEB_REMIX',
                    'clientVersion': '1.20240401.01.00',
                    'hl': 'id',
                    'gl': 'ID',
                  }
                },
                'browseId': topSongsPlaylistId,
              });

              final plRes = await http.post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
                },
                body: plPayload,
              ).timeout(const Duration(seconds: 4));

              if (plRes.statusCode == 200) {
                extractSongs(json.decode(plRes.body));
              }
            } catch (_) {}
          }
        }
      } catch (e) {
        print('getArtistTopSongs browse notice: $e');
      }
    }

    // Fallback: search "$artistName songs" if browse returned fewer than 10 tracks
    if (songs.length < 10) {
      try {
        final fallback = await searchSongs('$artistName official songs', limit: limit);
        for (final s in fallback) {
          final sid = s.youtubeId ?? s.id;
          if (seenIds.add(sid)) {
            songs.add(s);
          }
        }
      } catch (_) {}
    }

    return songs;
  }

  /// Fetch songs from a YouTube Playlist ID
  Future<List<Song>> getSongsFromPlaylist(String playlistId, {int limit = 40}) async {
    final List<Song> songs = [];
    final Set<String> seen = {};

    try {
      await for (final video in _yt.playlists.getVideos(playlistId).take(limit)) {
        if (seen.add(video.id.value)) {
          songs.add(returnSongFromVideo(video, songs.length));
        }
      }
    } catch (e) {
      print('Playlist fetch error for $playlistId: $e');
    }

    return songs;
  }

  /// Get intelligent related songs / auto-recommendations from current song
  Future<List<Song>> getRelatedSongs(Song song, {int limit = 15}) async {
    if (song.youtubeId == null || song.youtubeId!.isEmpty) {
      return await searchSongs('${song.title} ${song.artist}', limit: limit);
    }

    try {
      final ytVideo = await _yt.videos.get(song.youtubeId!);
      final related = await _yt.videos.getRelatedVideos(ytVideo) ?? [];
      final List<Song> relatedSongs = [];
      final Set<String> seen = {song.youtubeId!};

      for (final v in related) {
        final sec = v.duration?.inSeconds ?? 0;
        if (sec > 720 || sec < 30) continue;
        if (seen.add(v.id.value)) {
          relatedSongs.add(returnSongFromVideo(v, relatedSongs.length));
          if (relatedSongs.length >= limit) break;
        }
      }
      return relatedSongs;
    } catch (e) {
      print('Related songs error: $e');
      return [];
    }
  }

  /// Fetch real-time YouTube search suggestions (as user types)
  Future<List<String>> getSearchSuggestions(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return [];
    try {
      final uri = Uri.parse(
        'https://suggestqueries.google.com/complete/search?client=firefox&ds=yt&q=${Uri.encodeComponent(clean)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 3));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data is List && data.length > 1 && data[1] is List) {
          return List<String>.from(data[1].take(6));
        }
      }
    } catch (_) {}
    return [];
  }

  /// Parallel fetch exactly 1 distinct top song per seed query to guarantee 10 distinct hit tracks
  Future<List<Song>> _fetchTopDistinctSongs(List<String> seeds, {int limit = 10}) async {
    try {
      final results = await Future.wait(
        seeds.take(limit).map((seed) async {
          final list = await searchSongs(seed, limit: 1);
          return list.isNotEmpty ? list.first : null;
        }),
      );

      final List<Song> distinctSongs = [];
      final Set<String> seenIds = {};

      for (final song in results) {
        if (song != null && seenIds.add(song.id)) {
          distinctSongs.add(song);
        }
      }
      return distinctSongs;
    } catch (e) {
      print('Distinct fetch notice: $e');
      return [];
    }
  }

  /// Dynamic Weekly Rotating & Refreshable Top Charts (Changes automatically every 1 week by weekSeed)
  Future<List<Song>> getTrendingSongs({String category = 'Trending', bool refresh = false}) async {
    List<Song> songs = [];

    // 1. Daily seed calculation: changes automatically every day (Day of Year: 1-366)
    final now = DateTime.now();
    final int dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
    final int weekOfYear = dayOfYear + 1;
    final int weekSeed = now.year * 1000 + weekOfYear;
    final int rotationIndex = refresh ? (now.millisecond + now.second) % 6 : dayOfYear % 6;

    // 2. Distinct live queries based on category (English for Global, Indonesian for Indo, FYP for TikTok)
    final Map<String, List<String>> liveQueryVariations = {
      'Trending': [
        'Top Hits Indonesia Global Official Music Video',
        'Top 100 Songs Billboard YouTube Music Official',
        'Lagu Populer Indonesia Global Official Single',
        'Trending Music Video Official Single',
        'Top Charts Official Music Video Single',
        'Viral Music Hits Official Single',
      ],
      'Indonesia': [
        'Lagu Pop Indonesia Terbaru Official Music Video',
        'Lagu Galau Indonesia Populer Hits Official Single',
        'Top Lagu Populer Indonesia Bernadya Sal Priadi Mahalini',
        'Lagu Indie Pop Indonesia Hits Terbaru Official',
        'Lagu Akustik Indonesia Populer Official Video',
        'Hits Indonesia Terbaru Pilihan Pendengar Official',
      ],
      'Global': [
        'Today Top Hits Official Music Video',
        'Billboard Hot 100 Top Songs Official Music Video',
        'Global Top 50 Spotify Official Music Video',
        'Top English Hits Official Music Video',
        'Best Pop Songs Billboard Official Single',
        'International Top Hits Music Video Official',
      ],
      'Viral TikTok': [
        'Sound Viral TikTok FYP Official Audio',
        'Lagu FYP TikTok Viral Hits Official Single',
        'TikTok Viral Music FYP Terpopuler Official',
        'Sound TikTok Indonesia Populer Official Single',
        'Lagu Viral TikTok Paling Candu Official Single',
        'Remix Viral TikTok FYP Official Audio',
      ],
    };

    final queries = liveQueryVariations[category] ?? liveQueryVariations['Trending']!;
    final selectedQuery = queries[rotationIndex % queries.length];

    // Try live fast InnerTube search first (with strict anti-compilation filter)
    try {
      final liveSongs = await _searchInnerTube(selectedQuery, limit: 16);
      if (liveSongs.length >= 6) {
        if (refresh) {
          liveSongs.shuffle();
        }
        return liveSongs.take(12).toList();
      }
    } catch (e) {
      print('Live trending query notice for $selectedQuery: $e');
    }

    // 3. Dedicated Curated Pools per Category (Rotates systematically every 1 week by weekSeed)
    final Map<String, List<String>> curatedCategoryPools = {
      'Indonesia': [
        'Bernadya Satu Bulan Official Music Video',
        'Sal Priadi Gala Bunga Matahari Official Music Video',
        'Mahalini Mati Matian Official Music Video',
        'Nadhif Basalamah Penjaga Hati Official Music Video',
        'Juicy Luicy Lampu Kuning Official Music Video',
        'Anggi Marito Tak Segampang Itu Official Video',
        'Nadin Amizah Semua Aku Dirayakan Official Video',
        'Hindia Kita Ke Sana Official Video',
        'Yura Yunita Risalah Hati Official Video',
        'Denny Caknan Sigar Official Music Video',
        'Tulus Hati Hati di Jalan Official Music Video',
        'Feby Putri Fiersa Besari Runtuh Official Video',
        'Tiara Andini Kupu Kupu Official Music Video',
        'Sheila On 7 Dan Official Audio',
        'Dewa 19 Kangen Official Audio',
        'Mahalini Sial Official Music Video',
        'Juicy Luicy Asing Official Music Video',
        'Bernadya Kata Mereka Ini Berlebihan Official Video',
        'Salma Salsabil Boleh Juga Official Music Video',
        'Raim Laode Komang Official Video',
        'Guyon Waton Sanes Official Music Video',
        'Denny Caknan Wirang Official Music Video',
        'For Revenge Serana Official Video',
        'Idgitaf Satu Satu Official Music Video',
        'Batas Senja Nanti Kita Seperti Ini Official Video',
        'Ghea Indrawari Jiwa Yang Bersedih Official Music Video',
      ],
      'Global': [
        'Lady Gaga Bruno Mars Die With A Smile Official Music Video',
        'Rose Bruno Mars APT Official Music Video',
        'Billie Eilish Birds of a Feather Official Video',
        'Sabrina Carpenter Taste Official Music Video',
        'Sabrina Carpenter Espresso Official Music Video',
        'Chappell Roan Good Luck Babe Official Video',
        'Benson Boone Beautiful Things Official Video',
        'Taylor Swift Cruel Summer Official Audio',
        'The Weeknd Playboi Carti Timeless Official Video',
        'Post Malone Morgan Wallen I Had Some Help Official Video',
        'Dua Lipa Houdini Official Music Video',
        'Teddy Swims Lose Control Official Music Video',
        'Coldplay feelslikeimfallinginlove Official Audio',
        'Ariana Grande we cant be friends Official Video',
        'Tommy Richman MILLION DOLLAR BABY Official Video',
        'Djo End of Beginning Official Video',
        'Gracie Abrams I Love You Im Sorry Official Video',
        'Shaboozey A Bar Song Tipsy Official Music Video',
        'Kendrick Lamar Not Like Us Official Music Video',
        'Hozier Too Sweet Official Lyric Video',
        'SZA Snooze Official Music Video',
        'Olivia Rodrigo vampire Official Music Video',
        'Jung Kook Seven Official Music Video',
        'Tate McRae Greedy Official Music Video',
        'New West Those Eyes Official Music Video',
      ],
      'Viral TikTok': [
        'NIKI Take A Chance With Me Official Music Video',
        'Paul Partohap PS I LOVE YOU Official Video',
        'Aziz Hedra Somebodys Pleasure Official Video',
        'Raim Laode Komang Official Video',
        'Batas Senja Nanti Kita Seperti Ini Official Video',
        'Idgitaf Satu Satu Official Video',
        'Bernadya Untungnya Hidup Harus Tetap Berjalan Official Video',
        'Gildcoustic Nemen Official Music Video',
        'Guyon Waton Denny Caknan Sanes Official Video',
        'Happy Asmara Kisinan 2 Official Music Video',
        'New West Those Eyes Official Music Video',
        'd4vd Here With Me Official Video',
        'Stephen Sanchez Until I Found You Official Video',
        'JVKE golden hour Official Music Video',
        'Thuy girls like me dont cry Official Video',
        'FIFTY FIFTY Cupid Official Music Video',
        'Stacey Ryan Fall In Love Alone Official Video',
        'Rony Parulian Mengapa Official Music Video',
        'Masdo Dinda Official Music Video',
        'Anggi Marito Kisah Yang Salah Official Video',
      ],
      'Trending': [
        'Bernadya Satu Bulan Official Music Video',
        'Lady Gaga Bruno Mars Die With A Smile Official Music Video',
        'Sal Priadi Gala Bunga Matahari Official Music Video',
        'Rose Bruno Mars APT Official Music Video',
        'Mahalini Mati Matian Official Music Video',
        'Billie Eilish Birds of a Feather Official Video',
        'Juicy Luicy Lampu Kuning Official Music Video',
        'Sabrina Carpenter Espresso Official Music Video',
        'Nadhif Basalamah Penjaga Hati Official Music Video',
        'Denny Caknan Sigar Official Music Video',
        'Hindia Kita Ke Sana Official Video',
        'Taylor Swift Cruel Summer Official Audio',
        'Yura Yunita Risalah Hati Official Video',
        'Benson Boone Beautiful Things Official Video',
        'Sheila On 7 Dan Official Audio',
        'Chappell Roan Good Luck Babe Official Video',
        'Anggi Marito Tak Segampang Itu Official Video',
        'The Weeknd Playboi Carti Timeless Official Video',
        'Tulus Hati Hati di Jalan Official Music Video',
        'Post Malone Morgan Wallen I Had Some Help Official Video',
      ],
    };

    final pool = curatedCategoryPools[category] ?? curatedCategoryPools['Trending']!;
    final randomGen = Random(refresh ? DateTime.now().microsecondsSinceEpoch : weekSeed);
    final rotatedPool = List<String>.from(pool)..shuffle(randomGen);
    songs = await _fetchTopDistinctSongs(rotatedPool.take(12).toList(), limit: 12);

    if (songs.isEmpty) {
      final defaultSeed = category == 'Global'
          ? 'Today Top Hits Bruno Mars Lady Gaga Billie Eilish'
          : (category == 'Viral TikTok'
              ? 'Sound Viral TikTok NIKI Raim Laode'
              : 'Top Hits Indonesia Bernadya Sal Priadi Mahalini');
      songs = await searchSongs(defaultSeed, limit: 12);
    }

    return songs;
  }

  static const Map<String, String> _lrclibHeaders = {
    'User-Agent': 'MaoneArtMusic/1.0.66 (https://maoneart.my.id)',
    'Accept': 'application/json',
  };

  static final RegExp _lrcTimestampCheck = RegExp(r'\[\d{1,2}:\d{2}(?:[.:]\d{1,3})?\]');

  static final RegExp _channelLabelNoise = RegExp(
    r'\b(official|records?|music|musik|musikindo|channel|tv|vevo|topic|'
    r'production|productions|entertainment|ent|studio\x27?s?|media|label|'
    r'indonesia|indo|live|acoustic|akustik|band)\b',
    caseSensitive: false,
  );

  /// Fetch lyrics with fast parallel race (LRCLIB smart-scored + YouTube Music Official by videoId)
  /// followed by secondary fallbacks (KuGou + Lyrics.ovh + YouTube Closed Captions)
  Future<String?> getSongLyrics(
    String title,
    String artist, {
    int? durationSeconds,
    String? videoId,
  }) async {
    final cleanTitle = formatSongTitle(title);
    final rawCleanArtist = artist
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*•.*$'), '')
        .replaceAll(RegExp(r'\s*(feat\.?|ft\.?|featuring)\s+.*$', caseSensitive: false), '')
        .trim();
    final primaryArtist = rawCleanArtist
        .split(RegExp(r'\s*[,&×x]\s*|\s+dan\s+', caseSensitive: false))
        .first
        .trim();
    final strippedArtist = primaryArtist
        .replaceAll(_channelLabelNoise, ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    final cleanArtist = strippedArtist.length >= 2 ? strippedArtist : primaryArtist;

    final coreTitle = normalizeCoreTitle(cleanTitle, rawCleanArtist);
    final queryTitle = coreTitle.isNotEmpty ? coreTitle : cleanTitle;

    // Extract candidate (artist, title) pairs — handles "Artist - Title" & label-named channels
    final List<({String artist, String title})> pairs = [];
    void addPair(String a, String t) {
      final na = a.trim();
      final nt = t.trim();
      if (nt.isEmpty) return;
      if (!pairs.any((p) => p.artist.toLowerCase() == na.toLowerCase() && p.title.toLowerCase() == nt.toLowerCase())) {
        pairs.add((artist: na, title: nt));
      }
    }

    final dashParts = cleanTitle.split(RegExp(r'\s+[-–—|]\s+'));
    if (dashParts.length >= 2) {
      final left = dashParts.first.trim();
      final right = dashParts.sublist(1).join(' ').trim();
      if (left.isNotEmpty && right.isNotEmpty) {
        addPair(left, right);
        addPair(right, left);
      }
    }
    addPair(cleanArtist, cleanTitle);
    if (queryTitle.toLowerCase() != cleanTitle.toLowerCase()) {
      addPair(cleanArtist, queryTitle);
    }
    if (rawCleanArtist.toLowerCase() != cleanArtist.toLowerCase()) {
      addPair(rawCleanArtist, cleanTitle);
    }

    // Resolve clean 11-char YouTube videoId directly from the playing Song if available
    String resolvedVid = (videoId ?? '').trim();
    if (resolvedVid.startsWith('yt_')) {
      resolvedVid = resolvedVid.substring(3);
    }

    // ── TIER 1: Parallel Fast Race (LRCLIB Smart + YouTube Music Official) ──
    // Runs concurrently so total latency is ~0.5–1.5s instead of 20s+ sequential waterfall.
    final tier1Futures = <Future<String?>>[
      _fetchLrclibBest(
        pairs,
        cleanTitle: cleanTitle,
        queryTitle: queryTitle,
        cleanArtist: cleanArtist,
        durationSeconds: durationSeconds,
      ),
      if (resolvedVid.length == 11)
        _fetchYtMusicOfficialLyrics(resolvedVid)
      else
        Future<String?>.value(null),
    ];

    final tier1Results = await Future.wait(tier1Futures);
    final lrclibResult = tier1Results[0];
    final ytmResult = tier1Results[1];

    // Prefer synced LRC from either provider first
    if (lrclibResult != null && _lrcTimestampCheck.hasMatch(lrclibResult)) {
      return lrclibResult;
    }
    if (ytmResult != null && _lrcTimestampCheck.hasMatch(ytmResult)) {
      return ytmResult;
    }
    // Otherwise return clean plain lyrics (YTM Official is authoritative for ID/Indo tracks)
    if (ytmResult != null && ytmResult.trim().isNotEmpty) {
      return ytmResult;
    }
    if (lrclibResult != null && lrclibResult.trim().isNotEmpty) {
      return lrclibResult;
    }

    // ── TIER 2: Parallel Secondary Fallbacks (YTM search->lyrics if no vid, KuGou, Lyrics.ovh, YT CC) ──
    final primaryPair = pairs.isNotEmpty ? pairs.first : (artist: cleanArtist, title: queryTitle);
    final searchStr = '${primaryPair.title} ${primaryPair.artist}'.trim();

    String? fallbackVid = resolvedVid.length == 11 ? resolvedVid : null;
    if (fallbackVid == null && searchStr.isNotEmpty) {
      try {
        final ytmSongs = await searchSongs(searchStr, limit: 2).timeout(const Duration(seconds: 4));
        if (ytmSongs.isNotEmpty) {
          final v = ytmSongs.first.youtubeId ?? '';
          if (v.length == 11) fallbackVid = v;
        }
      } catch (_) {}
    }

    final tier2Results = await Future.wait<String?>([
      if (fallbackVid != null && fallbackVid != resolvedVid)
        _fetchYtMusicOfficialLyrics(fallbackVid)
      else
        Future<String?>.value(null),
      _fetchKuGouLyrics(searchStr, durationSeconds: durationSeconds),
      _fetchLyricsOvh(pairs),
      _fetchYoutubeClosedCaptions(fallbackVid, queryTitle, cleanArtist),
    ]);

    // Prefer synced LRC among Tier 2 results, else first non-empty plain lyrics
    for (final r in tier2Results) {
      if (r != null && _lrcTimestampCheck.hasMatch(r)) return r;
    }
    for (final r in tier2Results) {
      if (r != null && r.trim().isNotEmpty) return r;
    }

    return null;
  }

  /// Smart parallel LRCLIB fetcher: runs exact get + combined search + track_name search
  /// and ranks candidates by artist overlap, title match, duration closeness, and synced LRC availability.
  Future<String?> _fetchLrclibBest(
    List<({String artist, String title})> pairs, {
    required String cleanTitle,
    required String queryTitle,
    required String cleanArtist,
    int? durationSeconds,
  }) async {
    final first = pairs.isNotEmpty ? pairs.first : (artist: cleanArtist, title: queryTitle);
    final trackQuery = queryTitle.isNotEmpty ? queryTitle : cleanTitle;

    Future<String?> tryExactGet(({String artist, String title}) p, {bool withDuration = true}) async {
      if (p.artist.isEmpty || p.title.isEmpty) return null;
      try {
        var url =
            'https://lrclib.net/api/get?artist_name=${Uri.encodeComponent(p.artist)}&track_name=${Uri.encodeComponent(p.title)}';
        if (withDuration && durationSeconds != null && durationSeconds > 0) {
          url += '&duration=$durationSeconds';
        }
        final res = await http.get(Uri.parse(url), headers: _lrclibHeaders).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final synced = data['syncedLyrics']?.toString().trim();
          if (synced != null && synced.isNotEmpty) return synced;
          final plain = data['plainLyrics']?.toString().trim();
          if (plain != null && plain.isNotEmpty) return plain;
        }
      } catch (_) {}
      return null;
    }

    Future<List<Map<String, dynamic>>> searchList(String url) async {
      try {
        final res = await http.get(Uri.parse(url), headers: _lrclibHeaders).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          if (data is List) {
            return data.whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {}
      return const [];
    }

    // Launch exact get + q search + track_name search in parallel
    final qCombined = '${first.title} ${first.artist}'.trim();
    final parallelResults = await Future.wait<dynamic>([
      tryExactGet(first, withDuration: true),
      if (pairs.length > 1) tryExactGet(pairs[1], withDuration: false) else Future<String?>.value(null),
      if (qCombined.isNotEmpty)
        searchList('https://lrclib.net/api/search?q=${Uri.encodeComponent(qCombined)}')
      else
        Future.value(<Map<String, dynamic>>[]),
      if (trackQuery.isNotEmpty)
        searchList('https://lrclib.net/api/search?track_name=${Uri.encodeComponent(trackQuery)}')
      else
        Future.value(<Map<String, dynamic>>[]),
    ]);

    // If exact get returned synced lyrics, return immediately!
    for (int i = 0; i < 2; i++) {
      final exact = parallelResults[i] as String?;
      if (exact != null && _lrcTimestampCheck.hasMatch(exact)) return exact;
    }

    // Combine and score all search hits
    final combined = <Map<String, dynamic>>[
      ...(parallelResults[2] as List<Map<String, dynamic>>),
      ...(parallelResults[3] as List<Map<String, dynamic>>),
    ];

    if (combined.isNotEmpty) {
      final artistTokens = normalizeArtistName(cleanArtist)
          .split(' ')
          .where((w) => w.length >= 2)
          .toSet();
      final titleTokens = normalizeCoreTitle(cleanTitle, cleanArtist)
          .split(' ')
          .where((w) => w.length >= 2)
          .toSet();

      int scoreItem(Map<String, dynamic> item) {
        final synced = item['syncedLyrics']?.toString().trim() ?? '';
        final plain = item['plainLyrics']?.toString().trim() ?? '';
        if (synced.isEmpty && plain.isEmpty) return -9999;

        int score = synced.isNotEmpty ? 40 : 10;

        final itemArtist = normalizeArtistName(item['artistName']?.toString() ?? '');
        final itemTrack = normalizeCoreTitle(item['trackName']?.toString() ?? '', itemArtist);

        // Artist token match bonus
        int artistHits = 0;
        for (final tok in artistTokens) {
          if (itemArtist.contains(tok)) artistHits++;
        }
        if (artistTokens.isNotEmpty && artistHits > 0) {
          score += 50 + (artistHits * 15);
        }

        // Title match bonus
        if (titleTokens.isNotEmpty) {
          int titleHits = 0;
          for (final tok in titleTokens) {
            if (itemTrack.contains(tok)) titleHits++;
          }
          if (titleHits == titleTokens.length) {
            score += 40;
          } else if (titleHits > 0) {
            score += titleHits * 12;
          } else {
            score -= 40;
          }
        }

        // Duration proximity bonus (crucial when artist was a record label channel!)
        if (durationSeconds != null && durationSeconds > 0) {
          final itemDur = (item['duration'] as num?)?.toDouble() ?? 0.0;
          if (itemDur > 0) {
            final diff = (itemDur - durationSeconds).abs();
            if (diff <= 3) {
              score += 45;
            } else if (diff <= 8) {
              score += 30;
            } else if (diff <= 15) {
              score += 12;
            } else if (diff > 35) {
              score -= 35;
            }
          }
        }

        return score;
      }

      combined.sort((a, b) => scoreItem(b).compareTo(scoreItem(a)));
      final best = combined.first;
      final bestScore = scoreItem(best);

      // Accept match if artist matched, duration matched closely, or title matched well
      if (bestScore >= 40) {
        final synced = best['syncedLyrics']?.toString().trim();
        if (synced != null && synced.isNotEmpty) return synced;
        final plain = best['plainLyrics']?.toString().trim();
        if (plain != null && plain.isNotEmpty) return plain;
      }
    }

    // Fallback to plain lyrics from exact get if any
    for (int i = 0; i < 2; i++) {
      final exact = parallelResults[i] as String?;
      if (exact != null && exact.isNotEmpty) return exact;
    }

    return null;
  }

  Future<String?> _fetchLyricsOvh(List<({String artist, String title})> pairs) async {
    for (final p in pairs.take(2)) {
      if (p.artist.isEmpty || p.title.isEmpty) continue;
      try {
        final ovhUri = Uri.parse(
          'https://api.lyrics.ovh/v1/${Uri.encodeComponent(p.artist)}/${Uri.encodeComponent(p.title)}',
        );
        final res = await http.get(ovhUri).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final lyrics = data['lyrics']?.toString().trim();
          if (lyrics != null && lyrics.isNotEmpty) return lyrics;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<String?> _fetchYoutubeClosedCaptions(
    String? directVideoId,
    String queryTitle,
    String cleanArtist,
  ) async {
    Future<String?> extractCaptionsForId(VideoId id) async {
      try {
        final ccManifest = await _yt.videos.closedCaptions
            .getManifest(id)
            .timeout(const Duration(seconds: 4));
        if (ccManifest.tracks.isEmpty) return null;

        final tracks = ccManifest.tracks;
        final chosen = tracks.firstWhere(
          (t) => !t.isAutoGenerated && (t.language.code == 'id' || t.language.code == 'en'),
          orElse: () => tracks.firstWhere(
            (t) => !t.isAutoGenerated,
            orElse: () => tracks.first,
          ),
        );

        final trackData = await _yt.videos.closedCaptions
            .get(chosen)
            .timeout(const Duration(seconds: 4));
        if (trackData.captions.isEmpty) return null;

        final buf = StringBuffer();
        for (final c in trackData.captions) {
          final cleanLine = c.text.replaceAll(RegExp(r'\s+'), ' ').trim();
          if (cleanLine.isEmpty) continue;
          final mm = c.offset.inMinutes.toString().padLeft(2, '0');
          final ss = (c.offset.inSeconds % 60).toString().padLeft(2, '0');
          final xx = ((c.offset.inMilliseconds % 1000) ~/ 10).toString().padLeft(2, '0');
          buf.writeln('[$mm:$ss.$xx] $cleanLine');
        }
        final lrc = buf.toString().trim();
        return lrc.isNotEmpty ? lrc : null;
      } catch (_) {
        return null;
      }
    }

    // 1. Try captions directly on the playing video first
    if (directVideoId != null && directVideoId.length == 11) {
      final direct = await extractCaptionsForId(VideoId(directVideoId));
      if (direct != null) return direct;
    }

    // 2. Fallback: search lyric video captions
    try {
      final ytQuery = '$queryTitle ${cleanArtist.isNotEmpty ? cleanArtist : ''} lirik'.trim();
      final searchRes = await _yt.search.search(ytQuery).timeout(const Duration(seconds: 5));
      for (final v in searchRes.take(2)) {
        final cc = await extractCaptionsForId(v.id);
        if (cc != null) return cc;
      }
    } catch (_) {}
    return null;
  }

  /// KuGou Music LRC Lyrics (BetterLyrics / OuterTune provider)
  Future<String?> _fetchKuGouLyrics(String query, {int? durationSeconds}) async {
    if (query.trim().isEmpty) return null;
    try {
      final durMs = (durationSeconds ?? 0) > 0 ? durationSeconds! * 1000 : 0;
      final searchUri = Uri.parse(
        'https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=${Uri.encodeComponent(query)}&duration=$durMs',
      );
      final searchRes = await http.get(searchUri).timeout(const Duration(seconds: 4));
      if (searchRes.statusCode != 200) return null;
      final data = json.decode(searchRes.body);
      final candidates = data['candidates'];
      if (candidates is! List || candidates.isEmpty) return null;

      final first = candidates.first as Map;
      final id = first['id']?.toString() ?? '';
      final accesskey = first['accesskey']?.toString() ?? '';
      if (id.isEmpty || accesskey.isEmpty) return null;

      final dlUri = Uri.parse(
        'https://lyrics.kugou.com/download?ver=1&client=pc&id=$id&accesskey=$accesskey&fmt=lrc&charset=utf8',
      );
      final dlRes = await http.get(dlUri).timeout(const Duration(seconds: 4));
      if (dlRes.statusCode != 200) return null;
      final dlJson = json.decode(dlRes.body);
      final b64 = dlJson['content']?.toString().trim() ?? '';
      if (b64.isEmpty) return null;

      final decoded = utf8.decode(base64Decode(b64), allowMalformed: true).trim();
      if (decoded.isNotEmpty) return decoded;
    } catch (_) {}
    return null;
  }

  /// YouTube Music Official InnerTube Lyrics (2-step: youtubei/v1/next -> youtubei/v1/browse MPLYt...)
  /// Uses fresh visitorData + current WEB_REMIX clientVersion (anti-403 & ID/EN coverage)
  Future<String?> _fetchYtMusicOfficialLyrics(String videoId) async {
    try {
      final vd = await _getYtmVisitorData();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        'Origin': 'https://music.youtube.com',
        'Referer': 'https://music.youtube.com/',
        'X-YouTube-Client-Name': '67',
        'X-YouTube-Client-Version': '1.20260401.01.00',
        if (vd.isNotEmpty) 'X-Goog-Visitor-Id': vd,
      };
      final context = {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': '1.20260401.01.00',
          'hl': 'id',
          'gl': 'ID',
          if (vd.isNotEmpty) 'visitorData': vd,
        },
      };

      final nextRes = await http
          .post(
            Uri.parse('https://music.youtube.com/youtubei/v1/next?prettyPrint=false'),
            headers: headers,
            body: json.encode({'context': context, 'videoId': videoId}),
          )
          .timeout(const Duration(seconds: 5));
      if (nextRes.statusCode != 200) return null;

      final nextJson = json.decode(nextRes.body);
      final browseId = _findBrowseIdPrefix(nextJson, 'MPLYt');
      if (browseId == null) return null;

      final browseRes = await http
          .post(
            Uri.parse('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false'),
            headers: headers,
            body: json.encode({'context': context, 'browseId': browseId}),
          )
          .timeout(const Duration(seconds: 5));
      if (browseRes.statusCode != 200) return null;

      final browseJson = json.decode(browseRes.body);
      final timed = _extractTimedYtmLyrics(browseJson);
      if (timed != null && timed.isNotEmpty) return timed;

      final plain = _extractPlainYtmLyrics(browseJson);
      if (plain != null && plain.isNotEmpty) return plain;
    } catch (_) {}
    return null;
  }

  String? _findBrowseIdPrefix(dynamic node, String prefix) {
    if (node is Map) {
      final bid = node['browseId'];
      if (bid is String && bid.startsWith(prefix)) return bid;
      for (final val in node.values) {
        final found = _findBrowseIdPrefix(val, prefix);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findBrowseIdPrefix(item, prefix);
        if (found != null) return found;
      }
    }
    return null;
  }

  String? _extractTimedYtmLyrics(dynamic node) {
    if (node is Map) {
      final timedList = node['timedLyricsData'];
      if (timedList is List && timedList.isNotEmpty) {
        final buf = StringBuffer();
        for (final entry in timedList) {
          if (entry is Map) {
            final line = entry['lyricLine']?.toString().trim() ?? '';
            final startMs = int.tryParse(
                  entry['cueRange']?['startTimeMilliseconds']?.toString() ?? '',
                ) ??
                -1;
            if (line.isNotEmpty && startMs >= 0) {
              final d = Duration(milliseconds: startMs);
              final mm = d.inMinutes.toString().padLeft(2, '0');
              final ss = (d.inSeconds % 60).toString().padLeft(2, '0');
              final xx = ((d.inMilliseconds % 1000) ~/ 10).toString().padLeft(2, '0');
              buf.writeln('[$mm:$ss.$xx] $line');
            }
          }
        }
        final out = buf.toString().trim();
        if (out.isNotEmpty) return out;
      }
      for (final val in node.values) {
        final found = _extractTimedYtmLyrics(val);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _extractTimedYtmLyrics(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  String? _extractPlainYtmLyrics(dynamic node) {
    if (node is Map) {
      if (node.containsKey('musicDescriptionShelfRenderer')) {
        final runs = node['musicDescriptionShelfRenderer']?['description']?['runs'];
        if (runs is List && runs.isNotEmpty) {
          final text = runs.map((r) => r['text']?.toString() ?? '').join('').trim();
          if (text.isNotEmpty) return text;
        }
      }
      for (final val in node.values) {
        final found = _extractPlainYtmLyrics(val);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _extractPlainYtmLyrics(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Normalisasi judul inti lagu untuk mendeteksi lagu kembar / versi cover / akustik / remix
  static String normalizeCoreTitle(String rawTitle, [String? artist]) {
    var t = rawTitle.toLowerCase();
    // Jika judul berformat "Artis - Judul", ambil bagian judulnya
    if (t.contains(' - ')) {
      final parts = t.split(' - ');
      if (parts.length >= 2) {
        final cleanArt = (artist ?? '').toLowerCase().replaceAll('- topic', '').trim();
        if (cleanArt.isNotEmpty && parts.first.contains(cleanArt)) {
          t = parts.sublist(1).join(' ');
        } else if (cleanArt.isNotEmpty && parts.last.contains(cleanArt)) {
          t = parts.sublist(0, parts.length - 1).join(' ');
        } else {
          t = parts.sublist(1).join(' ');
        }
      }
    }

    // Hapus teks di dalam kurung (...) atau [...]
    t = t.replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ');

    // Hapus nama artis dari judul jika tercantum
    if (artist != null && artist.trim().isNotEmpty) {
      final cleanArtist = artist
          .toLowerCase()
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
          .replaceAll('various artists', '')
          .replaceAll('- topic', '')
          .replaceAll('official', '')
          .trim();
      if (cleanArtist.length >= 2) {
        t = t.replaceAll(RegExp(r'\b' + RegExp.escape(cleanArtist) + r'\b'), ' ');
      }
    }

    // Hapus kata-kata penanda versi/cover/noise
    t = t.replaceAll(
      RegExp(
        r'\b(official|music|video|audio|lyric|lyrics|lirik|clip|mv|hd|4k|hq|'
        r'cover|live|acoustic|akustik|koplo|dangdut|remix|dj|version|versi|'
        r'slowed|reverb|speed|sped|up|karaoke|instrumental|minus|one|full|'
        r'lagu|song|single|terbaru|populer|hits|by|feat|ft|x)\b',
      ),
      ' ',
    );

    t = t.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t;
  }

  /// Normalisasi nama penyanyi
  static String normalizeArtistName(String rawArtist) {
    return rawArtist
        .toLowerCase()
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll('various artists', '')
        .replaceAll('- topic', '')
        .replaceAll('topic', '')
        .replaceAll('official', '')
        .replaceAll('music', '')
        .replaceAll('band', '')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Mengecek apakah 2 lagu sebenarnya adalah lagu yang sama (termasuk cover penyanyi lain / versi lain)
  static bool isSameOrCoverSong(Song a, Song b) {
    if (a.id == b.id) return true;
    if (a.youtubeId != null && a.youtubeId == b.youtubeId) return true;

    final coreA = normalizeCoreTitle(a.title, a.artist);
    final coreB = normalizeCoreTitle(b.title, b.artist);

    if (coreA.isEmpty || coreB.isEmpty) {
      return a.title.toLowerCase().trim() == b.title.toLowerCase().trim();
    }

    if (coreA == coreB) return true;

    // Jika salah satu judul inti >= 3 huruf dan muncul sebagai kata utuh di judul satunya
    // Contoh: coreA = "dik", coreB = "dik akustik" atau "dik felix irwan" -> terdeteksi sama!
    final shorter = coreA.length <= coreB.length ? coreA : coreB;
    final longer = coreA.length <= coreB.length ? coreB : coreA;
    if (shorter.length >= 3) {
      if (RegExp(r'\b' + RegExp.escape(shorter) + r'\b').hasMatch(longer)) {
        return true;
      }
    }

    return false;
  }

  /// 📻 Spotify / YouTube Music Automix Song Radio:
  /// Menghasilkan antrean lagu otomatis dari era, genre, dan vibe yang sama persis
  /// dengan LAGU & PENYANYI BERBEDA (bukan memutar ulang lagu yang sama beda versi/cover).
  static final RegExp _indoWordPattern = RegExp(
    r'\b(cinta|rindu|hati|kamu|aku|kita|jangan|pergi|pulang|senja|bintang|hujan|malam|langit|waktu|kenangan|rasa|luka|bahagia|sendiri|dilan|ost|akustik|galau|kekasih|kasih|sayang|janji|selamanya|seperti|bukan|hanya|untuk|sampai|takkan|tiada|sementara|menanti|menunggu|bersama|terlalu|masih|sudah|pernah|biarkan|kembali|berhenti|berharap|sempurna|terbaik|terindah|indah|manis|pilu|tangis|doa|ibu|ayah|sahabat|teman|mimpi|dunia|jiwa|ragaku|dirimu|diriku|sebuah|kisah|klasik|separuh|nafas|kangen|pupus|risalah|roman|picisan|munajat|aku\s+milikmu|dewi|bidadari|tercipta|bertahan|sisa|tak\s+ingin|usai|komang|sial|pesan|terakhir|merasa|menyesal|sakit|patah|mati|hidup|lagu|koplo|dangdut|melayu|jawa|sunda|ambyar|tresno|ati|kowe|aku\s+ra)\b',
    caseSensitive: false,
  );

  static final RegExp _indoArtistPattern = RegExp(
    r'(dewa\s*19|ahmad\s*dhani|noah|peterpan|sheila\s*on\s*7|tulus|mahalini|lyodra|tiara\s*andini|rizky\s*febian|pamungkas|hindia|\.feast|juicy\s*luicy|bernadya|nadin\s*amizah|fourtwnty|payung\s*teduh|nidji|padi|slank|ungu|armada|wali|kangen\s*band|st12|seventeen|letto|drive|samsons|kahitna|maliq|yovie|rossa|raisa|afgan|judika|virgoun|budi\s*doremi|fabio\s*asher|sal\s*priadi|the\s*panasdalam|panasdalam|danilla|fiersa\s*besari|naif|d\x27?masiv|kotak|repvblik|kerispatih|ada\s*band|gigi|andmesh|keisya\s*levronka|ziva\s*magnolya|anggi\s*marito|raimb\s*laode|raisa|isyana|kunto\s*aji|ardhito|reality\s*club|barasuara|efek\s*rumah\s*kaca|float|banda\s*neira|vierra|vierratale|geisha|goliath|setia\s*band|d\x27?bagindas|hijau\s*daun|bondan|ipeh|denny\s*caknan|happy\s*asmara|ndarboy|guyon\s*waton|aftershine|gilga|gildcoustic|musica\s*studio|aquarius|trinity\s*optima|hits\s*records|warner\s*music\s*indonesia|sony\s*music\s*indonesia|universal\s*music\s*indonesia|falcon\s*music|nagawara|nagaswara)',
    caseSensitive: false,
  );

  static final RegExp _englishWordPattern = RegExp(
    r'\b(the|love|you|your|me|my|heart|night|day|time|life|world|never|gonna|give|want|need|know|feel|baby|girl|boy|back|away|stay|dream|eyes|fire|rain|home|alone|broken|forever|tonight|always|without|someone|nothing|everything|beautiful|believe|remember|waiting|falling|running|dancing|crying|goodbye|sorry|please|dont|don\x27t|cant|can\x27t|wont|won\x27t|with|from|into|over|under|through|about|before|after|again|still|just|only|more|like|that|this|what|when|where|here|there)\b',
    caseSensitive: false,
  );

  /// Deteksi ringan bahasa/vibe lagu (true = Indonesia, false = Barat/Internasional)
  static bool isIndonesianSong(Song song) {
    final artist = song.artist;
    final combined = '${song.title} ${song.artist} ${song.album}';
    if (_indoArtistPattern.hasMatch(combined)) return true;
    final indoHits = _indoWordPattern.allMatches(combined).length;
    final engHits = _englishWordPattern.allMatches(song.title).length;
    if (indoHits >= 1 && indoHits >= engHits) return true;
    if (indoHits >= 2) return true;
    // Nama artis lokal sering memakai kata "band", "project", atau kata Indo
    if (artist.toLowerCase().contains('indonesia') || artist.toLowerCase().contains('indo')) {
      return true;
    }
    return false;
  }

  Future<List<Song>> getAutomixRadioSongs(
    Song anchorSong, {
    int limit = 20,
    Set<String>? excludeIds,
    Set<String>? excludeArtists,
  }) async {
    final rng = Random();
    final bool anchorIsIndo = isIndonesianSong(anchorSong);

    final List<Song> matchedLangDiffArtist = [];
    final List<Song> otherLangDiffArtist = [];
    final List<Song> sameArtistSongs = [];
    final Set<String> seenIds = {
      anchorSong.id,
      if (excludeIds != null) ...excludeIds,
    };
    final Set<String> seenCoreTitles = {};
    final Set<String> recentArtists = {
      if (excludeArtists != null) ...excludeArtists.map(normalizeArtistName).where((e) => e.isNotEmpty),
    };

    final anchorCoreTitle = normalizeCoreTitle(anchorSong.title, anchorSong.artist);
    if (anchorCoreTitle.isNotEmpty) {
      seenCoreTitles.add(anchorCoreTitle);
    }
    final anchorNormArtist = normalizeArtistName(anchorSong.artist);

    String? videoId = anchorSong.youtubeId;
    if (videoId == null || videoId.isEmpty) {
      if (anchorSong.id.startsWith('yt_')) {
        videoId = anchorSong.id.replaceFirst('yt_', '');
      }
    }
    if (videoId != null && videoId.isNotEmpty) {
      seenIds.add(videoId);
      seenIds.add('yt_$videoId');
    }

    // Jika videoId belum ada, cari videoId di YouTube dulu
    if (videoId == null || videoId.isEmpty) {
      try {
        final searchHits = await searchSongs('${anchorSong.title} ${anchorSong.artist}', limit: 3);
        if (searchHits.isNotEmpty) {
          final first = searchHits.first;
          videoId = first.youtubeId ?? (first.id.startsWith('yt_') ? first.id.replaceFirst('yt_', '') : null);
        }
      } catch (_) {}
    }

    void addCandidateIfDistinct(Song candidate) {
      if (!seenIds.add(candidate.id)) return;
      if (candidate.youtubeId != null && !seenIds.add(candidate.youtubeId!)) return;

      // 1. Tolak mutlak jika lagunya sama / cover / versi lain dari lagu utama
      if (isSameOrCoverSong(anchorSong, candidate)) return;

      final candCore = normalizeCoreTitle(candidate.title, candidate.artist);
      if (candCore.isEmpty || seenCoreTitles.contains(candCore)) return;

      // Tolak video kompilasi/mix panjang (> 8 menit) atau medley full album
      final lowTitle = candidate.title.toLowerCase();
      if (lowTitle.contains('full album') ||
          lowTitle.contains('nonstop') ||
          lowTitle.contains('kompilasi') ||
          lowTitle.contains('medley') ||
          lowTitle.contains('1 jam') ||
          lowTitle.contains('playlist')) {
        return;
      }

      // Cek juga apakah candCore beririsan kata utuh dengan anchorCoreTitle
      if (anchorCoreTitle.length >= 3 &&
          RegExp(r'\b' + RegExp.escape(anchorCoreTitle) + r'\b').hasMatch(candCore)) {
        return;
      }

      seenCoreTitles.add(candCore);

      final candNormArtist = normalizeArtistName(candidate.artist);
      final isSameArtist = anchorNormArtist.isNotEmpty &&
          candNormArtist.isNotEmpty &&
          (candNormArtist.contains(anchorNormArtist) ||
              anchorNormArtist.contains(candNormArtist) ||
              lowTitle.contains(anchorNormArtist));

      if (isSameArtist) {
        if (sameArtistSongs.length < 2) {
          sameArtistSongs.add(candidate);
        }
        return;
      }

      // Kelompokkan berdasarkan kecocokan bahasa/vibe (Indonesia vs Barat/Inggris)
      final bool candIsIndo = isIndonesianSong(candidate);
      if (candIsIndo == anchorIsIndo) {
        matchedLangDiffArtist.add(candidate);
      } else {
        otherLangDiffArtist.add(candidate);
      }
    }

    if (videoId != null && videoId.isNotEmpty) {
      void extractRadioVideos(dynamic obj) {
        if (matchedLangDiffArtist.length >= limit * 2) return;
        if (obj is Map) {
          if (obj.containsKey('playlistPanelVideoRenderer')) {
            final v = obj['playlistPanelVideoRenderer'] as Map?;
            if (v != null) {
              final vid = v['videoId'] as String?;
              if (vid != null && vid.isNotEmpty && vid != videoId) {
                String rawTitle = '';
                if (v['title'] is Map) {
                  final runs = v['title']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawTitle = runs[0]['text'] as String? ?? '';
                  } else if (v['title']['simpleText'] != null) {
                    rawTitle = v['title']['simpleText'] as String? ?? '';
                  }
                }

                String rawArtist = '';
                if (v['shortBylineText'] is Map) {
                  final runs = v['shortBylineText']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawArtist = runs[0]['text'] as String? ?? '';
                  }
                }
                if (rawArtist.isEmpty && v['longBylineText'] is Map) {
                  final runs = v['longBylineText']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawArtist = runs[0]['text'] as String? ?? '';
                  }
                }

                String lenText = '';
                if (v['lengthText'] is Map) {
                  final runs = v['lengthText']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    lenText = runs[0]['text'] as String? ?? '';
                  } else if (v['lengthText']['simpleText'] != null) {
                    lenText = v['lengthText']['simpleText'] as String? ?? '';
                  }
                }

                final thumbnails = v['thumbnail']?['thumbnails'] as List? ?? [];
                final thumb = thumbnails.isNotEmpty
                    ? (thumbnails.last['url'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
                    : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg';

                final seconds = _parseDuration(lenText);
                final formattedTitle = formatSongTitle(rawTitle);

                if (rawTitle.isNotEmpty && (seconds == 0 || (seconds >= 60 && seconds <= 450))) {
                  addCandidateIfDistinct(Song(
                    id: 'yt_$vid',
                    youtubeId: vid,
                    title: formattedTitle.isNotEmpty ? formattedTitle : rawTitle,
                    artist: rawArtist.isNotEmpty ? rawArtist : 'Various Artists',
                    album: 'Automix Radio',
                    artworkUrl: thumb,
                    durationSeconds: seconds,
                    isLive: lenText.toLowerCase().contains('live'),
                  ));
                }
              }
            }
          } else {
            for (final val in obj.values) {
              extractRadioVideos(val);
            }
          }
        } else if (obj is List) {
          for (final item in obj) {
            extractRadioVideos(item);
          }
        }
      }

      try {
        Future<http.Response> fetchYtmNext(String vd) {
          final uri = Uri.parse('https://music.youtube.com/youtubei/v1/next?prettyPrint=false');
          final payload = json.encode({
            'context': {
              'client': {
                'clientName': 'WEB_REMIX',
                'clientVersion': '1.20260401.01.00',
                'hl': anchorIsIndo ? 'id' : 'en',
                'gl': anchorIsIndo ? 'ID' : 'US',
                if (vd.isNotEmpty) 'visitorData': vd,
              }
            },
            'videoId': videoId,
            'playlistId': 'RDAMVM$videoId',
            'isAudioOnly': true,
          });
          return http.post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
              'Origin': 'https://music.youtube.com',
              'Referer': 'https://music.youtube.com/',
              'X-YouTube-Client-Name': '67',
              'X-YouTube-Client-Version': '1.20260401.01.00',
              if (vd.isNotEmpty) 'X-Goog-Visitor-Id': vd,
            },
            body: payload,
          ).timeout(const Duration(seconds: 7));
        }

        var vd = await _getYtmVisitorData();
        var res = await fetchYtmNext(vd);

        // Jika kena 403 karena visitorData lama/flag, segarkan sekali lalu retry
        if (res.statusCode == 403) {
          vd = await _getYtmVisitorData(forceRefresh: true);
          res = await fetchYtmNext(vd);
        }

        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          extractRadioVideos(data);
        }

        // Fallback: YouTube WEB /next RD$videoId jika YTM /next tidak mengembalikan track
        if (matchedLangDiffArtist.isEmpty && otherLangDiffArtist.isEmpty) {
          final webRes = await http.post(
            Uri.parse('https://www.youtube.com/youtubei/v1/next?prettyPrint=false'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
              'Origin': 'https://www.youtube.com',
              if (vd.isNotEmpty) 'X-Goog-Visitor-Id': vd,
            },
            body: json.encode({
              'context': {
                'client': {
                  'clientName': 'WEB',
                  'clientVersion': '2.20260708.00.00',
                  'hl': anchorIsIndo ? 'id' : 'en',
                  'gl': anchorIsIndo ? 'ID' : 'US',
                  if (vd.isNotEmpty) 'visitorData': vd,
                }
              },
              'videoId': videoId,
              'playlistId': 'RD$videoId',
            }),
          ).timeout(const Duration(seconds: 6));
          if (webRes.statusCode == 200) {
            extractRadioVideos(json.decode(webRes.body));
          }
        }
      } catch (e) {
        print('Automix radio error: $e');
      }
    }

    // 2. Jika lagu se-bahasa dari penyanyi berbeda masih kurang (< 10 lagu),
    // perkaya dengan query acak se-genre & se-bahasa (bukan 1 query statis yang mengulang artis sama!)
    if (matchedLangDiffArtist.length < 10) {
      final cleanArt = anchorSong.artist
          .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
          .replaceAll('- Topic', '')
          .replaceAll('Various Artists', '')
          .trim();

      final List<String> dynamicPool = anchorIsIndo
          ? [
              'lagu pop indonesia terbaru hits official',
              'lagu indie akustik indonesia enak didengar',
              'band pop indonesia nostalgia populer',
              'lagu galau indonesia terpopuler spotify',
              'lagu romantis indonesia akustik santai',
              'ost film indonesia populer enak didengar',
              if (cleanArt.isNotEmpty) 'lagu indonesia mirip $cleanArt',
            ]
          : [
              'popular english pop songs hits official',
              'chill indie pop english songs',
              'best acoustic pop english songs',
              'trending global pop songs official audio',
              if (cleanArt.isNotEmpty) 'songs similar to $cleanArt',
            ];

      dynamicPool.shuffle(rng);
      for (final q in dynamicPool.take(2)) {
        if (matchedLangDiffArtist.length >= limit) break;
        try {
          final extra = await searchSongs(q, limit: 12);
          extra.shuffle(rng);
          for (final r in extra) {
            addCandidateIfDistinct(r);
          }
        } catch (_) {}
      }
    }

    // 3. True Smart Randomization + Anti-Repeat Artis:
    // Pisahkan artis segar (belum diputar belakangan) vs artis yang baru muncul, lalu acak masing-masing!
    final List<Song> freshArtists = [];
    final List<Song> cooledArtists = [];

    for (final s in matchedLangDiffArtist) {
      final normArt = normalizeArtistName(s.artist);
      if (normArt.isNotEmpty && recentArtists.contains(normArt)) {
        cooledArtists.add(s);
      } else {
        freshArtists.add(s);
      }
    }

    freshArtists.shuffle(rng);
    cooledArtists.shuffle(rng);
    otherLangDiffArtist.shuffle(rng);
    sameArtistSongs.shuffle(rng);

    final List<Song> finalQueue = [];
    final Map<String, int> artistCount = {};

    void fillFrom(List<Song> pool, {required int maxPerArtist}) {
      for (final s in pool) {
        if (finalQueue.length >= limit) return;
        final normArt = normalizeArtistName(s.artist);
        final count = artistCount[normArt] ?? 0;
        // Strict: maks 1 lagu per artis (kecuali jika stok sangat terbatas) & hindari artis berurutan
        if (count >= maxPerArtist) continue;
        if (finalQueue.isNotEmpty &&
            normArt.isNotEmpty &&
            normalizeArtistName(finalQueue.last.artist) == normArt) {
          continue;
        }
        finalQueue.add(s);
        artistCount[normArt] = count + 1;
      }
    }

    // Prioritas #1: Artis segar & bahasa/genre cocok (maks 1 lagu/artis)
    fillFrom(freshArtists, maxPerArtist: 1);
    // Prioritas #2: Artis se-bahasa lainnya jika masih kurang (maks 1 lagu/artis)
    fillFrom(cooledArtists, maxPerArtist: 1);
    // Prioritas #3: Jika benar-benar sangat sedikit (< 6), baru izinkan fallback lintas bahasa
    if (finalQueue.length < 6) {
      fillFrom(otherLangDiffArtist, maxPerArtist: 1);
    }

    // Sisipkan maksimal 1 lagu berbeda dari penyanyi awal jauh di belakang (posisi ke-6+)
    if (sameArtistSongs.isNotEmpty && finalQueue.length >= 6) {
      finalQueue.insert(6, sameArtistSongs.first);
    }

    if (finalQueue.isNotEmpty) {
      return finalQueue.take(limit).toList();
    }

    // 🛡️ Fallback terakhir jika semua gagal
    return getArtistRadioSongs(
      anchorSong.artist,
      currentSongTitle: anchorSong.title,
      limit: limit,
    );
  }

  /// Fetch Artist & Genre Radio / Trending tracks for endless continuous playback
  Future<List<Song>> getArtistRadioSongs(String artist, {String? currentSongTitle, int limit = 15}) async {
    final cleanArtist = artist
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll('Various Artists', '')
        .replaceAll('- Topic', '')
        .replaceAll('Topic', '')
        .trim();

    if (cleanArtist.isEmpty) return [];

    final List<Song> radioSongs = [];
    final Set<String> seenIds = {};
    final Set<String> seenCoreTitles = {};
    final String currentCore = currentSongTitle != null ? normalizeCoreTitle(currentSongTitle, cleanArtist) : '';
    if (currentCore.isNotEmpty) seenCoreTitles.add(currentCore);

    final searchQueries = [
      'Lagu Hits Pop Band sejenis $cleanArtist official',
      '$cleanArtist top songs hits trending',
    ];

    for (final q in searchQueries) {
      try {
        final results = await searchSongs(q, limit: limit);
        for (final s in results) {
          final candCore = normalizeCoreTitle(s.title, s.artist);
          if (candCore.isEmpty || seenCoreTitles.contains(candCore)) continue;
          if (currentCore.length >= 3 &&
              RegExp(r'\b' + RegExp.escape(currentCore) + r'\b').hasMatch(candCore)) {
            continue;
          }

          if (seenIds.add(s.id)) {
            seenCoreTitles.add(candCore);
            radioSongs.add(s);
          }
        }
      } catch (_) {}
      if (radioSongs.length >= limit) break;
    }

    radioSongs.shuffle();
    return radioSongs;
  }

  /// 🎤 Smart Hybrid Karaoke: Cari versi Minus-One / Karaoke Instrumental resmi di YouTube
  Future<Song?> findKaraokeTrack(Song originalSong) async {
    final cleanTitle = formatSongTitle(originalSong.title);
    final cleanArtist = originalSong.artist
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll('Various Artists', '')
        .replaceAll('- Topic', '')
        .replaceAll('Topic', '')
        .trim();

    final List<String> searchQueries = [
      '$cleanTitle $cleanArtist karaoke minus one',
      '$cleanTitle $cleanArtist karaoke instrumental',
      '$cleanTitle karaoke tanpa vokal',
    ];

    final Set<String> seenIds = {
      if (originalSong.youtubeId != null) originalSong.youtubeId!,
      originalSong.id.replaceFirst('yt_', ''),
    };
    final List<Map<String, dynamic>> rawCandidates = [];

    // 1. Coba cari via InnerTube dengan raw title YouTube asli
    for (final q in searchQueries) {
      try {
        final uri = Uri.parse('https://www.youtube.com/youtubei/v1/search?prettyPrint=false');
        final payload = json.encode({
          'context': {
            'client': {
              'clientName': 'WEB',
              'clientVersion': '2.20240401.01.00',
              'hl': 'id',
              'gl': 'ID',
            }
          },
          'query': q,
        });

        final res = await http.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
          },
          body: payload,
        ).timeout(const Duration(seconds: 4));

        if (res.statusCode == 200) {
          final data = json.decode(res.body);

          void extractVideos(dynamic obj) {
            if (rawCandidates.length >= 20) return;
            if (obj is Map) {
              Map? v;
              if (obj.containsKey('videoRenderer')) {
                v = obj['videoRenderer'] as Map?;
              } else if (obj.containsKey('compactVideoRenderer')) {
                v = obj['compactVideoRenderer'] as Map?;
              }

              if (v != null) {
                final vid = v['videoId'] as String?;
                String rawTitle = '';
                if (v['title'] is Map) {
                  final runs = v['title']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawTitle = runs[0]['text'] as String? ?? '';
                  } else if (v['title']['simpleText'] != null) {
                    rawTitle = v['title']['simpleText'] as String? ?? '';
                  }
                }

                String rawOwner = '';
                if (v['ownerText'] is Map) {
                  final runs = v['ownerText']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawOwner = runs[0]['text'] as String? ?? '';
                  }
                } else if (v['shortBylineText'] is Map) {
                  final runs = v['shortBylineText']['runs'] as List?;
                  if (runs != null && runs.isNotEmpty) {
                    rawOwner = runs[0]['text'] as String? ?? '';
                  }
                }

                final lenText = v['lengthText']?['simpleText'] as String? ?? '';
                final seconds = _parseDuration(lenText);
                final thumbnails = v['thumbnail']?['thumbnails'] as List? ?? [];
                final thumb = thumbnails.isNotEmpty
                    ? (thumbnails.last['url'] as String? ?? 'https://i.ytimg.com/vi/$vid/hqdefault.jpg')
                    : 'https://i.ytimg.com/vi/$vid/hqdefault.jpg';

                if (vid != null && vid.isNotEmpty && rawTitle.isNotEmpty && seenIds.add(vid)) {
                  rawCandidates.add({
                    'id': vid,
                    'rawTitle': rawTitle,
                    'author': rawOwner,
                    'seconds': seconds,
                    'thumb': thumb,
                  });
                }
              }

              obj.forEach((key, val) => extractVideos(val));
            } else if (obj is List) {
              for (final item in obj) {
                extractVideos(item);
              }
            }
          }

          extractVideos(data);
        }
      } catch (_) {}

      if (rawCandidates.length >= 8) break;
    }

    // 2. Fallback via YoutubeExplode jika InnerTube kosong
    if (rawCandidates.isEmpty) {
      for (final q in searchQueries.take(2)) {
        try {
          final results = await _yt.search.search(q).timeout(const Duration(seconds: 4));
          for (final item in results) {
            final vid = item.id.value;
            if (seenIds.add(vid)) {
              rawCandidates.add({
                'id': vid,
                'rawTitle': item.title,
                'author': item.author,
                'seconds': item.duration?.inSeconds ?? 0,
                'thumb': item.thumbnails.highResUrl,
              });
            }
          }
        } catch (_) {}
        if (rawCandidates.isNotEmpty) break;
      }
    }

    if (rawCandidates.isEmpty) return null;

    // 3. Smart Relevance Scoring
    Map<String, dynamic>? best;
    double highestScore = -999.0;
    final origDur = originalSong.durationSeconds;
    final lowerTitle = cleanTitle.toLowerCase();

    for (final cand in rawCandidates) {
      double score = 0.0;
      final rawT = (cand['rawTitle'] as String).toLowerCase();
      final author = (cand['author'] as String).toLowerCase();
      final combined = '$rawT $author';
      final candSec = cand['seconds'] as int;

      // Positive keywords for karaoke/minus-one
      if (combined.contains('karaoke')) score += 30.0;
      if (combined.contains('minus one') || combined.contains('minus-one')) score += 25.0;
      if (combined.contains('instrumental') || combined.contains('instrumen')) score += 20.0;
      if (combined.contains('tanpa vokal') || combined.contains('no vocal') || combined.contains('backing track')) score += 20.0;
      if (combined.contains('akustik karaoke') || combined.contains('piano karaoke') || combined.contains('guitar karaoke')) score += 15.0;

      // Check title match
      final titleWords = lowerTitle.split(RegExp(r'\s+')).where((w) => w.length > 2);
      for (final w in titleWords) {
        if (combined.contains(w)) score += 5.0;
      }

      // Negative keywords (Vocal covers, reaction, etc.)
      if (combined.contains('vocal cover') || combined.contains('cover vokal') || combined.contains('with vocal') || combined.contains('ada vokal')) {
        score -= 40.0;
      }
      if (combined.contains('official music video') || combined.contains('official video') || combined.contains('official audio')) {
        if (!combined.contains('karaoke') && !combined.contains('instrumental')) {
          score -= 30.0;
        }
      }
      if (combined.contains('reaction') || combined.contains('tutorial') || combined.contains('belajar')) {
        if (!combined.contains('karaoke') && !combined.contains('minus one') && !combined.contains('instrumental')) {
          score -= 25.0;
        }
      }

      // Duration comparison
      if (origDur > 20 && candSec > 20) {
        final diff = (candSec - origDur).abs();
        if (diff <= 15) {
          score += 15.0;
        } else if (diff <= 30) {
          score += 10.0;
        } else if (diff <= 60) {
          score += 5.0;
        } else if (diff > 120) {
          score -= 15.0;
        }
      }

      if (score > highestScore) {
        highestScore = score;
        best = cand;
      }
    }

    if (best != null && highestScore >= 20.0) {
      final vid = best['id'] as String;
      return Song(
        id: 'yt_$vid',
        youtubeId: vid,
        title: '${originalSong.title} (Karaoke)',
        artist: originalSong.artist,
        album: 'Minus-One Instrumental',
        artworkUrl: originalSong.artworkUrl.isNotEmpty ? originalSong.artworkUrl : (best['thumb'] as String),
        durationSeconds: (best['seconds'] as int) > 0 ? (best['seconds'] as int) : originalSong.durationSeconds,
        isLive: false,
      );
    }

    return null;
  }

  /// Search official albums and community album playlists via YouTube Music InnerTube
  Future<List<Album>> searchAlbums(String query, {int limit = 20}) async {
    final List<Album> albumList = [];
    final Set<String> seenIds = {};

    try {
      final uri = Uri.parse('https://music.youtube.com/youtubei/v1/search?prettyPrint=false');
      final payload = json.encode({
        'context': {
          'client': {
            'clientName': 'WEB_REMIX',
            'clientVersion': '1.20240401.01.00',
            'hl': 'id',
            'gl': 'ID',
          }
        },
        'query': query,
      });

      final res = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        },
        body: payload,
      ).timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);

        void extractAlbums(dynamic obj) {
          if (albumList.length >= limit) return;
          if (obj is Map) {
            if (obj.containsKey('musicResponsiveListItemRenderer')) {
              final item = obj['musicResponsiveListItemRenderer'] as Map;
              final flex = item['flexColumns'] as List? ?? [];

              String title = '';
              String subtitle = '';
              String browseId = '';
              String thumb = '';

              final thumbs = item['thumbnail']?['musicThumbnailRenderer']?['thumbnail']?['thumbnails'] as List? ?? [];
              if (thumbs.isNotEmpty) {
                thumb = thumbs.last['url'] as String? ?? '';
              }

              if (flex.isNotEmpty) {
                final runs = flex[0]['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List? ?? [];
                if (runs.isNotEmpty) {
                  title = runs[0]['text'] as String? ?? '';
                  browseId = runs[0]['navigationEndpoint']?['browseEndpoint']?['browseId'] as String? ?? '';
                }
              }

              if (flex.length > 1) {
                final runs = flex[1]['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List? ?? [];
                final parts = runs.map((r) => r['text'] as String? ?? '').where((s) => s != '•' && s != ' • ' && s.trim().isNotEmpty).toList();
                subtitle = parts.join(' • ');
              }

              if (browseId.isEmpty) {
                browseId = item['navigationEndpoint']?['browseEndpoint']?['browseId'] as String? ?? '';
              }

              final subLower = subtitle.toLowerCase();
              final isAlbumOrPlaylist = browseId.startsWith('MPRE') ||
                  browseId.startsWith('VL') ||
                  subLower.contains('album') ||
                  subLower.contains('playlist');

              if (browseId.isNotEmpty && title.isNotEmpty && isAlbumOrPlaylist && seenIds.add(browseId)) {
                String artistName = subtitle;
                String? releaseYear;
                if (subLower.contains('album • ') || subLower.contains('playlist • ')) {
                  final tokens = subtitle.split('•').map((s) => s.trim()).toList();
                  if (tokens.length >= 2) {
                    artistName = tokens[1];
                  }
                  if (tokens.length >= 3 && RegExp(r'^\d{4}$').hasMatch(tokens.last)) {
                    releaseYear = tokens.last;
                  }
                }

                albumList.add(Album(
                  id: browseId,
                  browseId: browseId,
                  title: title,
                  artist: artistName.isNotEmpty ? artistName : 'Various Artists',
                  artworkUrl: thumb.isNotEmpty ? thumb : 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=500',
                  type: subLower.contains('playlist') ? 'Playlist' : 'Album',
                  year: releaseYear,
                ));
              }
            }

            for (final v in obj.values) {
              extractAlbums(v);
            }
          } else if (obj is List) {
            for (final item in obj) {
              extractAlbums(item);
            }
          }
        }

        extractAlbums(data);
      }
    } catch (e) {
      print('Search albums notice: $e');
    }

    return albumList;
  }

  /// Fetches tracklist for an album or playlist via YouTube Music browse endpoint
  Future<List<Song>> getAlbumTracks(
    String browseId, {
    String? fallbackArtwork,
    String? fallbackAlbumName,
    String? fallbackArtist,
  }) async {
    final List<Song> tracks = [];
    final Set<String> seenIds = {};

    try {
      final uri = Uri.parse('https://music.youtube.com/youtubei/v1/browse?prettyPrint=false');
      final payload = json.encode({
        'context': {
          'client': {
            'clientName': 'WEB_REMIX',
            'clientVersion': '1.20240401.01.00',
            'hl': 'id',
            'gl': 'ID',
          }
        },
        'browseId': browseId,
      });

      final res = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        },
        body: payload,
      ).timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final data = json.decode(res.body);

        void extractTracks(dynamic obj) {
          if (obj is Map) {
            if (obj.containsKey('musicResponsiveListItemRenderer')) {
              final item = obj['musicResponsiveListItemRenderer'] as Map;
              final flex = item['flexColumns'] as List? ?? [];

              String title = '';
              String artist = fallbackArtist ?? '';
              String vid = item['playlistItemData']?['videoId'] as String? ?? '';
              int durationSec = 0;

              if (vid.isEmpty) {
                final play = item['overlay']?['musicItemThumbnailOverlayRenderer']?['content']?['musicPlayButtonRenderer']?['playNavigationEndpoint']?['watchEndpoint'] as Map?;
                vid = play?['videoId'] as String? ?? '';
              }

              if (flex.isNotEmpty) {
                final runs = flex[0]['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List? ?? [];
                if (runs.isNotEmpty) {
                  title = runs[0]['text'] as String? ?? '';
                  if (vid.isEmpty) {
                    vid = runs[0]['navigationEndpoint']?['watchEndpoint']?['videoId'] as String? ?? '';
                  }
                }
              }

              if (flex.length > 1) {
                final runs = flex[1]['musicResponsiveListItemFlexColumnRenderer']?['text']?['runs'] as List? ?? [];
                if (runs.isNotEmpty) {
                  final textRuns = runs.map((r) => r['text'] as String? ?? '').where((s) => s != '•' && s != ' • ' && s.trim().isNotEmpty).toList();
                  if (textRuns.isNotEmpty) {
                    artist = textRuns.first;
                  }
                }
              }

              final fixedCols = item['fixedColumns'] as List? ?? [];
              if (fixedCols.isNotEmpty) {
                final durRuns = fixedCols[0]['musicResponsiveListItemFixedColumnRenderer']?['text']?['runs'] as List? ?? [];
                if (durRuns.isNotEmpty) {
                  durationSec = _parseDuration(durRuns[0]['text'] as String? ?? '');
                }
              }

              String thumb = fallbackArtwork ?? '';
              final thumbs = item['thumbnail']?['musicThumbnailRenderer']?['thumbnail']?['thumbnails'] as List? ?? [];
              if (thumbs.isNotEmpty) {
                thumb = thumbs.last['url'] as String? ?? thumb;
              }

              if (vid.isNotEmpty && title.isNotEmpty && seenIds.add(vid)) {
                tracks.add(Song(
                  id: 'yt_$vid',
                  youtubeId: vid,
                  title: formatSongTitle(title),
                  artist: artist.isNotEmpty ? artist : (fallbackArtist ?? 'Various Artists'),
                  album: fallbackAlbumName ?? 'Album',
                  artworkUrl: thumb.isNotEmpty ? thumb : (fallbackArtwork ?? 'https://images.unsplash.com/photo-1511671782779-c97d3d27a1d4?w=500'),
                  durationSeconds: durationSec > 0 ? durationSec : 240,
                  isLive: false,
                ));
              }
            }

            for (final v in obj.values) {
              extractTracks(v);
            }
          } else if (obj is List) {
            for (final item in obj) {
              extractTracks(item);
            }
          }
        }

        extractTracks(data);
      }
    } catch (e) {
      print('Get album tracks notice: $e');
    }

    return tracks;
  }
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/song.dart';
import 'music_service.dart';

class SpotifyTrackQuery {
  final String title;
  final String artist;

  const SpotifyTrackQuery({
    required this.title,
    required this.artist,
  });

  String get searchQuery =>
      artist.isNotEmpty ? '$artist - $title' : title;
}

class SpotifyParsedPlaylist {
  final String name;
  final String sourceLabel;
  final List<SpotifyTrackQuery> tracks;

  const SpotifyParsedPlaylist({
    required this.name,
    required this.sourceLabel,
    required this.tracks,
  });
}

class SpotifyImportResult {
  final String playlistName;
  final int totalRequested;
  final List<Song> matchedSongs;
  final List<String> unmatchedTitles;

  const SpotifyImportResult({
    required this.playlistName,
    required this.totalRequested,
    required this.matchedSongs,
    required this.unmatchedTitles,
  });
}

class SpotifyImportService {
  final MusicService _musicService = MusicService();

  static const Map<String, String> _browserHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
    'Accept-Language': 'en-US,en;q=0.9,id;q=0.8',
  };

  /// Ekstrak daftar lagu dari link Spotify publik (playlist / album / track)
  /// atau daftar teks manual (1 baris = 1 lagu: "Artis - Judul Lagu").
  Future<SpotifyParsedPlaylist> parseInput(String rawInput, {String? customName}) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw Exception('Masukkan link playlist Spotify atau daftar lagu terlebih dahulu.');
    }

    // 1. Cek apakah berisi link Spotify (playlist / album / track)
    final spotifyRegex = RegExp(
      r'open\.spotify\.com/(?:intl-[a-z]{2}/)?(playlist|album|track)/([a-zA-Z0-9]+)',
      caseSensitive: false,
    );
    final match = spotifyRegex.firstMatch(trimmed);

    if (match != null) {
      final type = match.group(1)!.toLowerCase();
      final id = match.group(2)!;
      return _fetchFromSpotifyEmbed(type, id, customName: customName);
    }

    // 2. Fallback: Daftar lagu manual (satu lagu per baris)
    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('http'))
        .toList();

    if (lines.isEmpty) {
      throw Exception(
        'Format tautan tidak dikenali. Gunakan link open.spotify.com/playlist/... atau tempel daftar lagu (1 baris per lagu).',
      );
    }

    final tracks = <SpotifyTrackQuery>[];
    for (final rawLine in lines.take(60)) {
      final cleaned = rawLine.replaceFirst(RegExp(r'^\d+[\.\)\-]\s*'), '').trim();
      if (cleaned.isEmpty) continue;
      if (cleaned.contains(' - ')) {
        final parts = cleaned.split(' - ');
        tracks.add(SpotifyTrackQuery(
          artist: parts.first.trim(),
          title: parts.sublist(1).join(' - ').trim(),
        ));
      } else {
        tracks.add(SpotifyTrackQuery(title: cleaned, artist: ''));
      }
    }

    return SpotifyParsedPlaylist(
      name: (customName != null && customName.trim().isNotEmpty)
          ? customName.trim()
          : 'Playlist Impor (${tracks.length} Lagu)',
      sourceLabel: 'Daftar Teks',
      tracks: tracks,
    );
  }

  Future<SpotifyParsedPlaylist> _fetchFromSpotifyEmbed(
    String type,
    String id, {
    String? customName,
  }) async {
    final embedUri = Uri.parse('https://open.spotify.com/embed/$type/$id');
    final resp = await http
        .get(embedUri, headers: _browserHeaders)
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode != 200) {
      throw Exception(
        'Gagal membaca halaman Spotify (HTTP ${resp.statusCode}). Pastikan playlist bersifat Publik.',
      );
    }

    final body = resp.body;
    final nextDataMatch = RegExp(
      r'<script[^>]*id="__NEXT_DATA__"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(body);

    String playlistName = '';
    final tracks = <SpotifyTrackQuery>[];

    if (nextDataMatch != null) {
      try {
        final decoded = jsonDecode(nextDataMatch.group(1)!) as Map<String, dynamic>;
        final entity = decoded['props']?['pageProps']?['state']?['data']?['entity'];
        if (entity is Map<String, dynamic>) {
          playlistName = (entity['name'] ?? entity['title'] ?? '').toString().trim();

          if (type == 'track') {
            final title = (entity['name'] ?? entity['title'] ?? '').toString().trim();
            final artistsRaw = entity['artists'];
            String artist = '';
            if (artistsRaw is List) {
              artist = artistsRaw
                  .map((a) => (a is Map ? (a['name'] ?? '') : '').toString().trim())
                  .where((s) => s.isNotEmpty)
                  .join(', ');
            } else if (entity['subtitle'] != null) {
              artist = entity['subtitle'].toString().trim();
            }
            if (title.isNotEmpty) {
              tracks.add(SpotifyTrackQuery(title: title, artist: artist));
            }
          } else {
            final trackList = entity['trackList'];
            if (trackList is List) {
              for (final item in trackList) {
                if (item is! Map) continue;
                final title = (item['title'] ?? item['name'] ?? '').toString().trim();
                final subtitle = (item['subtitle'] ?? '').toString().trim();
                if (title.isNotEmpty) {
                  tracks.add(SpotifyTrackQuery(
                    title: title,
                    artist: subtitle.replaceAll('\u00a0', ' '),
                  ));
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    // Fallback oEmbed jika hanya 1 track atau JSON struktur berubah
    if (tracks.isEmpty) {
      try {
        final oembedUri = Uri.parse(
          'https://open.spotify.com/oembed?url=${Uri.encodeComponent('https://open.spotify.com/$type/$id')}',
        );
        final oResp = await http
            .get(oembedUri, headers: _browserHeaders)
            .timeout(const Duration(seconds: 10));
        if (oResp.statusCode == 200) {
          final oJson = jsonDecode(oResp.body) as Map<String, dynamic>;
          final oTitle = (oJson['title'] ?? '').toString().trim();
          if (oTitle.isNotEmpty) {
            if (playlistName.isEmpty) playlistName = oTitle;
            if (type == 'track') {
              tracks.add(SpotifyTrackQuery(title: oTitle, artist: ''));
            }
          }
        }
      } catch (_) {}
    }

    if (tracks.isEmpty) {
      throw Exception(
        'Tidak ada lagu yang bisa dibaca dari link Spotify tersebut. Pastikan playlist diatur ke Publik (Public), atau tempel daftar judul lagunya langsung.',
      );
    }

    final resolvedName = (customName != null && customName.trim().isNotEmpty)
        ? customName.trim()
        : (playlistName.isNotEmpty ? playlistName : 'Spotify Import');

    return SpotifyParsedPlaylist(
      name: resolvedName,
      sourceLabel: 'Spotify ($type)',
      tracks: tracks.take(60).toList(),
    );
  }

  /// Mencocokkan daftar track Spotify ke katalog MaoneArt Music (YouTube Music)
  /// menggunakan MusicService.searchSongs tanpa menyentuh core playback engine.
  Future<SpotifyImportResult> importAndMatch(
    SpotifyParsedPlaylist parsed, {
    void Function(int matched, int processed, int total, String currentTrack)? onProgress,
  }) async {
    final total = parsed.tracks.length;
    final matchedSongs = <Song>[];
    final unmatched = <String>[];
    final seenIds = <String>{};
    int processed = 0;

    // Proses batch 3 lagu serentak agar cepat & tidak memicu throttling YouTube
    const batchSize = 3;
    for (int i = 0; i < total; i += batchSize) {
      final batch = parsed.tracks.sublist(
        i,
        (i + batchSize) > total ? total : (i + batchSize),
      );

      final batchFutures = batch.map((t) async {
        try {
          final results = await _musicService.searchSongs(t.searchQuery, limit: 3);
          if (results.isNotEmpty) {
            return MapEntry<SpotifyTrackQuery, Song?>(t, results.first);
          }
          // Coba ulang hanya dengan judul bila query artis + judul kosong
          if (t.artist.isNotEmpty) {
            final retry = await _musicService.searchSongs(t.title, limit: 2);
            if (retry.isNotEmpty) {
              return MapEntry<SpotifyTrackQuery, Song?>(t, retry.first);
            }
          }
        } catch (_) {}
        return MapEntry<SpotifyTrackQuery, Song?>(t, null);
      });

      final batchResults = await Future.wait(batchFutures);
      for (final entry in batchResults) {
        processed++;
        final song = entry.value;
        if (song != null && !seenIds.contains(song.id)) {
          seenIds.add(song.id);
          matchedSongs.add(song);
        } else if (song == null) {
          unmatched.add(entry.key.searchQuery);
        }
        onProgress?.call(matchedSongs.length, processed, total, entry.key.title);
      }
    }

    return SpotifyImportResult(
      playlistName: parsed.name,
      totalRequested: total,
      matchedSongs: matchedSongs,
      unmatchedTitles: unmatched,
    );
  }
}

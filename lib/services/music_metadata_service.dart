import 'dart:convert';
import 'package:http/http.dart' as http;
import 'music_service.dart';

class SongReleaseInfo {
  final String title;
  final String artist;
  final String albumName;
  final String releaseDateFormatted;
  final String genre;
  final int trackCount;
  final String artworkUrl;
  final String? biography;

  const SongReleaseInfo({
    required this.title,
    required this.artist,
    required this.albumName,
    required this.releaseDateFormatted,
    required this.genre,
    required this.trackCount,
    required this.artworkUrl,
    this.biography,
  });

  bool get isSingle => trackCount <= 2;
}

class MusicMetadataService {
  static final MusicMetadataService instance = MusicMetadataService._();
  MusicMetadataService._();

  static const _monthsId = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  String _formatIsoDate(String? iso) {
    if (iso == null || iso.isEmpty) return '-';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    return '${dt.day} ${_monthsId[dt.month - 1]} ${dt.year}';
  }

  /// Fetch official release date, album/single status, genre (iTunes API) + short bio (Wikipedia)
  Future<SongReleaseInfo?> fetchSongReleaseInfo(String rawTitle, String rawArtist) async {
    var cleanTitle = MusicService.formatSongTitle(rawTitle);
    var cleanArtist = rawArtist
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();

    // Parse "Artist - Title" when artist is YouTube channel name
    final dashParts = cleanTitle.split(RegExp(r'\s+[-–|]\s+'));
    if (dashParts.length >= 2) {
      cleanArtist = dashParts.first.trim();
      cleanTitle = dashParts.sublist(1).join(' ').trim();
    }

    String albumName = 'Single';
    String releaseDate = '-';
    String genre = 'Musik';
    int trackCount = 1;
    String artwork = '';
    String resolvedArtist = cleanArtist;
    String resolvedTitle = cleanTitle;

    // 1. iTunes Search API (free, no key needed)
    for (final country in ['id', 'us']) {
      try {
        final q = '$cleanTitle $cleanArtist'.trim();
        final uri = Uri.parse(
          'https://itunes.apple.com/search?term=${Uri.encodeComponent(q)}&entity=song&limit=1&country=$country',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final results = data['results'];
          if (results is List && results.isNotEmpty) {
            final item = results.first as Map;
            resolvedTitle = item['trackName']?.toString() ?? cleanTitle;
            resolvedArtist = item['artistName']?.toString() ?? cleanArtist;
            albumName = item['collectionName']?.toString() ?? 'Single';
            releaseDate = _formatIsoDate(item['releaseDate']?.toString());
            genre = item['primaryGenreName']?.toString() ?? 'Musik';
            trackCount = (item['trackCount'] as num?)?.toInt() ?? 1;
            final art100 = item['artworkUrl100']?.toString() ?? '';
            if (art100.isNotEmpty) {
              artwork = art100.replaceAll('100x100bb', '600x600bb');
            }
            break;
          }
        }
      } catch (_) {}
    }

    // 2. Wikipedia short bio for song or artist
    String? bio = await fetchWikipediaSummary('$resolvedTitle ($resolvedArtist)');
    bio ??= await fetchWikipediaSummary(resolvedTitle);
    bio ??= await fetchArtistBio(resolvedArtist);

    return SongReleaseInfo(
      title: resolvedTitle,
      artist: resolvedArtist,
      albumName: albumName,
      releaseDateFormatted: releaseDate,
      genre: genre,
      trackCount: trackCount,
      artworkUrl: artwork,
      biography: bio,
    );
  }

  Future<String?> fetchArtistBio(String artistName) async {
    final clean = artistName
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();
    if (clean.isEmpty) return null;
    return await fetchWikipediaSummary(clean);
  }

  Future<String?> fetchWikipediaSummary(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return null;
    for (final lang in ['id', 'en']) {
      try {
        final uri = Uri.parse(
          'https://$lang.wikipedia.org/api/rest_v1/page/summary/${Uri.encodeComponent(clean.replaceAll(' ', '_'))}',
        );
        final res = await http.get(
          uri,
          headers: const {'User-Agent': 'MaoneArtMusic/1.0 (https://maoneart.my.id)'},
        ).timeout(const Duration(seconds: 4));
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final type = data['type']?.toString() ?? '';
          if (type == 'disambiguation') continue;
          final extract = data['extract']?.toString().trim();
          if (extract != null && extract.length > 40) {
            return extract;
          }
        }
      } catch (_) {}
    }
    return null;
  }
}

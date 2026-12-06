import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';
import 'music_service.dart';
import 'storage_service.dart';

class RecapSongStat {
  final Song song;
  final int playCount;

  const RecapSongStat({required this.song, required this.playCount});
}

class RecapArtistStat {
  final String name;
  final String artworkUrl;
  final int playCount;

  const RecapArtistStat({
    required this.name,
    required this.artworkUrl,
    required this.playCount,
  });
}

class RecapSummary {
  final int totalPlays;
  final int totalMinutes;
  final List<RecapSongStat> topSongs;
  final List<RecapArtistStat> topArtists;

  const RecapSummary({
    required this.totalPlays,
    required this.totalMinutes,
    required this.topSongs,
    required this.topArtists,
  });
}

class MusicRecapService {
  static final MusicRecapService instance = MusicRecapService._();
  MusicRecapService._();

  static const String _kStatsKey = 'maoneart_music_recap_stats_v1';
  static const String _kMinutesKey = 'maoneart_music_recap_seconds_v1';
  String? _lastRecordedId;
  DateTime _lastRecordedAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> recordPlay(Song song) async {
    // Prevent duplicate counts for rapid rebuilds on the same song within 15s
    final now = DateTime.now();
    if (_lastRecordedId == song.id && now.difference(_lastRecordedAt).inSeconds < 15) {
      return;
    }
    _lastRecordedId = song.id;
    _lastRecordedAt = now;

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kStatsKey);
      final Map<String, dynamic> map = raw != null ? Map<String, dynamic>.from(json.decode(raw)) : {};

      final existing = map[song.id] is Map ? Map<String, dynamic>.from(map[song.id]) : <String, dynamic>{};
      final count = ((existing['count'] as num?)?.toInt() ?? 0) + 1;
      map[song.id] = {
        'song': song.toMap(),
        'count': count,
      };

      await prefs.setString(_kStatsKey, json.encode(map));

      final prevSec = prefs.getInt(_kMinutesKey) ?? 0;
      final addSec = song.durationSeconds > 0 ? song.durationSeconds : 210;
      await prefs.setInt(_kMinutesKey, prevSec + addSec);
    } catch (_) {}
  }

  Future<RecapSummary> getSummary() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kStatsKey);
      final Map<String, dynamic> map = raw != null ? Map<String, dynamic>.from(json.decode(raw)) : {};

      // Seed from existing recent playback history if recap map is empty
      if (map.isEmpty) {
        final recent = await StorageService().getRecent();
        int seedSec = 0;
        for (int i = 0; i < recent.length; i++) {
          final s = recent[i];
          final weight = (recent.length - i).clamp(1, 5);
          map[s.id] = {'song': s.toMap(), 'count': weight};
          seedSec += (s.durationSeconds > 0 ? s.durationSeconds : 200) * weight;
        }
        if (map.isNotEmpty) {
          await prefs.setString(_kStatsKey, json.encode(map));
          await prefs.setInt(_kMinutesKey, seedSec);
        }
      }

      int totalPlays = 0;
      final List<RecapSongStat> songStats = [];
      final Map<String, ({int count, String art})> artistMap = {};

      for (final val in map.values) {
        if (val is! Map) continue;
        final songData = val['song'];
        if (songData is! Map) continue;
        final song = Song.fromMap(Map<String, dynamic>.from(songData));
        final count = (val['count'] as num?)?.toInt() ?? 1;
        totalPlays += count;
        songStats.add(RecapSongStat(song: song, playCount: count));

        // Extract clean artist name
        var artName = song.artist.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '').trim();
        final cleanTitle = MusicService.formatSongTitle(song.title);
        final dash = cleanTitle.split(RegExp(r'\s+[-–|]\s+'));
        if (dash.length >= 2 && dash.first.trim().isNotEmpty) {
          artName = dash.first.trim();
        }
        if (artName.isNotEmpty) {
          final prev = artistMap[artName];
          artistMap[artName] = (
            count: (prev?.count ?? 0) + count,
            art: prev?.art.isNotEmpty == true ? prev!.art : song.artworkUrl,
          );
        }
      }

      songStats.sort((a, b) => b.playCount.compareTo(a.playCount));
      final artistStats = artistMap.entries
          .map((e) => RecapArtistStat(name: e.key, artworkUrl: e.value.art, playCount: e.value.count))
          .toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));

      final totalSec = prefs.getInt(_kMinutesKey) ?? (totalPlays * 200);
      return RecapSummary(
        totalPlays: totalPlays,
        totalMinutes: (totalSec / 60).round(),
        topSongs: songStats.take(5).toList(),
        topArtists: artistStats.take(3).toList(),
      );
    } catch (_) {
      return const RecapSummary(
        totalPlays: 0,
        totalMinutes: 0,
        topSongs: [],
        topArtists: [],
      );
    }
  }
}

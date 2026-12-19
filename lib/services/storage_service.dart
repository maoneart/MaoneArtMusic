import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';
import '../models/playlist.dart';

class StorageService {
  static const String _favoritesKey = 'maoneart_favorites';
  static const String _playlistsKey = 'maoneart_playlists';
  static const String _recentKey = 'maoneart_recent';
  static const String _sessionKey = 'maoneart_playback_session';

  /// Save Last Playback Session (current song, queue, index & resume position)
  Future<void> savePlaybackSession({
    required Song currentSong,
    required List<Song> queue,
    required int currentIndex,
    required Duration position,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Simpan hingga 50 lagu di sekitar currentIndex agar SharedPreferences tetap ringan & cepat
      int start = 0;
      int end = queue.length;
      int adjustedIndex = currentIndex;
      if (queue.length > 50) {
        start = (currentIndex - 15).clamp(0, queue.length - 50);
        end = (start + 50).clamp(0, queue.length);
        adjustedIndex = (currentIndex - start).clamp(0, end - start - 1);
      }
      final trimmedQueue = queue.sublist(start, end);
      final payload = {
        'song': currentSong.toMap(),
        'queue': trimmedQueue.map((s) => s.toMap()).toList(),
        'index': adjustedIndex,
        'positionMs': position.inMilliseconds,
      };
      await prefs.setString(_sessionKey, json.encode(payload));
    } catch (_) {}
  }

  /// Restore Last Playback Session
  Future<({Song song, List<Song> queue, int index, Duration position})?> getPlaybackSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionKey);
      if (raw == null || raw.isEmpty) return null;
      final Map<String, dynamic> decoded = json.decode(raw);
      if (decoded['song'] is! Map) return null;
      final song = Song.fromMap(Map<String, dynamic>.from(decoded['song']));
      final List<Song> queue = (decoded['queue'] is List)
          ? (decoded['queue'] as List)
              .whereType<Map>()
              .map((m) => Song.fromMap(Map<String, dynamic>.from(m)))
              .toList()
          : <Song>[song];
      if (queue.isEmpty) queue.add(song);
      final rawIdx = (decoded['index'] as num?)?.toInt() ?? 0;
      final safeIdx = rawIdx.clamp(0, queue.length - 1);
      final posMs = (decoded['positionMs'] as num?)?.toInt() ?? 0;
      return (
        song: song,
        queue: queue,
        index: safeIdx,
        position: Duration(milliseconds: posMs < 0 ? 0 : posMs),
      );
    } catch (_) {
      return null;
    }
  }

  /// Save Favorite Songs
  Future<void> saveFavorites(List<Song> songs) async {
    final prefs = await SharedPreferences.getInstance();
    final String data = json.encode(songs.map((s) => s.toMap()).toList());
    await prefs.setString(_favoritesKey, data);
  }

  /// Get Favorite Songs
  Future<List<Song>> getFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString(_favoritesKey);
    if (data == null || data.isEmpty) return [];

    try {
      final List decoded = json.decode(data);
      return decoded.map((item) => Song.fromMap(item)).toList();
    } catch (e) {
      return [];
    }
  }

  /// Save Playlists
  Future<void> savePlaylists(List<Playlist> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    final String data = json.encode(playlists.map((p) => p.toMap()).toList());
    await prefs.setString(_playlistsKey, data);
  }

  /// Get Playlists
  Future<List<Playlist>> getPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString(_playlistsKey);
    if (data == null || data.isEmpty) return [];

    try {
      final List decoded = json.decode(data);
      return decoded.map((item) => Playlist.fromMap(item)).toList();
    } catch (e) {
      return [];
    }
  }

  /// Save Recently Played
  Future<void> saveRecent(List<Song> songs) async {
    final prefs = await SharedPreferences.getInstance();
    final String data = json.encode(songs.map((s) => s.toMap()).toList());
    await prefs.setString(_recentKey, data);
  }

  /// Get Recently Played
  Future<List<Song>> getRecent() async {
    final prefs = await SharedPreferences.getInstance();
    final String? data = prefs.getString(_recentKey);
    if (data == null || data.isEmpty) return [];

    try {
      final List decoded = json.decode(data);
      return decoded.map((item) => Song.fromMap(item)).toList();
    } catch (e) {
      return [];
    }
  }
}

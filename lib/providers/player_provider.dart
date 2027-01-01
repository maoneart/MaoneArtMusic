import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/song.dart';
import '../models/lyric_line.dart';
import '../services/youtube_audio_extractor.dart';
import '../services/audio_handler.dart';
import '../services/storage_service.dart';
import '../services/music_service.dart';
import '../services/audio_cache_service.dart';

enum PlayerLoadingStatus { idle, loading, playing, paused, error }
enum MusicRepeatMode { off, all, one }

class PlayerStateNotifier extends ChangeNotifier {
  AudioPlayer? _fallbackPlayer;
  final StorageService _storageService = StorageService();
  final MusicService _musicService = MusicService();

  AudioPlayer get _player => globalAudioHandler?.player ?? (_fallbackPlayer ??= AudioPlayer());

  Song? _currentSong;
  List<Song> _queue = [];
  int _currentIndex = -1;
  PlayerLoadingStatus _status = PlayerLoadingStatus.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  /// Isolated high-frequency position notifier (prevents 5-10x/sec full-screen rebuild storms)
  final ValueNotifier<Duration> positionNotifier = ValueNotifier<Duration>(Duration.zero);
  bool _isShuffle = false;
  MusicRepeatMode _repeatMode = MusicRepeatMode.off;
  String _audioQuality = 'high'; // 'high', 'medium', 'low'
  String? _errorMessage;
  String? _currentLyrics;
  List<LyricLine> _parsedLyrics = [];
  String? _plainLyrics;
  bool _isLoadingLyrics = false;
  bool _isPlayingOffline = false;
  int _playRequestId = 0;
  int _lyricsRequestId = 0;
  static final Map<String, String> _lyricsMemoryCache = {};
  int _consecutiveAutoSkips = 0;
  String? _retriedSongId;
  bool _isExtendingQueue = false;
  Completer<void>? _extendingQueueCompleter;
  String? _lastPreloadedSongId;
  Timer? _skipDebounceTimer;

  // 💾 Persistent Playback Session Restore (lanjutan lagu & antrean setelah app ditutup)
  bool _hasPendingRestoredSession = false;
  Duration? _pendingResumePosition;
  String? _pendingResumeSongId;
  DateTime _lastSessionPersistAt = DateTime.fromMillisecondsSinceEpoch(0);

  // 🎤 Smart Hybrid Karaoke State
  bool _isKaraokeMode = false;
  bool _isSearchingKaraoke = false;
  Song? _originalSongBeforeKaraoke;
  Song? _karaokeSong;
  String? _karaokeError;

  // 🎛️ Audio Effects & System Equalizer State
  static const MethodChannel _equalizerChannel = MethodChannel('com.maoneart.music/equalizer');
  double _playbackSpeed = 1.0;
  double _volume = 1.0;

  bool get isEqualizerEnabled => _playbackSpeed != 1.0 || _volume != 1.0;
  String get equalizerPreset => _playbackSpeed == 1.0 ? 'Normal' : '${_playbackSpeed}x';
  double get playbackSpeed => _playbackSpeed;
  double get volume => _volume;

  Song? get currentSong => _currentSong;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  PlayerLoadingStatus get status => _status;
  bool get isLoading => _status == PlayerLoadingStatus.loading;
  bool get isPlaying => _player.playing || _status == PlayerLoadingStatus.playing;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isShuffle => _isShuffle;
  MusicRepeatMode get repeatMode => _repeatMode;
  String get audioQuality => _audioQuality;
  String? get errorMessage => _errorMessage;
  String? get currentLyrics => _currentLyrics;
  List<LyricLine> get parsedLyrics => _parsedLyrics;
  String? get plainLyrics => _plainLyrics;
  bool get isSyncedLyrics => _parsedLyrics.isNotEmpty;
  bool get isLoadingLyrics => _isLoadingLyrics;
  bool get isPlayingOffline => _isPlayingOffline;
  bool get isKaraokeMode => _isKaraokeMode;
  bool get isSearchingKaraoke => _isSearchingKaraoke;
  Song? get karaokeSong => _karaokeSong;
  String? get karaokeError => _karaokeError;
  AudioPlayer get audioPlayer => _player;

  PlayerStateNotifier() {
    _initListeners();
    _bindGlobalHandlerCallbacks();
    _loadAudioPreferences();
    _restoreLastPlaybackSession();
  }

  /// Pulihkan lagu terakhir, posisi detik terakhir & antrean saat aplikasi dibuka ulang
  Future<void> _restoreLastPlaybackSession() async {
    try {
      final saved = await _storageService.getPlaybackSession();
      if (_currentSong != null) return; // Jangan timpa jika user sudah klik lagu lain

      if (saved != null) {
        _currentSong = saved.song;
        _queue = List<Song>.from(saved.queue);
        _currentIndex = saved.index;
        _duration = Duration(seconds: saved.song.durationSeconds);
        final maxPos = _duration > const Duration(seconds: 3)
            ? _duration - const Duration(seconds: 2)
            : Duration.zero;
        final clampedPos = saved.position > maxPos ? Duration.zero : saved.position;
        _position = clampedPos;
        positionNotifier.value = clampedPos;
        _pendingResumePosition = clampedPos;
        _pendingResumeSongId = saved.song.id;
        _hasPendingRestoredSession = true;
        _status = PlayerLoadingStatus.paused;
        notifyListeners();
        return;
      }

      // Fallback pertama kali: muat riwayat recent agar MiniPlayer & antrean tetap siap dilanjutkan
      final recent = await _storageService.getRecent();
      if (_currentSong == null && recent.isNotEmpty) {
        _currentSong = recent.first;
        _queue = List<Song>.from(recent);
        _currentIndex = 0;
        _duration = Duration(seconds: recent.first.durationSeconds);
        _position = Duration.zero;
        positionNotifier.value = Duration.zero;
        _pendingResumePosition = null;
        _hasPendingRestoredSession = true;
        _status = PlayerLoadingStatus.paused;
        notifyListeners();
      }
    } catch (_) {}
  }

  void _persistPlaybackSession({bool force = false}) {
    final song = _currentSong;
    if (song == null || _queue.isEmpty) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSessionPersistAt).inSeconds < 5) return;
    _lastSessionPersistAt = now;
    _storageService.savePlaybackSession(
      currentSong: song,
      queue: List<Song>.from(_queue),
      currentIndex: _currentIndex < 0 ? 0 : _currentIndex,
      position: _position,
    );
  }

  void _bindGlobalHandlerCallbacks() {
    if (globalAudioHandler != null) {
      globalAudioHandler!.onSkipToNextCallback = next;
      globalAudioHandler!.onSkipToPreviousCallback = previous;
      globalAudioHandler!.onPlayCallback = resume;
      globalAudioHandler!.onPauseCallback = pause;
      globalAudioHandler!.onSeekCallback = seek;
    }
  }

  void _initListeners() {
    _player.positionStream.listen((pos) {
      if (_hasPendingRestoredSession && !_player.playing) return;
      _position = pos;
      positionNotifier.value = pos;

      // 💾 Simpan posisi sesi pemutaran berkala tiap 5 detik (non-blocking)
      if (_player.playing && _currentSong != null) {
        _persistPlaybackSession();
      }

      // ⚡ Seamless Next-Track Preload: Saat lagu berjalan 60%, pre-cache URL lagu berikutnya
      if (_duration.inSeconds > 20 && pos.inSeconds > (_duration.inSeconds * 0.6).toInt()) {
        _preloadNextTrack();
      }
    });

    _player.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        notifyListeners();
      }
    });

    _player.playerStateStream.listen((state) {
      final playing = state.playing;
      final processingState = state.processingState;

      // 🛡️ Guard: saat sedang memuat lagu baru, jangan biarkan event transient lama menimpa status loading
      if (_status == PlayerLoadingStatus.loading && processingState != ProcessingState.ready) {
        return;
      }

      if (processingState == ProcessingState.completed) {
        _handleTrackCompletion();
      } else if (playing) {
        _status = PlayerLoadingStatus.playing;
      } else if (!playing && processingState != ProcessingState.idle) {
        _status = PlayerLoadingStatus.paused;
      } else if (processingState == ProcessingState.idle && _status != PlayerLoadingStatus.loading) {
        if (!_hasPendingRestoredSession) {
          _status = PlayerLoadingStatus.idle;
        }
      }
      notifyListeners();
    });

    _player.playbackEventStream.listen(
      (event) {},
      onError: (Object e, StackTrace st) {
        print("AudioPlayer playbackEvent notice: $e");
        if (_status == PlayerLoadingStatus.playing || _status == PlayerLoadingStatus.loading) {
          if (_currentSong != null) {
            final song = _currentSong!;
            // ⚡ Self-Healing Retry di posisi mana pun (awal maupun tengah lagu saat ganti Wi-Fi ⇄ 4G):
            // bersihkan cache basi & muat ulang lagu yang sama lalu lanjutkan di detik terakhir!
            if (_retriedSongId != song.id) {
              _retriedSongId = song.id;
              final resumePos = _position;
              if (resumePos.inSeconds >= 3) {
                _pendingResumePosition = resumePos;
                _pendingResumeSongId = song.id;
              }
              YoutubeAudioExtractor.clearCache();
              YoutubeAudioExtractor.evict(song.id);
              Future.delayed(const Duration(milliseconds: 250), () {
                if (_currentSong?.id == song.id) {
                  playSong(song, isAutoTransition: true);
                }
              });
              return;
            }
            YoutubeAudioExtractor.evict(song.id);
          }
          _status = PlayerLoadingStatus.error;
          _errorMessage = "Gagal memutar stream audio. Mencoba trek lain...";
          notifyListeners();
          if (_queue.length > 1 && _consecutiveAutoSkips < 3) {
            _consecutiveAutoSkips++;
            Future.delayed(const Duration(milliseconds: 500), () => next(isAuto: true));
          }
        }
      },
    );
  }

  void setAudioQuality(String quality) {
    if (quality.contains('320') || quality.toLowerCase().contains('tinggi')) {
      _audioQuality = 'high';
    } else if (quality.contains('160') || quality.toLowerCase().contains('sedang')) {
      _audioQuality = 'medium';
    } else {
      _audioQuality = 'low';
    }
    notifyListeners();
  }

  void toggleShuffle() {
    _isShuffle = !_isShuffle;
    notifyListeners();
  }

  void toggleRepeatMode() {
    if (_repeatMode == MusicRepeatMode.off) {
      _repeatMode = MusicRepeatMode.all;
    } else if (_repeatMode == MusicRepeatMode.all) {
      _repeatMode = MusicRepeatMode.one;
    } else {
      _repeatMode = MusicRepeatMode.off;
    }
    notifyListeners();
  }

  void _handleTrackCompletion() {
    if (_repeatMode == MusicRepeatMode.one && _currentSong != null) {
      seek(Duration.zero);
      resume();
    } else {
      next(isAuto: true);
    }
  }

  /// Mencoba memuat daftar kandidat URL stream ke ExoPlayer dengan verifikasi handshake & headers
  Future<String?> _tryLoadStreamCandidates(
    Song song,
    List<String> candidateUrls,
    int currentRequestId,
  ) async {
    if (candidateUrls.isEmpty) return null;
    final videoId = song.youtubeId ??
        (song.id.startsWith('yt_') ? song.id.substring(3) : song.id);
    final streamHeaders = YoutubeAudioExtractor.getStreamHeaders(videoId);

    for (final streamUrl in candidateUrls) {
      if (_playRequestId != currentRequestId) return null;
      try {
        final uri = Uri.parse(streamUrl);
        final needsHeaders = !song.isLive && uri.host.endsWith('googlevideo.com');

        final audioSource = AudioSource.uri(
          uri,
          headers: needsHeaders ? streamHeaders : null,
          tag: MediaItem(
            id: song.id,
            title: song.title,
            artist: song.artist,
            album: song.album,
            artUri: Uri.tryParse(song.artworkUrl),
            duration: Duration(seconds: song.durationSeconds),
          ),
        );

        await _player.setAudioSource(audioSource).timeout(const Duration(seconds: 9));
        if (_playRequestId != currentRequestId) return null;
        await _player.play();
        return streamUrl;
      } catch (sourceErr) {
        print("AudioSource load notice for candidate URL: $sourceErr");
        continue;
      }
    }
    return null;
  }

  /// ⚡ Musify-style Ultra-Fast Direct Playback Engine with 0ms Cache Support & Endless Queue
  Future<void> playSong(Song song, {List<Song>? newQueue, List<Song>? queue, int? index, bool isAutoTransition = false}) async {
    final int currentRequestId = ++_playRequestId;
    final List<Song>? targetQueue = newQueue ?? queue;
    _hasPendingRestoredSession = false;
    _skipDebounceTimer?.cancel();

    if (!isAutoTransition) {
      _consecutiveAutoSkips = 0;
      try {
        await _player.stop();
      } catch (_) {}
      if (_playRequestId != currentRequestId) return;
    }

    // 1. Queue Configuration
    if (targetQueue != null && targetQueue.isNotEmpty) {
      _queue = List.from(targetQueue);
      _currentIndex = index ?? _queue.indexWhere((s) => s.id == song.id);
      if (_currentIndex == -1) _currentIndex = 0;
      _currentSong = _queue[_currentIndex];
    } else {
      if (_queue.isEmpty || !_queue.any((s) => s.id == song.id)) {
        _queue = [song];
        _currentIndex = 0;
      } else {
        _currentIndex = _queue.indexWhere((s) => s.id == song.id);
      }
      _currentSong = _queue[_currentIndex];
    }

    // Jika antrean hanya 1 lagu (misal dari pencarian), segera bangun antrean Automix Radio (se-genre, beda lagu & penyanyi)
    if (_queue.length <= 1) {
      Future.microtask(() => _checkAndExtendQueue());
    }

    _bindGlobalHandlerCallbacks();

    // 2. Set MediaNotification metadata immediately
    if (globalAudioHandler != null && _currentSong != null) {
      globalAudioHandler!.setMediaItem(
        id: _currentSong!.id,
        title: _currentSong!.title,
        artist: _currentSong!.artist,
        album: _currentSong!.album,
        artUri: _currentSong!.artworkUrl,
        duration: Duration(seconds: _currentSong!.durationSeconds),
      );
    }

    // 3. Instant UI Status Update
    _status = PlayerLoadingStatus.loading;
    _position = Duration.zero;
    positionNotifier.value = Duration.zero;
    _duration = Duration(seconds: _currentSong!.durationSeconds);
    _errorMessage = null;
    _currentLyrics = null;
    _parsedLyrics = [];
    _plainLyrics = null;
    _isLoadingLyrics = false;
    _lyricsRequestId++;
    _isPlayingOffline = false;
    _isKaraokeMode = false;
    _isSearchingKaraoke = false;
    _karaokeSong = null;
    _originalSongBeforeKaraoke = null;
    _karaokeError = null;
    notifyListeners();

    // 4. Save to Recent History & Playback Session in Background (Non-blocking)
    Future.microtask(() {
      _recordRecentSong(_currentSong!);
      _persistPlaybackSession(force: true);
    });

    // ⚡ 5. Check Offline Audio Cache First (0ms Instant Local Playback!)
    try {
      final localPath = await AudioCacheService.instance.getLocalAudioPath(_currentSong!);
      if (localPath != null && await File(localPath).exists()) {
        final audioSource = AudioSource.file(
          localPath,
          tag: MediaItem(
            id: _currentSong!.id,
            title: _currentSong!.title,
            artist: _currentSong!.artist,
            album: _currentSong!.album,
            artUri: Uri.tryParse(_currentSong!.artworkUrl),
            duration: Duration(seconds: _currentSong!.durationSeconds),
          ),
        );

        if (_playRequestId != currentRequestId) return;

        await _player.setAudioSource(audioSource, preload: false);
        if (_playRequestId != currentRequestId) return;
        await _player.play();

        _consecutiveAutoSkips = 0;
        _retriedSongId = null;
        _status = PlayerLoadingStatus.playing;
        _isPlayingOffline = true;
        notifyListeners();

        _triggerPostPlaybackTasks(_currentSong!);
        return;
      }
    } catch (cacheErr) {
      print("Offline cache check notice: $cacheErr");
    }

    try {
      // 6. Fast-Track Stream Extraction (Using RAM/Disk Cache & In-flight Deduplication)
      List<String> candidateUrls = [];
      try {
        candidateUrls = await YoutubeAudioExtractor.getAudioStreamCandidateUrls(
          _currentSong!,
          quality: _audioQuality,
        ).timeout(const Duration(seconds: 15));
      } catch (_) {}

      if (_playRequestId != currentRequestId) return;

      // 7. Low-Latency Streaming Playback with Verified AudioSource & Failover
      String? activeStreamUrl = await _tryLoadStreamCandidates(
        _currentSong!,
        candidateUrls,
        currentRequestId,
      );

      if (_playRequestId != currentRequestId) return;

      // ⚡ 8. SELF-HEALING RETRY PADA LAGU YANG SAMA (Mencegah loncat Next-Next saat cache basi / ganti jaringan!)
      if (activeStreamUrl == null && _currentSong != null) {
        print("Self-healing retry for '${_currentSong!.title}': clearing stale cache & re-extracting fresh token...");
        YoutubeAudioExtractor.clearCache();
        YoutubeAudioExtractor.evict(_currentSong!.id);

        try {
          final freshUrls = await YoutubeAudioExtractor.getAudioStreamCandidateUrls(
            _currentSong!,
            quality: _audioQuality,
            forceRefresh: true,
          ).timeout(const Duration(seconds: 15));

          if (_playRequestId != currentRequestId) return;

          activeStreamUrl = await _tryLoadStreamCandidates(
            _currentSong!,
            freshUrls,
            currentRequestId,
          );
        } catch (retryErr) {
          print("Self-healing retry notice: $retryErr");
        }
      }

      if (_playRequestId != currentRequestId) return;

      if (activeStreamUrl == null) {
        if (_currentSong != null) {
          YoutubeAudioExtractor.evict(_currentSong!.id);
        }
        _status = PlayerLoadingStatus.error;
        _errorMessage = "Gagal memuat format audio untuk '${_currentSong!.title}'.";
        notifyListeners();
        if (_queue.length > 1 && _consecutiveAutoSkips < 3) {
          _consecutiveAutoSkips++;
          Future.delayed(const Duration(milliseconds: 500), () => next(isAuto: true));
        }
        return;
      }

      _consecutiveAutoSkips = 0;
      _retriedSongId = null;
      _status = PlayerLoadingStatus.playing;
      _isPlayingOffline = false;
      notifyListeners();
      _triggerPostPlaybackTasks(_currentSong!, streamUrl: activeStreamUrl);
    } catch (e) {
      if (_playRequestId != currentRequestId) return;
      print("Playback error: $e");
      _status = PlayerLoadingStatus.error;
      _errorMessage = "Gagal memutar audio. Periksa koneksi internet.";
      notifyListeners();
      if (_queue.length > 1 && _consecutiveAutoSkips < 3) {
        _consecutiveAutoSkips++;
        Future.delayed(const Duration(milliseconds: 500), () => next(isAuto: true));
      }
    }
  }

  /// Menjalankan tugas latar belakang secara bertahap setelah audio mulai diputar agar tidak merebut bandwidth awal
  void _triggerPostPlaybackTasks(Song song, {String? streamUrl}) {
    // 0. Jika ini sesi lanjutan setelah app dibuka ulang, lompat ke detik terakhir tersimpan
    final resumeAt = _pendingResumePosition;
    final resumeSongId = _pendingResumeSongId;
    _pendingResumePosition = null;
    _pendingResumeSongId = null;
    if (resumeAt != null && resumeSongId == song.id && resumeAt.inSeconds > 2) {
      Future.delayed(const Duration(milliseconds: 250), () {
        if (_currentSong?.id == song.id) {
          seek(resumeAt);
        }
      });
    }
    _persistPlaybackSession(force: true);

    // A. Pre-load URL stream lagu berikutnya segera (setelah 1.5 detik agar tombol Next langsung 0ms)
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (_currentSong?.id == song.id) {
        _preloadNextTrack();
        if (_currentIndex + 1 < _queue.length) {
          YoutubeAudioExtractor.preFetchBatch(_queue.sublist(_currentIndex + 1), quality: _audioQuality, limit: 3);
        }
      }
    });

    // B. Muat lirik cepat (0ms jika sudah di cache, atau 350ms agar tidak ganggu handshake audio awal)
    final cachedKey = song.youtubeId ?? song.id;
    if (_lyricsMemoryCache.containsKey(cachedKey)) {
      _loadLyricsAsync(song);
    } else {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (_currentSong?.id == song.id) {
          _loadLyricsAsync(song);
        }
      });
    }

    // C. Otomatis simpan ke cache lokal setelah audio stabil berputar (3.5 detik), tidak berebut bandwidth awal
    if (streamUrl != null) {
      Future.delayed(const Duration(milliseconds: 3500), () {
        if (_currentSong?.id == song.id) {
          AudioCacheService.instance.autoCacheStreamInBackground(song, streamUrl);
        }
      });
    }

    // D. Perluas antrean dengan lagu-lagu Automix Radio (era, genre & vibe matching)
    // Jika antrean pendek (seperti dari pencarian lagu), muat radio secepatnya (300ms) agar lagu berikutnya langsung siap
    final int radioDelayMs = _queue.length <= 1 ? 300 : 2500;
    Future.delayed(Duration(milliseconds: radioDelayMs), () {
      if (_currentSong?.id == song.id) {
        _checkAndExtendQueue();
      }
    });

    // E. ⚡ Early Pre-Caching di menit pertama (detik ke-15):
    // Download lagu berikutnya ke disk cache lokal saat audio sekarang sedang stabil berputar
    Future.delayed(const Duration(seconds: 15), () {
      if (_currentSong?.id == song.id) {
        _preCacheNextTrack();
      }
    });
  }

  /// 🎵 Memperluas antrean otomatis dengan lagu-lagu Automix Radio (Spotify-Style Era & Vibe Matching)
  Future<void> _checkAndExtendQueue() async {
    if (_isExtendingQueue || _currentSong == null) return;

    // Jika antrean tersisa 3 lagu atau kurang, otomatis tambahkan lagu-lagu radio yang selaras
    if (_queue.length - _currentIndex <= 3) {
      await _extendArtistRadioQueue(_currentSong!);
    }
  }

  Future<void> _extendArtistRadioQueue(Song anchorSong) async {
    if (_isExtendingQueue) {
      if (_extendingQueueCompleter != null) {
        await _extendingQueueCompleter!.future;
      }
      return;
    }
    _isExtendingQueue = true;
    _extendingQueueCompleter = Completer<void>();

    try {
      // Kumpulkan ID lagu & artis dari antrean saat ini + 25 riwayat terbaru agar Next selalu beda & segar
      final recentHistory = await _storageService.getRecent();
      final excludeIds = <String>{
        for (final s in _queue) s.id,
        for (final s in _queue)
          if (s.youtubeId != null) s.youtubeId!,
        for (final s in recentHistory.take(25)) s.id,
        for (final s in recentHistory.take(25))
          if (s.youtubeId != null) s.youtubeId!,
      };
      final excludeArtists = <String>{
        for (final s in _queue.reversed.take(8)) s.artist,
        for (final s in recentHistory.take(8)) s.artist,
      };

      final radioTracks = await _musicService.getAutomixRadioSongs(
        anchorSong,
        limit: 20,
        excludeIds: excludeIds,
        excludeArtists: excludeArtists,
      );

      if (radioTracks.isNotEmpty) {
        final existingIds = _queue.map((s) => s.id).toSet();
        final existingCores = _queue
            .map((s) => MusicService.normalizeCoreTitle(s.title, s.artist))
            .where((c) => c.isNotEmpty)
            .toSet();
        final List<Song> toAdd = [];

        for (final s in radioTracks) {
          if (existingIds.contains(s.id)) continue;
          if (MusicService.isSameOrCoverSong(anchorSong, s)) continue;
          if (_queue.any((q) => MusicService.isSameOrCoverSong(q, s))) continue;

          final sCore = MusicService.normalizeCoreTitle(s.title, s.artist);
          if (sCore.isNotEmpty && existingCores.contains(sCore)) continue;

          existingIds.add(s.id);
          if (sCore.isNotEmpty) existingCores.add(sCore);
          toAdd.add(s);
        }

        if (toAdd.isNotEmpty) {
          // Jika mode shuffle aktif, acak urutan lagu yang baru ditambahkan
          if (_isShuffle) {
            toAdd.shuffle();
          }
          _queue.addAll(toAdd);
          notifyListeners();
          _persistPlaybackSession(force: true);

          // Segera pre-cache batch 3 lagu berikutnya begitu antrean automix terisi
          if (_currentIndex + 1 < _queue.length) {
            final nextTracks = _queue.sublist(_currentIndex + 1);
            YoutubeAudioExtractor.preFetchBatch(nextTracks, quality: _audioQuality, limit: 3);
            _preCacheNextTrack();
          }
        }
      }
    } catch (e) {
      print("Automix radio extend notice: $e");
    } finally {
      _isExtendingQueue = false;
      if (_extendingQueueCompleter != null && !_extendingQueueCompleter!.isCompleted) {
        _extendingQueueCompleter!.complete();
      }
      _extendingQueueCompleter = null;
    }
  }

  /// Pre-fetch URL stream & background cache lagu berikutnya agar transisi antar lagu 0ms (tanpa jeda)
  void _preloadNextTrack() {
    if (_queue.isEmpty) return;
    int nextIndex = (_currentIndex + 1) % _queue.length;
    if (_isShuffle && _queue.length > 1) {
      final available = List.generate(_queue.length, (i) => i)..remove(_currentIndex);
      if (available.isNotEmpty) {
        nextIndex = available.first;
      }
    }
    final nextSong = _queue[nextIndex];
    if (_lastPreloadedSongId == nextSong.id) return;
    _lastPreloadedSongId = nextSong.id;

    YoutubeAudioExtractor.preFetchStreamUrl(nextSong, quality: _audioQuality);
    _preCacheNextTrack();

    // Cek juga apakah antrean perlu diperpanjang
    if (_queue.length - _currentIndex <= 3) {
      _checkAndExtendQueue();
    }
  }

  bool _isPreCachingNextTrack = false;

  /// ⚡ Pre-cache lagu berikutnya ke storage lokal di menit pertama
  void _preCacheNextTrack() {
    if (_isPreCachingNextTrack || _queue.isEmpty) return;

    int nextIndex = (_currentIndex + 1) % _queue.length;
    if (_isShuffle && _queue.length > 1) {
      final available = List.generate(_queue.length, (i) => i)..remove(_currentIndex);
      if (available.isNotEmpty) {
        nextIndex = available.first;
      }
    }

    if (nextIndex == _currentIndex || nextIndex >= _queue.length) return;
    final nextSong = _queue[nextIndex];

    _isPreCachingNextTrack = true;
    Future.microtask(() async {
      try {
        final existing = await AudioCacheService.instance.getLocalAudioPath(nextSong);
        if (existing == null) {
          YoutubeAudioExtractor.preFetchStreamUrl(nextSong, quality: _audioQuality);
          await AudioCacheService.instance.downloadAndSaveSong(nextSong);
        }
      } catch (e) {
        print("Pre-cache next track notice: $e");
      } finally {
        _isPreCachingNextTrack = false;
      }
    });
  }

  void _recordRecentSong(Song song) async {
    try {
      final recent = await _storageService.getRecent();
      recent.removeWhere((s) => s.id == song.id);
      recent.insert(0, song);
      if (recent.length > 50) recent.removeLast();
      await _storageService.saveRecent(recent);
    } catch (_) {}
  }

  /// Pastikan lirik dimuat saat user membuka panel Lirik (termasuk sesi restored atau retry)
  void ensureLyricsLoaded() {
    final song = _currentSong;
    if (song == null) return;
    if (_isLoadingLyrics) return;
    if (_parsedLyrics.isNotEmpty || (_plainLyrics != null && _plainLyrics!.trim().isNotEmpty)) {
      return;
    }
    _loadLyricsAsync(song);
  }

  /// Muat ulang lirik secara manual (tombol "Cari Ulang Lirik")
  Future<void> reloadLyrics({bool forceRefresh = true}) async {
    final song = _currentSong;
    if (song == null) return;
    await _loadLyricsAsync(song, forceRefresh: forceRefresh);
  }

  void _applyLyricsText(String lyrics) {
    _currentLyrics = lyrics;
    if (lyrics.contains('[') && lyrics.contains(']')) {
      _parsedLyrics = LyricLine.parseLrc(lyrics);
      if (_parsedLyrics.isEmpty) {
        _plainLyrics = lyrics;
      } else {
        _plainLyrics = null;
      }
    } else {
      _parsedLyrics = [];
      _plainLyrics = lyrics;
    }
  }

  Future<void> _loadLyricsAsync(Song song, {bool forceRefresh = false}) async {
    final int reqId = ++_lyricsRequestId;
    final String videoId = song.youtubeId ??
        (song.id.startsWith('yt_') ? song.id.substring(3) : song.id);
    final String cacheKey = videoId.isNotEmpty ? videoId : song.id;

    if (!forceRefresh) {
      // 1. Instant RAM Cache (0ms)
      final memHit = _lyricsMemoryCache[cacheKey];
      if (memHit != null && memHit.trim().isNotEmpty) {
        if (_lyricsRequestId != reqId || _currentSong?.id != song.id) return;
        _applyLyricsText(memHit);
        _isLoadingLyrics = false;
        notifyListeners();
        return;
      }
    } else {
      _lyricsMemoryCache.remove(cacheKey);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('yt_lyrics_cache_$cacheKey');
      } catch (_) {}
    }

    _isLoadingLyrics = true;
    _parsedLyrics = [];
    _plainLyrics = null;
    notifyListeners();

    try {
      // 2. Persistent Disk Cache (< 5ms, juga bisa tampil saat offline!)
      if (!forceRefresh) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final diskHit = prefs.getString('yt_lyrics_cache_$cacheKey');
          if (diskHit != null && diskHit.trim().isNotEmpty) {
            if (_lyricsRequestId != reqId || _currentSong?.id != song.id) return;
            _lyricsMemoryCache[cacheKey] = diskHit;
            _applyLyricsText(diskHit);
            _isLoadingLyrics = false;
            notifyListeners();
            return;
          }
        } catch (_) {}
      }

      // 3. Parallel Multi-Source Fetch (LRCLIB Smart + YTM Official videoId + Fallbacks)
      final effectiveDuration = _duration.inSeconds > 0 ? _duration.inSeconds : song.durationSeconds;
      final lyrics = await _musicService.getSongLyrics(
        song.title,
        song.artist,
        durationSeconds: effectiveDuration,
        videoId: videoId,
      );

      if (_lyricsRequestId != reqId || _currentSong?.id != song.id) return;

      if (lyrics != null && lyrics.trim().isNotEmpty) {
        _lyricsMemoryCache[cacheKey] = lyrics;
        _applyLyricsText(lyrics);
        SharedPreferences.getInstance().then((prefs) {
          prefs.setString('yt_lyrics_cache_$cacheKey', lyrics);
        }).catchError((_) {});
      }
    } catch (_) {}

    if (_lyricsRequestId != reqId || _currentSong?.id != song.id) return;
    _isLoadingLyrics = false;
    notifyListeners();
  }

  Future<void> pause() async {
    await _player.pause();
    _status = PlayerLoadingStatus.paused;
    _persistPlaybackSession(force: true);
    notifyListeners();
  }

  Future<void> resume() async {
    if (_hasPendingRestoredSession &&
        _currentSong != null &&
        _player.processingState == ProcessingState.idle) {
      final songToResume = _currentSong!;
      final savedQueue = List<Song>.from(_queue);
      final savedIdx = _currentIndex < 0 ? 0 : _currentIndex;
      await playSong(songToResume, newQueue: savedQueue, index: savedIdx);
      return;
    }
    await _player.play();
    _status = PlayerLoadingStatus.playing;
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    // 🛡️ Click Guard: Jangan interupsi jika pemutar sedang memuat audio baru
    if (_status == PlayerLoadingStatus.loading) {
      return;
    }

    if (_player.playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> stop() async {
    await _player.stop();
    _status = PlayerLoadingStatus.idle;
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    if (_hasPendingRestoredSession && _player.processingState == ProcessingState.idle) {
      _position = position;
      positionNotifier.value = position;
      _pendingResumePosition = position;
      _persistPlaybackSession(force: true);
      return;
    }
    await _player.seek(position);
    _position = position;
    positionNotifier.value = position;
    _persistPlaybackSession(force: true);
  }

  Future<void> next({bool isAuto = false}) async {
    if (_queue.isEmpty) return;

    if (_isShuffle) {
      if (_queue.length > 1) {
        final availableIndices = List.generate(_queue.length, (i) => i)..remove(_currentIndex);
        availableIndices.shuffle();
        _currentIndex = availableIndices.first;
      }
    } else {
      _currentIndex = _currentIndex + 1;
      if (_currentIndex >= _queue.length) {
        if (_repeatMode == MusicRepeatMode.all) {
          _currentIndex = 0;
        } else {
          // Endless Radio: Ambil lebih banyak lagu automix jika sudah di ujung antrean!
          await _extendArtistRadioQueue(_currentSong ?? _queue.last);
          if (_currentIndex >= _queue.length) {
            _currentIndex = 0;
          }
        }
      }
    }

    _currentSong = _queue[_currentIndex];
    _status = PlayerLoadingStatus.loading;
    _position = Duration.zero;
    positionNotifier.value = Duration.zero;
    _duration = Duration(seconds: _currentSong!.durationSeconds);
    notifyListeners();

    if (isAuto) {
      await playSong(_queue[_currentIndex], isAutoTransition: true);
    } else {
      // ⚡ Rapid-Skip Debounce: Respon UI 0ms, namun tunda pemanggilan network 220ms
      // agar skip berkali-kali tidak membebani koneksi seluler
      _skipDebounceTimer?.cancel();
      _skipDebounceTimer = Timer(const Duration(milliseconds: 220), () {
        playSong(_queue[_currentIndex]);
      });
    }
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_isShuffle) {
      _currentIndex = (DateTime.now().millisecondsSinceEpoch) % _queue.length;
    } else {
      _currentIndex = (_currentIndex - 1 + _queue.length) % _queue.length;
    }

    _currentSong = _queue[_currentIndex];
    _status = PlayerLoadingStatus.loading;
    _position = Duration.zero;
    positionNotifier.value = Duration.zero;
    _duration = Duration(seconds: _currentSong!.durationSeconds);
    notifyListeners();

    _skipDebounceTimer?.cancel();
    _skipDebounceTimer = Timer(const Duration(milliseconds: 220), () {
      playSong(_queue[_currentIndex]);
    });
  }

  /// 🎤 Smart Hybrid Karaoke Mode: Beralih mulus antara Vokal Asli & Instrumen Minus-One tanpa mengulang posisi lagu
  Future<bool> toggleKaraokeMode() async {
    if (_currentSong == null) return false;

    // Jika sedang dalam mode karaoke, kembalikan ke vokal lagu asli
    if (_isKaraokeMode) {
      return await _revertToOriginalSong();
    }

    _isSearchingKaraoke = true;
    _karaokeError = null;
    notifyListeners();

    try {
      final baseSong = _originalSongBeforeKaraoke ?? _currentSong!;
      Song? targetKaraoke = _karaokeSong;

      // Cari trek karaoke YouTube jika belum tersimpan
      if (targetKaraoke == null || targetKaraoke.id == baseSong.id) {
        targetKaraoke = await _musicService.findKaraokeTrack(baseSong);
      }

      if (targetKaraoke == null) {
        _isSearchingKaraoke = false;
        _karaokeError = "Instrumen karaoke minus-one tidak ditemukan untuk lagu ini.";
        notifyListeners();
        return false;
      }

      _karaokeSong = targetKaraoke;
      _originalSongBeforeKaraoke = baseSong;

      // Ambil stream URLs untuk instrumen karaoke
      final streamUrls = await YoutubeAudioExtractor.getAudioStreamCandidateUrls(
        targetKaraoke,
        quality: _audioQuality,
      ).timeout(const Duration(seconds: 9));

      if (streamUrls.isEmpty) {
        _isSearchingKaraoke = false;
        _karaokeError = "Gagal memuat stream audio instrumen.";
        notifyListeners();
        return false;
      }

      final currentPos = _player.position;
      final wasPlaying = _player.playing;

      bool sourceSet = false;
      final kHeaders = YoutubeAudioExtractor.getStreamHeaders(targetKaraoke.youtubeId ?? targetKaraoke.id);
      for (final url in streamUrls) {
        try {
          final uri = Uri.parse(url);
          final needsH = !baseSong.isLive && uri.host.endsWith('googlevideo.com');
          final audioSource = AudioSource.uri(
            uri,
            headers: needsH ? kHeaders : null,
            tag: MediaItem(
              id: baseSong.id,
              title: "${baseSong.title} (Karaoke)",
              artist: baseSong.artist,
              album: "Minus-One Instrumental",
              artUri: Uri.tryParse(baseSong.artworkUrl),
              duration: Duration(seconds: baseSong.durationSeconds),
            ),
          );

          await _player.setAudioSource(audioSource, initialPosition: currentPos);
          if (wasPlaying) {
            await _player.play();
          }
          sourceSet = true;
          break;
        } catch (e) {
          print("Karaoke audio source switch notice: $e");
          continue;
        }
      }

      if (!sourceSet) {
        _isSearchingKaraoke = false;
        _karaokeError = "Gagal memutar audio instrumen karaoke.";
        notifyListeners();
        return false;
      }

      _isKaraokeMode = true;
      _isSearchingKaraoke = false;
      notifyListeners();
      return true;
    } catch (e) {
      print("Karaoke toggle notice: $e");
      _isSearchingKaraoke = false;
      _karaokeError = "Gagal mengaktifkan mode karaoke.";
      notifyListeners();
      return false;
    }
  }

  /// Mengembalikan audio ke trek vokal asli pada detik yang sama
  Future<bool> _revertToOriginalSong() async {
    final baseSong = _originalSongBeforeKaraoke ?? _currentSong;
    if (baseSong == null) {
      _isKaraokeMode = false;
      notifyListeners();
      return true;
    }

    _isSearchingKaraoke = true;
    notifyListeners();

    try {
      final currentPos = _player.position;
      final wasPlaying = _player.playing;

      // 1. Cek dulu apakah lagu asli ada di cache offline
      bool sourceLoaded = false;
      final localPath = await AudioCacheService.instance.getLocalAudioPath(baseSong);
      if (localPath != null && await File(localPath).exists()) {
        try {
          final audioSource = AudioSource.file(
            localPath,
            tag: MediaItem(
              id: baseSong.id,
              title: baseSong.title,
              artist: baseSong.artist,
              album: baseSong.album,
              artUri: Uri.tryParse(baseSong.artworkUrl),
              duration: Duration(seconds: baseSong.durationSeconds),
            ),
          );
          await _player.setAudioSource(audioSource, initialPosition: currentPos);
          if (wasPlaying) await _player.play();
          sourceLoaded = true;
        } catch (_) {}
      }

      // 2. Jika bukan offline atau gagal, stream audio vokal asli
      if (!sourceLoaded) {
        final urls = await YoutubeAudioExtractor.getAudioStreamCandidateUrls(baseSong, quality: _audioQuality);
        final origHeaders = YoutubeAudioExtractor.getStreamHeaders(baseSong.youtubeId ?? baseSong.id);
        for (final url in urls) {
          try {
            final uri = Uri.parse(url);
            final needsH = !baseSong.isLive && uri.host.endsWith('googlevideo.com');
            final audioSource = AudioSource.uri(
              uri,
              headers: needsH ? origHeaders : null,
              tag: MediaItem(
                id: baseSong.id,
                title: baseSong.title,
                artist: baseSong.artist,
                album: baseSong.album,
                artUri: Uri.tryParse(baseSong.artworkUrl),
                duration: Duration(seconds: baseSong.durationSeconds),
              ),
            );
            await _player.setAudioSource(audioSource, initialPosition: currentPos);
            if (wasPlaying) await _player.play();
            sourceLoaded = true;
            break;
          } catch (_) {
            continue;
          }
        }
      }

      _isKaraokeMode = false;
      _isSearchingKaraoke = false;
      notifyListeners();
      return true;
    } catch (e) {
      print("Revert to original song notice: $e");
      _isKaraokeMode = false;
      _isSearchingKaraoke = false;
      notifyListeners();
      return false;
    }
  }

  // ── Audio Effects & System Equalizer Controls ────────────────────────────────

  Future<bool> openSystemEqualizer() async {
    try {
      final sessionId = _player.androidAudioSessionId ?? 0;
      final result = await _equalizerChannel.invokeMethod<bool>('openEqualizer', {'sessionId': sessionId});
      return result ?? false;
    } catch (e) {
      print("openSystemEqualizer notice: $e");
      return false;
    }
  }

  Future<void> setPlaybackSpeed(double speed) async {
    _playbackSpeed = speed;
    try {
      await _player.setSpeed(speed);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('maoneart_playback_speed', speed);
    } catch (e) {
      print("Playback speed notice: $e");
    }
    notifyListeners();
  }

  Future<void> setVolume(double vol) async {
    _volume = vol.clamp(0.0, 1.0);
    try {
      await _player.setVolume(_volume);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('maoneart_player_volume', _volume);
    } catch (e) {
      print("Volume control notice: $e");
    }
    notifyListeners();
  }

  Future<void> resetAudioEffects() async {
    await setPlaybackSpeed(1.0);
    await setVolume(1.0);
  }

  // Compatibility alias
  Future<void> resetEqualizer() async => resetAudioEffects();

  Future<void> _loadAudioPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final speed = prefs.getDouble('maoneart_playback_speed') ?? 1.0;
      final vol = prefs.getDouble('maoneart_player_volume') ?? 1.0;

      _playbackSpeed = speed;
      _volume = vol;

      if (_player.playing || speed != 1.0) {
        await _player.setSpeed(speed);
      }
      if (vol != 1.0) {
        await _player.setVolume(vol);
      }
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _skipDebounceTimer?.cancel();
    positionNotifier.dispose();
    _fallbackPlayer?.dispose();
    super.dispose();
  }
}

final playerProvider = ChangeNotifierProvider<PlayerStateNotifier>((ref) {
  return PlayerStateNotifier();
});

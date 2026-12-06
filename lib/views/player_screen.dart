import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import '../models/artist.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../services/music_recap_service.dart';
import '../services/music_service.dart';
import '../services/youtube_video_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/seek_bar.dart';
import '../widgets/app_artwork.dart';
import '../widgets/playlist_picker_modal.dart';
import '../widgets/synced_lyrics_view.dart';
import '../widgets/equalizer_modal.dart';
import '../widgets/neon_visualizer.dart';
import 'album_detail_screen.dart';
import 'artist_profile_screen.dart';
import 'share_lyrics_screen.dart';
import 'single_detail_screen.dart';

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  static const MethodChannel _wakelockChannel = MethodChannel('com.maoneart.music/wakelock');
  bool _showLyrics = false;
  bool _showQueue = false;
  bool _showVisualizer = false;
  bool _lastKeepScreenOn = false;

  void _syncKaraokeWakelock(bool enable) {
    if (_lastKeepScreenOn == enable) return;
    _lastKeepScreenOn = enable;
    try {
      _wakelockChannel.invokeMethod('setKeepScreenOn', {'enable': enable});
    } catch (_) {}
  }

  bool _isNavigatingMeta = false;
  bool _showVideoMode = false;
  bool _isLoadingVideoMode = false;
  String? _videoModeError;
  String? _videoSongId;
  mk.Player? _mkPlayer;
  VideoController? _mkController;

  Future<void> _switchToVideoMode(Song song, PlayerStateNotifier playerState) async {
    if (_showVideoMode && _videoSongId == song.id) return;
    final startPos = playerState.position;
    if (playerState.isPlaying) {
      await ref.read(playerProvider).pause();
    }

    _disposeInPlayerVideo();
    setState(() {
      _showVideoMode = true;
      _isLoadingVideoMode = true;
      _videoModeError = null;
      _videoSongId = song.id;
      _showLyrics = false;
      _showQueue = false;
      _showVisualizer = false;
    });

    try {
      final candidateIds = <String>[];
      final directVid = (song.youtubeId ?? '').trim();
      if (directVid.isNotEmpty) candidateIds.add(directVid);

      final searchQuery = '${MusicService.formatSongTitle(song.title)} ${_extractRealArtistName(song)} official video';
      try {
        final found = await YoutubeVideoService.instance.searchVideos(searchQuery, limit: 3);
        for (final f in found) {
          if (f.id.isNotEmpty && !candidateIds.contains(f.id)) {
            candidateIds.add(f.id);
          }
        }
      } catch (_) {}

      if (candidateIds.isEmpty) throw Exception('Video tidak ditemukan');

      mk.Player? workingPlayer;
      VideoController? workingCtrl;

      for (final vid in candidateIds) {
        if (!mounted || !_showVideoMode || _videoSongId != song.id) return;
        final bundle = await YoutubeVideoService.instance.resolveStreamBundle(vid);
        if (bundle == null || bundle.options.isEmpty) continue;

        for (final opt in bundle.options) {
          if (!mounted || !_showVideoMode || _videoSongId != song.id) return;
          final p = mk.Player(
            configuration: const mk.PlayerConfiguration(
              title: 'MaoneArt Video Mode',
              bufferSize: 16 * 1024 * 1024,
            ),
          );
          final ctrl = VideoController(p);
          final errCompleter = Completer<Object>();
          final sub = p.stream.error.listen((err) {
            if (err.isNotEmpty && !errCompleter.isCompleted) {
              errCompleter.complete(Exception(err));
            }
          });

          try {
            await p.open(
              mk.Media(opt.url.toString(), httpHeaders: opt.headers ?? bundle.headers),
              play: false,
            );
            final optAudio = opt.audioUrl ?? bundle.audioUrl;
            if (!opt.isMuxed && optAudio != null) {
              await p.setAudioTrack(mk.AudioTrack.uri(optAudio.toString()));
            }
            await p.play();
            await Future.any([
              p.stream.duration.firstWhere((d) => d > Duration.zero),
              errCompleter.future.then((e) => throw e),
            ]).timeout(const Duration(seconds: 8));

            if (startPos > Duration.zero) {
              await p.seek(startPos);
            }
            sub.cancel();
            workingPlayer = p;
            workingCtrl = ctrl;
            break;
          } catch (_) {
            sub.cancel();
            p.dispose();
          }
        }
        if (workingPlayer != null) break;
      }

      if (workingPlayer == null || workingCtrl == null) {
        throw Exception('Gagal memuat video');
      }

      _syncKaraokeWakelock(true);
      if (!mounted || !_showVideoMode || _videoSongId != song.id) {
        workingPlayer.dispose();
        return;
      }
      setState(() {
        _mkPlayer = workingPlayer;
        _mkController = workingCtrl;
        _isLoadingVideoMode = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingVideoMode = false;
          _videoModeError = 'Video belum tersedia untuk lagu ini.';
        });
      }
    }
  }

  Future<void> _exitVideoMode({bool resumeAudio = true}) async {
    final videoPos = _mkPlayer?.state.position ?? Duration.zero;
    _disposeInPlayerVideo();
    if (mounted) {
      setState(() {
        _showVideoMode = false;
        _isLoadingVideoMode = false;
        _videoModeError = null;
      });
    }
    if (resumeAudio) {
      final p = ref.read(playerProvider);
      if (videoPos > Duration.zero) {
        await p.seek(videoPos);
      }
      if (!p.isPlaying) {
        p.togglePlayPause();
      }
    }
  }

  void _disposeInPlayerVideo() {
    final old = _mkPlayer;
    _mkPlayer = null;
    _mkController = null;
    _videoSongId = null;
    old?.dispose();
  }

  String _extractRealArtistName(Song song) {
    final cleanTitle = MusicService.formatSongTitle(song.title);
    final dashParts = cleanTitle.split(RegExp(r'\s+[-–|]\s+'));
    if (dashParts.length >= 2 && dashParts.first.trim().isNotEmpty) {
      return dashParts.first.trim();
    }
    return song.artist.replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '').trim();
  }

  Future<void> _openSongAlbumSearch(Song song) async {
    if (_isNavigatingMeta) return;
    setState(() => _isNavigatingMeta = true);
    try {
      final ms = MusicService();
      final albumName = song.album.trim();
      final hasValidAlbum = albumName.isNotEmpty &&
          !albumName.toLowerCase().contains('youtube') &&
          !albumName.toLowerCase().contains('minus-one') &&
          !albumName.toLowerCase().contains('single');

      if (hasValidAlbum) {
        final artistName = _extractRealArtistName(song);
        final albums = await ms.searchAlbums('$albumName $artistName', limit: 3)
            .timeout(const Duration(seconds: 4));
        if (!mounted) return;
        if (albums.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => AlbumDetailScreen(album: albums.first)),
          );
          return;
        }
      }

      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SingleDetailScreen(song: song)),
      );
    } catch (_) {
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SingleDetailScreen(song: song)),
        );
      }
    } finally {
      if (mounted) setState(() => _isNavigatingMeta = false);
    }
  }

  Future<void> _openArtistSearch(Song song) async {
    if (_isNavigatingMeta) return;
    setState(() => _isNavigatingMeta = true);
    try {
      final artistName = _extractRealArtistName(song);
      if (artistName.isEmpty) return;
      final found = await MusicService()
          .searchArtists(artistName)
          .timeout(const Duration(seconds: 4));
      if (!mounted) return;
      final artist = found.isNotEmpty
          ? found.first
          : Artist(id: artistName, name: artistName, avatarUrl: song.artworkUrl);
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ArtistProfileScreen(artist: artist)),
      );
    } catch (_) {
      final artistName = _extractRealArtistName(song);
      if (mounted && artistName.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ArtistProfileScreen(
              artist: Artist(id: artistName, name: artistName, avatarUrl: song.artworkUrl),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isNavigatingMeta = false);
    }
  }

  @override
  void dispose() {
    _disposeInPlayerVideo();
    _syncKaraokeWakelock(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    _syncKaraokeWakelock(playerState.isKaraokeMode || _showVideoMode);
    final song = playerState.currentSong;
    if (song != null) {
      MusicRecapService.instance.recordPlay(song);
    }
    if (song != null && _showVideoMode && _videoSongId != null && _videoSongId != song.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _showVideoMode) _switchToVideoMode(song, playerState);
      });
    }

    if (song == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text("Tidak ada lagu yang sedang diputar")),
      );
    }

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        toolbarHeight: isLandscape ? 44.0 : kToolbarHeight,
        leading: IconButton(
          icon: Icon(Icons.keyboard_arrow_down, size: isLandscape ? 28 : 32, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: isLandscape
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "SEDANG DIPUTAR",
                    style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.bold),
                  ),
                  if (playerState.isPlayingOffline) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: MaoneArtTheme.spotifyGreen.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: MaoneArtTheme.spotifyGreenBright.withOpacity(0.5), width: 0.8),
                      ),
                      child: const Text(
                        "⚡ OFFLINE",
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: MaoneArtTheme.spotifyGreenBright),
                      ),
                    ),
                  ],
                  if (playerState.isKaraokeMode) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: MaoneArtTheme.spotifyGreen.withOpacity(0.25),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: MaoneArtTheme.spotifyGreenBright.withOpacity(0.6), width: 0.8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.mic, size: 9, color: MaoneArtTheme.spotifyGreenBright),
                          SizedBox(width: 2),
                          Text(
                            "KARAOKE ON",
                            style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: MaoneArtTheme.spotifyGreenBright),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        playerState.isKaraokeMode ? Icons.mic_rounded : Icons.podcasts_rounded,
                        size: 17,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        playerState.isKaraokeMode
                            ? "Karaoke"
                            : playerState.isPlayingOffline
                                ? "Offline"
                                : "Live Stream",
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: playerState.isPlayingOffline
                              ? MaoneArtTheme.spotifyGreen
                              : const Color(0xFFFA243C),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          playerState.isKaraokeMode
                              ? "● ON"
                              : playerState.isPlayingOffline
                                  ? "● 0s"
                                  : "● LIVE",
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
        actions: isLandscape
            ? [
                IconButton(
                  icon: Icon(
                    Icons.graphic_eq_rounded,
                    color: _showVisualizer ? MaoneArtTheme.primaryCyan : Colors.white70,
                    size: 22,
                  ),
                  tooltip: "Neon Visualizer",
                  onPressed: () {
                    setState(() {
                      _showVisualizer = !_showVisualizer;
                      _showLyrics = false;
                      _showQueue = false;
                    });
                  },
                ),
                IconButton(
                  icon: Icon(
                    Icons.tune_rounded,
                    color: playerState.isEqualizerEnabled ? MaoneArtTheme.primaryCyan : Colors.white70,
                    size: 22,
                  ),
                  tooltip: "Equalizer & Efek Suara",
                  onPressed: () => showEqualizerModal(context),
                ),
                IconButton(
                  icon: Icon(
                    Icons.lyrics_outlined,
                    color: _showLyrics ? MaoneArtTheme.primaryCyan : Colors.white70,
                    size: 22,
                  ),
                  tooltip: "Lirik",
                  onPressed: () {
                    setState(() {
                      _showLyrics = !_showLyrics;
                      _showQueue = false;
                      _showVisualizer = false;
                    });
                  },
                ),
                IconButton(
                  icon: Icon(
                    Icons.queue_music,
                    color: _showQueue ? MaoneArtTheme.primaryCyan : Colors.white70,
                    size: 22,
                  ),
                  tooltip: "Antrean",
                  onPressed: () {
                    setState(() {
                      _showQueue = !_showQueue;
                      _showLyrics = false;
                      _showVisualizer = false;
                    });
                  },
                ),
              ]
            : [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: () => _showPlayerMoreSheet(context, playerState, song),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.14),
                      ),
                      child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ),
              ],
      ),
      body: Stack(
        children: [
          // Ambient Artwork Blur Background
          Positioned.fill(
            child: song.artworkUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: song.artworkUrl,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) => Container(color: Colors.black),
                  )
                : Container(color: Colors.black),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
              child: Container(
                color: Colors.black.withOpacity(0.68),
              ),
            ),
          ),

          // Main Player Content
          SafeArea(
            child: isLandscape
                ? _buildLandscapeContent(context, playerState, song)
                : _buildPortraitContent(context, playerState, song),
          ),
        ],
      ),
    );
  }

  // --- PORTRAIT CONTENT ---
  Widget _buildPortraitContent(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 12.0),
      child: Column(
        children: [
          if (!_showLyrics && !_showQueue && !_showVisualizer)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (_showVideoMode) _exitVideoMode(resumeAudio: true);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: !_showVideoMode ? Colors.white.withOpacity(0.24) : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          "Lagu",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: !_showVideoMode ? FontWeight.w700 : FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _switchToVideoMode(song, playerState),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: _showVideoMode ? Colors.white.withOpacity(0.24) : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          "Video",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _showVideoMode ? FontWeight.w700 : FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: _showVisualizer
                ? _buildVisualizerView(context, playerState, song)
                : _showLyrics
                    ? _buildLyricsView(playerState)
                    : _showQueue
                        ? _buildQueueView(playerState)
                        : _showVideoMode
                            ? _buildInPlayerVideoView(context)
                            : _buildMainArtwork(context, song),
          ),

          const SizedBox(height: 16),

          // Player.png Style Left-Aligned Title, Artist & 2 Clean Round Action Pills
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () => _openSongAlbumSearch(song),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: Colors.white.withOpacity(0.55),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    GestureDetector(
                      onTap: () => _openArtistSearch(song),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w400,
                                color: Colors.white.withOpacity(0.76),
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 15,
                            color: Colors.white.withOpacity(0.50),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Star / Favorite round pill
              GestureDetector(
                onTap: () => ref.read(libraryProvider).toggleFavorite(song),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.14),
                  ),
                  child: Icon(
                    ref.watch(libraryProvider).isFavorite(song)
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: ref.watch(libraryProvider).isFavorite(song)
                        ? const Color(0xFFFA243C)
                        : Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // More options round pill
              GestureDetector(
                onTap: () => _showPlayerMoreSheet(context, playerState, song),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.14),
                  ),
                  child: const Icon(Icons.more_horiz_rounded, color: Colors.white, size: 20),
                ),
              ),
              if (playerState.errorMessage != null) _buildRetryButton(song),
            ],
          ),

          const SizedBox(height: 16),

          // Seek Bar
          SeekBar(
            position: playerState.position,
            duration: playerState.duration,
            onChanged: (newPos) {
              ref.read(playerProvider).seek(newPos);
            },
          ),

          const SizedBox(height: 10),

          // Audio Controls persis Player.png
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                icon: Icon(
                  Icons.shuffle_rounded,
                  color: playerState.isShuffle ? const Color(0xFFFA243C) : Colors.white70,
                  size: 24,
                ),
                tooltip: "Acak",
                onPressed: () => ref.read(playerProvider).toggleShuffle(),
              ),
              IconButton(
                icon: const Icon(Icons.fast_rewind_rounded, size: 38, color: Colors.white),
                tooltip: "Sebelumnya",
                onPressed: () => ref.read(playerProvider).previous(),
              ),

              _AnimatedPlayButton(
                size: 68,
                isLoading: playerState.isLoading,
                isPlaying: playerState.isPlaying,
                onTap: () => ref.read(playerProvider).togglePlayPause(),
              ),

              IconButton(
                icon: const Icon(Icons.fast_forward_rounded, size: 38, color: Colors.white),
                tooltip: "Berikutnya",
                onPressed: () => ref.read(playerProvider).next(),
              ),
              IconButton(
                icon: Icon(
                  playerState.repeatMode == MusicRepeatMode.one
                      ? Icons.repeat_one_rounded
                      : Icons.repeat_rounded,
                  color: playerState.repeatMode != MusicRepeatMode.off
                      ? const Color(0xFFFA243C)
                      : Colors.white70,
                  size: 24,
                ),
                tooltip: "Ulangi",
                onPressed: () => ref.read(playerProvider).toggleRepeatMode(),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Bottom 3 Utility Icons persis Player.png: Equalizer/Output | Lyrics | Queue
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: Icon(
                  Icons.podcasts_rounded,
                  color: playerState.isEqualizerEnabled ? const Color(0xFFFA243C) : Colors.white70,
                  size: 22,
                ),
                tooltip: "Equalizer & Output Audio",
                onPressed: () => showEqualizerModal(context),
              ),
              IconButton(
                icon: Icon(
                  Icons.lyrics_outlined,
                  color: _showLyrics ? const Color(0xFFFA243C) : Colors.white70,
                  size: 22,
                ),
                tooltip: "Lirik Sinkron",
                onPressed: () {
                  setState(() {
                    _showLyrics = !_showLyrics;
                    _showQueue = false;
                    _showVisualizer = false;
                  });
                },
              ),
              IconButton(
                icon: Icon(
                  Icons.format_list_bulleted_rounded,
                  color: _showQueue ? const Color(0xFFFA243C) : Colors.white70,
                  size: 22,
                ),
                tooltip: "Antrean Lagu",
                onPressed: () {
                  setState(() {
                    _showQueue = !_showQueue;
                    _showLyrics = false;
                    _showVisualizer = false;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  // --- LANDSCAPE CONTENT (SIDE-BY-SIDE) ---
  Widget _buildLandscapeContent(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left Column
          Expanded(
            flex: 5,
            child: _showLyrics || _showQueue || _showVisualizer
                ? _buildLandscapeMiniControls(context, playerState, song)
                : _buildLandscapeMainArtwork(context, song),
          ),
          const SizedBox(width: 16),
          // Right Column
          Expanded(
            flex: 6,
            child: _showVisualizer
                ? _buildVisualizerView(context, playerState, song)
                : _showLyrics
                    ? _buildLyricsView(playerState)
                    : _showQueue
                        ? _buildQueueView(playerState)
                        : _buildLandscapeControlsPanel(context, playerState, song),
          ),
        ],
      ),
    );
  }

  // Landscape Right Side Controls Panel
  Widget _buildLandscapeControlsPanel(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    return GlassContainer(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Song Title, Artist & Action Icons
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${song.artist} • ${song.album}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              _buildOfflineDownloadButton(song),
              _buildStarPlaylistButton(song),
              _buildFavoriteButton(song),
              if (playerState.errorMessage != null) _buildRetryButton(song),
            ],
          ),

          // Seek Bar
          SeekBar(
            position: playerState.position,
            duration: playerState.duration,
            onChanged: (newPos) {
              ref.read(playerProvider).seek(newPos);
            },
          ),

          // Audio Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playerState.isShuffle
                      ? MaoneArtTheme.primaryCyan.withOpacity(0.15)
                      : Colors.transparent,
                ),
                child: IconButton(
                  iconSize: 22,
                  icon: Icon(
                    Icons.shuffle_rounded,
                    color: playerState.isShuffle ? MaoneArtTheme.primaryCyan : Colors.white70,
                  ),
                  tooltip: "Acak",
                  onPressed: () => ref.read(playerProvider).toggleShuffle(),
                ),
              ),
              IconButton(
                iconSize: 34,
                icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                tooltip: "Sebelumnya",
                onPressed: () => ref.read(playerProvider).previous(),
              ),

              // Animated Play/Pause Button
              _AnimatedPlayButton(
                size: 56,
                isLoading: playerState.isLoading,
                isPlaying: playerState.isPlaying,
                onTap: () => ref.read(playerProvider).togglePlayPause(),
              ),

              IconButton(
                iconSize: 34,
                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                tooltip: "Berikutnya",
                onPressed: () => ref.read(playerProvider).next(),
              ),
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playerState.repeatMode != MusicRepeatMode.off
                      ? MaoneArtTheme.primaryCyan.withOpacity(0.15)
                      : Colors.transparent,
                ),
                child: IconButton(
                  iconSize: 22,
                  icon: Icon(
                    playerState.repeatMode == MusicRepeatMode.one
                        ? Icons.repeat_one_rounded
                        : Icons.repeat_rounded,
                    color: playerState.repeatMode != MusicRepeatMode.off
                        ? MaoneArtTheme.primaryCyan
                        : Colors.white70,
                  ),
                  tooltip: "Ulangi",
                  onPressed: () => ref.read(playerProvider).toggleRepeatMode(),
                ),
              ),
            ],
          ),

          // Hi-Fi Audio & Smart Cache Badges
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withOpacity(0.12), width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.graphic_eq_rounded, size: 12, color: MaoneArtTheme.primaryCyan),
                    const SizedBox(width: 4),
                    Text(
                      "YouTube Music • 320kbps",
                      style: TextStyle(fontSize: 10, color: Colors.white.withOpacity(0.6), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: MaoneArtTheme.spotifyGreen.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: MaoneArtTheme.spotifyGreenBright.withOpacity(0.3), width: 0.8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, size: 12, color: MaoneArtTheme.spotifyGreenBright),
                    SizedBox(width: 4),
                    Text(
                      "Auto-Cache 0s Delay",
                      style: TextStyle(fontSize: 10, color: MaoneArtTheme.spotifyGreenBright, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Landscape Mini Controls (shown on left when Lyrics or Queue is active on the right)
  Widget _buildLandscapeMiniControls(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    return GlassContainer(
      borderRadius: 22,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            children: [
              Hero(
                tag: 'player_artwork',
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: MaoneArtTheme.primaryCyan.withOpacity(0.25),
                        blurRadius: 10,
                      ),
                    ],
                  ),
                  child: AppArtwork(
                    artworkUrl: song.artworkUrl,
                    width: 52,
                    height: 52,
                    borderRadius: 12,
                    iconSize: 26,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withOpacity(0.65),
                      ),
                    ),
                  ],
                ),
              ),
              _buildFavoriteButton(song),
            ],
          ),

          SeekBar(
            position: playerState.position,
            duration: playerState.duration,
            onChanged: (newPos) {
              ref.read(playerProvider).seek(newPos);
            },
          ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                iconSize: 20,
                icon: Icon(
                  Icons.shuffle,
                  color: playerState.isShuffle ? MaoneArtTheme.primaryCyan : Colors.white70,
                ),
                onPressed: () => ref.read(playerProvider).toggleShuffle(),
              ),
              IconButton(
                iconSize: 28,
                icon: const Icon(Icons.skip_previous, color: Colors.white),
                onPressed: () => ref.read(playerProvider).previous(),
              ),
              GestureDetector(
                onTap: () => ref.read(playerProvider).togglePlayPause(),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [MaoneArtTheme.primaryCyan, MaoneArtTheme.primaryPurple],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: MaoneArtTheme.primaryCyan.withOpacity(0.4),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: playerState.isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                          ),
                        )
                      : Icon(
                          playerState.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 28,
                          color: Colors.black,
                        ),
                ),
              ),
              IconButton(
                iconSize: 28,
                icon: const Icon(Icons.skip_next, color: Colors.white),
                onPressed: () => ref.read(playerProvider).next(),
              ),
              IconButton(
                iconSize: 20,
                icon: Icon(
                  playerState.repeatMode == MusicRepeatMode.one
                      ? Icons.repeat_one
                      : Icons.repeat,
                  color: playerState.repeatMode != MusicRepeatMode.off
                      ? MaoneArtTheme.primaryCyan
                      : Colors.white70,
                ),
                onPressed: () => ref.read(playerProvider).toggleRepeatMode(),
              ),
            ],
          ),

          SizedBox(
            width: double.infinity,
            height: 30,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.white.withOpacity(0.2)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.album_outlined, size: 15, color: Colors.white70),
              label: Text(
                _showLyrics ? "Tutup Lirik • Tampilkan Cover" : "Tutup Antrean • Tampilkan Cover",
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
              onPressed: () {
                setState(() {
                  _showLyrics = false;
                  _showQueue = false;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeMainArtwork(BuildContext context, dynamic song) {
    final availableHeight = MediaQuery.of(context).size.height - 85;
    final size = availableHeight.clamp(140.0, 260.0);

    return Center(
      child: Hero(
        tag: 'player_artwork',
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: MaoneArtTheme.primaryCyan.withOpacity(0.35),
                blurRadius: 28,
                spreadRadius: 4,
              ),
            ],
          ),
          child: AppArtwork(
            artworkUrl: song.artworkUrl,
            width: size,
            height: size,
            borderRadius: 24,
            iconSize: 68,
          ),
        ),
      ),
    );
  }

  // --- REUSABLE ACTION BUTTONS ---
  Widget _buildOfflineDownloadButton(dynamic song) {
    return Consumer(
      builder: (context, ref, _) {
        final isOff = ref.watch(libraryProvider).isOffline(song);
        return IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.all(4),
          icon: Icon(
            isOff ? Icons.offline_pin_rounded : Icons.download_for_offline_outlined,
            color: isOff ? MaoneArtTheme.spotifyGreenBright : Colors.white70,
            size: 24,
          ),
          tooltip: isOff ? "Tersimpan Offline (0s Delay)" : "Simpan Lagu Offline",
          onPressed: () async {
            final res = await ref.read(libraryProvider).toggleDownloadSong(song);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF141927),
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    res
                        ? "💾 '${song.title}' berhasil disimpan offline (0s Delay)"
                        : "🗑️ '${song.title}' dihapus dari offline",
                    style: const TextStyle(color: Colors.white),
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
        );
      },
    );
  }

  Widget _buildStarPlaylistButton(dynamic song) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(4),
      icon: const Icon(Icons.star_rounded, color: Colors.amberAccent, size: 25),
      tooltip: "Tambahkan ke Playlist",
      onPressed: () {
        PlaylistPickerModal.show(context, ref, song);
      },
    );
  }

  Widget _buildFavoriteButton(dynamic song) {
    return Consumer(
      builder: (context, ref, _) {
        final isFav = ref.watch(libraryProvider).isFavorite(song);
        return IconButton(
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.all(4),
          icon: Icon(
            isFav ? Icons.favorite : Icons.favorite_border,
            color: isFav ? Colors.redAccent : Colors.white70,
            size: 24,
          ),
          tooltip: isFav ? "Hapus dari Favorit" : "Tambah ke Favorit",
          onPressed: () {
            ref.read(libraryProvider).toggleFavorite(song);
          },
        );
      },
    );
  }

  Widget _buildRetryButton(dynamic song) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      padding: const EdgeInsets.all(4),
      icon: const Icon(Icons.refresh, color: Colors.amberAccent, size: 24),
      tooltip: "Coba Putar Ulang",
      onPressed: () {
        ref.read(playerProvider).playSong(song);
      },
    );
  }

  void _showPlayerMoreSheet(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.playlist_add_rounded, color: Colors.white),
                  title: const Text("Tambah ke Playlist", style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    PlaylistPickerModal.show(context, ref, song);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.download_for_offline_rounded, color: Colors.white),
                  title: const Text("Simpan Offline (0s Delay)", style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ref.read(libraryProvider).toggleDownloadSong(song);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.graphic_eq_rounded, color: Colors.white),
                  title: Text(
                    _showVisualizer ? "Tutup Visualizer" : "Buka Neon Visualizer",
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    setState(() {
                      _showVisualizer = !_showVisualizer;
                      _showLyrics = false;
                      _showQueue = false;
                    });
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.tune_rounded, color: Colors.white),
                  title: const Text("Equalizer & Kecepatan Audio", style: TextStyle(color: Colors.white)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    showEqualizerModal(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInPlayerVideoView(BuildContext context) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          color: Colors.black,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: _isLoadingVideoMode
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : _videoModeError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _videoModeError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ),
                      )
                    : (_mkController != null
                        ? Video(controller: _mkController!, controls: MaterialVideoControls)
                        : const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }

  Widget _buildMainArtwork(BuildContext context, dynamic song) {
    final playerState = ref.watch(playerProvider);
    final artworkWidth = MediaQuery.of(context).size.width * 0.82;

    return Center(
      child: AnimatedScale(
        scale: playerState.isPlaying ? 1.0 : 0.88,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        child: Hero(
          tag: 'player_artwork',
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(playerState.isPlaying ? 0.50 : 0.30),
                  blurRadius: playerState.isPlaying ? 36 : 18,
                  spreadRadius: playerState.isPlaying ? 2 : 0,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: AppArtwork(
              artworkUrl: song.artworkUrl,
              width: artworkWidth,
              height: artworkWidth,
              borderRadius: 14,
              iconSize: 80,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVisualizerView(BuildContext context, PlayerStateNotifier playerState, dynamic song) {
    final sessionId = playerState.audioPlayer.androidAudioSessionId ?? 0;
    return NeonVisualizerDeck(
      isPlaying: playerState.isPlaying,
      song: song,
      position: playerState.position,
      sessionId: sessionId,
    );
  }

  Widget _buildLyricsView(PlayerStateNotifier playerState) {
    final isKaraoke = playerState.isKaraokeMode;

    return GlassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        isKaraoke ? "Karaoke" : "Lirik Lagu",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (playerState.isSyncedLyrics) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (isKaraoke
                                  ? MaoneArtTheme.spotifyGreenBright
                                  : const Color(0xFFFA243C))
                              .withOpacity(0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isKaraoke ? "MINUS-ONE" : "SINKRON",
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: isKaraoke
                                ? MaoneArtTheme.spotifyGreenBright
                                : const Color(0xFFFF6B81),
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Compact Karaoke Toggle Pill
              InkWell(
                onTap: () async {
                  final success = await ref.read(playerProvider).toggleKaraokeMode();
                  if (!success && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        backgroundColor: Color(0xFF141927),
                        behavior: SnackBarBehavior.floating,
                        content: Text(
                          "❌ Instrumen minus-one tidak ditemukan untuk lagu ini.",
                          style: TextStyle(color: Colors.white),
                        ),
                        duration: Duration(seconds: 3),
                      ),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isKaraoke
                        ? MaoneArtTheme.spotifyGreen.withOpacity(0.24)
                        : Colors.white.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isKaraoke
                          ? MaoneArtTheme.spotifyGreenBright.withOpacity(0.6)
                          : Colors.white24,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (playerState.isSearchingKaraoke)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: MaoneArtTheme.primaryCyan,
                          ),
                        )
                      else
                        Icon(
                          isKaraoke ? Icons.music_note_rounded : Icons.mic_none_outlined,
                          color: isKaraoke
                              ? MaoneArtTheme.spotifyGreenBright
                              : Colors.white70,
                          size: 14,
                        ),
                      const SizedBox(width: 4),
                      Text(
                        isKaraoke ? "Vokal Asli" : "Karaoke",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isKaraoke
                              ? MaoneArtTheme.spotifyGreenBright
                              : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () {
                  final song = playerState.currentSong;
                  if (song == null) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ShareLyricsScreen(
                        song: song,
                        parsedLyrics: playerState.parsedLyrics,
                        plainLyrics: playerState.plainLyrics ?? playerState.currentLyrics,
                      ),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(15),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.ios_share_rounded, color: Colors.white, size: 15),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => setState(() => _showLyrics = false),
                borderRadius: BorderRadius.circular(15),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close_rounded, color: Colors.white70, size: 17),
                ),
              ),
            ],
          ),

          // Searching Status (only shown while loading minus-one track so lyrics keep max height)
          if (playerState.isSearchingKaraoke)
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "Menyiapkan instrumen karaoke...",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),
          const Divider(color: Colors.white12, height: 1),
          const SizedBox(height: 4),
          Expanded(
            child: SyncedLyricsView(
              lyrics: playerState.parsedLyrics,
              plainLyrics: playerState.plainLyrics ?? playerState.currentLyrics,
              currentPosition: playerState.position,
              onSeek: (pos) => ref.read(playerProvider).seek(pos),
              isLoading: playerState.isLoadingLyrics,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueView(PlayerStateNotifier playerState) {
    return GlassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Daftar Antrean (${playerState.queue.length})",
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: MaoneArtTheme.primaryCyan),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                onPressed: () => setState(() => _showQueue = false),
              ),
            ],
          ),
          const Divider(color: Colors.white24),
          Expanded(
            child: ListView.builder(
              itemCount: playerState.queue.length,
              itemBuilder: (context, index) {
                final song = playerState.queue[index];
                final isCurrent = playerState.currentIndex == index;
                return ListTile(
                  dense: true,
                  leading: isCurrent
                      ? const Icon(Icons.volume_up, color: MaoneArtTheme.spotifyGreenBright)
                      : Text("${index + 1}", style: const TextStyle(color: Colors.white54)),
                  title: Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isCurrent ? MaoneArtTheme.spotifyGreenBright : Colors.white,
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  onTap: () {
                    ref.read(playerProvider).playSong(song, index: index);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Tactile Animated Play/Pause Button with Smooth Press Feedback & Ambient Neon Glow
class _AnimatedPlayButton extends StatefulWidget {
  final double size;
  final bool isLoading;
  final bool isPlaying;
  final VoidCallback onTap;

  const _AnimatedPlayButton({
    Key? key,
    this.size = 68.0,
    required this.isLoading,
    required this.isPlaying,
    required this.onTap,
  }) : super(key: key);

  @override
  State<_AnimatedPlayButton> createState() => _AnimatedPlayButtonState();
}

class _AnimatedPlayButtonState extends State<_AnimatedPlayButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final iconSize = widget.size * 0.76;

    return GestureDetector(
      onTapDown: (_) {
        if (mounted) setState(() => _isPressed = true);
      },
      onTapUp: (_) {
        if (mounted) setState(() => _isPressed = false);
      },
      onTapCancel: () {
        if (mounted) setState(() => _isPressed = false);
      },
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Center(
            child: widget.isLoading
                ? SizedBox(
                    width: widget.size * 0.44,
                    height: widget.size * 0.44,
                    child: const CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      widget.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      key: ValueKey<bool>(widget.isPlaying),
                      size: iconSize,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

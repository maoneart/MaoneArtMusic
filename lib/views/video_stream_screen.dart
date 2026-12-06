import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../providers/player_provider.dart';
import '../services/youtube_video_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/maoneart_top_header.dart';

class VideoStreamScreen extends ConsumerStatefulWidget {
  const VideoStreamScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<VideoStreamScreen> createState() => _VideoStreamScreenState();
}

class _VideoStreamScreenState extends ConsumerState<VideoStreamScreen> with WidgetsBindingObserver {
  static const MethodChannel _wakelockChannel = MethodChannel('com.maoneart.music/wakelock');
  final TextEditingController _searchController = TextEditingController();
  List<VideoStreamItem> _videos = [];
  bool _isLoadingList = true;
  String _selectedChip = 'Musik Video';

  mk.Player? _mkPlayer;
  VideoController? _mkController;
  bool _mkPlaying = false;
  Duration _mkPos = Duration.zero;
  Duration _mkDur = Duration.zero;
  StreamSubscription? _mkPlaySub;
  StreamSubscription? _mkPosSub;
  StreamSubscription? _mkDurSub;
  StreamSubscription? _mkCompSub;

  VideoPlayerController? _controller;
  AudioPlayer? _audioPlayer;
  WebViewController? _webController;
  bool _useEmbedPlayer = false;
  bool _embedLoading = false;
  bool _triedWebFallback = false;
  Timer? _syncTimer;

  VideoStreamItem? _activeVideo;
  VideoStreamBundle? _activeBundle;
  VideoQualityOption? _selectedQuality;

  bool _isResolvingStream = false;
  String? _streamError;
  String? _seekOverlayText;
  Offset? _lastTapPos;

  final Map<String, String> _categoryQueries = const {
    'Musik Video': 'official music video indonesia terbaru 2026',
    'Konser Live': 'live performance konser musik indonesia full',
    'Podcast': 'podcast indonesia populer terbaru',
    'FYP Viral': 'video klip lagu viral tiktok 2026',
  };

  final Map<String, IconData> _categoryIcons = const {
    'Musik Video': Icons.play_circle_outline_rounded,
    'Konser Live': Icons.podcasts_rounded,
    'Podcast': Icons.mic_none_rounded,
    'FYP Viral': Icons.local_fire_department_rounded,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadVideos(_categoryQueries[_selectedChip]!);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (_useEmbedPlayer && _webController != null) {
        _webController?.runJavaScript(
          'if(window.ytPlayer && window.ytPlayer.pauseVideo) window.ytPlayer.pauseVideo();',
        );
        _setKeepScreenOn(false);
      } else if (_mkPlayer != null && _mkPlaying) {
        _mkPlayer?.pause();
        _setKeepScreenOn(false);
      } else if (_controller?.value.isPlaying == true) {
        _controller?.pause();
        _audioPlayer?.pause();
        _setKeepScreenOn(false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    _disposePlayers();
    super.dispose();
  }

  void _setKeepScreenOn(bool enable) {
    try {
      _wakelockChannel.invokeMethod('setKeepScreenOn', {'enable': enable});
    } catch (_) {}
  }

  void _disposePlayers() {
    _setKeepScreenOn(false);
    _syncTimer?.cancel();
    _syncTimer = null;
    _mkPlaySub?.cancel();
    _mkPosSub?.cancel();
    _mkDurSub?.cancel();
    _mkCompSub?.cancel();
    _mkPlaySub = null;
    _mkPosSub = null;
    _mkDurSub = null;
    _mkCompSub = null;
    final oldMk = _mkPlayer;
    _mkPlayer = null;
    _mkController = null;
    _mkPlaying = false;
    _mkPos = Duration.zero;
    _mkDur = Duration.zero;
    oldMk?.dispose();
    _webController = null;
    _useEmbedPlayer = false;
    _embedLoading = false;

    final oldV = _controller;
    _controller = null;
    if (oldV != null) {
      oldV.pause();
      oldV.dispose();
    }

    final oldA = _audioPlayer;
    _audioPlayer = null;
    if (oldA != null) {
      oldA.stop();
      oldA.dispose();
    }
  }

  Future<void> _loadVideos(String query) async {
    setState(() => _isLoadingList = true);
    final items = await YoutubeVideoService.instance.searchVideos(query, limit: 16);
    if (mounted) {
      setState(() {
        _videos = items;
        _isLoadingList = false;
      });
    }
  }

  Future<void> _playVideo(VideoStreamItem item) async {
    _triedWebFallback = false;
    await _playNativeFallback(item);
  }

  Future<void> _playWebEmbed(VideoStreamItem item) async {
    final bgMusic = ref.read(playerProvider);
    if (bgMusic.isPlaying) {
      bgMusic.togglePlayPause();
    }

    _disposePlayers();

    final webCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted && _embedLoading) {
              setState(() => _embedLoading = false);
              _setKeepScreenOn(true);
            }
          },
          onWebResourceError: (err) {
            if (mounted && _useEmbedPlayer && err.isForMainFrame == true) {
              _playNativeFallback(item);
            }
          },
        ),
      );

    setState(() {
      _activeVideo = item;
      _activeBundle = null;
      _selectedQuality = null;
      _webController = webCtrl;
      _useEmbedPlayer = true;
      _embedLoading = true;
      _isResolvingStream = false;
      _streamError = null;
    });

    await webCtrl.loadRequest(
      Uri.parse(
        'https://www.youtube.com/embed/${item.id}?autoplay=1&playsinline=1&rel=0&modestbranding=1',
      ),
      headers: const {'Referer': 'https://www.youtube.com/'},
    );
  }

  Future<void> _playNativeFallback(VideoStreamItem item) async {
    final bgMusic = ref.read(playerProvider);
    if (bgMusic.isPlaying) {
      bgMusic.togglePlayPause();
    }
    _disposePlayers();
    setState(() {
      _activeVideo = item;
      _activeBundle = null;
      _selectedQuality = null;
      _isResolvingStream = true;
      _streamError = null;
    });

    final bundle = await YoutubeVideoService.instance.resolveStreamBundle(item.id);
    if (!mounted) return;

    if (bundle == null || bundle.options.isEmpty) {
      if (!_triedWebFallback) {
        _triedWebFallback = true;
        await _playWebEmbed(item);
        return;
      }
      setState(() {
        _isResolvingStream = false;
        _streamError = 'Stream video tidak tersedia, coba video lain.';
      });
      return;
    }

    _activeBundle = bundle;
    await _startWithQuality(bundle.defaultOption, startAt: Duration.zero);
  }

  Future<void> _startWithQuality(
    VideoQualityOption option, {
    Duration startAt = Duration.zero,
    Set<String>? triedKeys,
  }) async {
    final bundle = _activeBundle;
    if (bundle == null) return;

    final attempted = <String>{...?triedKeys, option.uniqueKey};
    final effectiveHeaders = option.headers ?? bundle.headers;

    _disposePlayers();
    setState(() {
      _selectedQuality = option;
      _isResolvingStream = true;
      _streamError = null;
    });

    Future<void> initAndPlay(Map<String, String> headersToUse) async {
      final player = mk.Player(
        configuration: const mk.PlayerConfiguration(
          title: 'MaoneArt Video',
          bufferSize: 16 * 1024 * 1024,
        ),
      );
      final controller = VideoController(player);
      StreamSubscription? errSub;
      final errorCompleter = Completer<Object>();
      errSub = player.stream.error.listen((err) {
        if (err.isNotEmpty && !errorCompleter.isCompleted) {
          errorCompleter.complete(Exception(err));
        }
      });

      try {
        await player.open(
          mk.Media(option.url.toString(), httpHeaders: headersToUse),
          play: false,
        );

        final optAudioUrl = option.audioUrl ?? bundle.audioUrl;
        if (!option.isMuxed && optAudioUrl != null) {
          await player.setAudioTrack(mk.AudioTrack.uri(optAudioUrl.toString()));
        }

        if (startAt > Duration.zero) {
          await player.seek(startAt);
        }

        await player.play();

        // Wait up to 6s for libmpv to start decoding frames/duration so fallback is snappy
        await Future.any([
          player.stream.duration.firstWhere((d) => d > Duration.zero),
          errorCompleter.future.then((e) => throw e),
        ]).timeout(const Duration(seconds: 6));

        errSub.cancel();
        if (!mounted) {
          player.dispose();
          return;
        }

        _mkPlaySub = player.stream.playing.listen((p) {
          if (mounted && _mkPlaying != p) setState(() => _mkPlaying = p);
        });
        _mkPosSub = player.stream.position.listen((pos) {
          if (mounted) setState(() => _mkPos = pos);
        });
        _mkDurSub = player.stream.duration.listen((dur) {
          if (mounted && _mkDur != dur) setState(() => _mkDur = dur);
        });
        _mkCompSub = player.stream.completed.listen((done) {
          if (mounted && done) _playNextVideo();
        });

        _setKeepScreenOn(true);
        setState(() {
          _mkPlayer = player;
          _mkController = controller;
          _mkPlaying = true;
          _isResolvingStream = false;
        });
      } catch (e) {
        errSub.cancel();
        player.dispose();
        rethrow;
      }
    }

    try {
      await initAndPlay(effectiveHeaders);
    } catch (_) {
      // Retry once with empty headers if custom headers caused 403/ExoPlayer rejection
      if (effectiveHeaders.isNotEmpty) {
        try {
          await initAndPlay(const {});
          return;
        } catch (_) {}
      }

      // Auto-fallback: try same resolution from another client/source first, then muxed/lower
      final fallbacks = bundle.options
          .where((o) => !attempted.contains(o.uniqueKey))
          .toList();
      if (fallbacks.isNotEmpty) {
        final sameHeight = fallbacks.where((o) => o.height == option.height).toList();
        final nextOpt = sameHeight.isNotEmpty
            ? sameHeight.first
            : fallbacks.firstWhere((o) => o.isMuxed, orElse: () => fallbacks.first);
        await _startWithQuality(nextOpt, startAt: startAt, triedKeys: attempted);
        return;
      }
      if (_activeVideo != null && !_triedWebFallback) {
        _triedWebFallback = true;
        await _playWebEmbed(_activeVideo!);
        return;
      }
      if (mounted) {
        setState(() {
          _isResolvingStream = false;
          _streamError = 'Gagal memuat kualitas ${option.label}.';
        });
      }
    }
  }

  void _startAudioSyncWatchdog(VideoPlayerController vCtrl, AudioPlayer aPlayer) {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (!mounted || !vCtrl.value.isInitialized) return;
      if (vCtrl.value.isPlaying && !aPlayer.playing) {
        aPlayer.play();
      } else if (!vCtrl.value.isPlaying && aPlayer.playing) {
        aPlayer.pause();
      }
      final diff = (vCtrl.value.position - aPlayer.position).inMilliseconds.abs();
      if (diff > 450) {
        aPlayer.seek(vCtrl.value.position);
      }
    });
  }

  void _togglePlayPause() {
    if (_mkPlayer != null) {
      if (_mkPlaying) {
        _mkPlayer!.pause();
        _setKeepScreenOn(false);
      } else {
        _mkPlayer!.play();
        _setKeepScreenOn(true);
      }
      return;
    }
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      ctrl.pause();
      _audioPlayer?.pause();
      _setKeepScreenOn(false);
    } else {
      ctrl.play();
      _audioPlayer?.play();
      _setKeepScreenOn(true);
    }
  }

  void _seekRelative(int seconds) {
    if (_mkPlayer != null) {
      var target = _mkPos + Duration(seconds: seconds);
      if (target < Duration.zero) target = Duration.zero;
      if (_mkDur > Duration.zero && target > _mkDur) target = _mkDur;
      _mkPlayer!.seek(target);
      setState(() {
        _seekOverlayText = seconds < 0 ? '« ${seconds.abs()}s' : '+${seconds}s »';
      });
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _seekOverlayText = null);
      });
      return;
    }
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final cur = ctrl.value.position;
    final dur = ctrl.value.duration;
    var target = cur + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > dur) target = dur;
    ctrl.seekTo(target);
    _audioPlayer?.seek(target);
    setState(() {
      _seekOverlayText = seconds < 0 ? '« ${seconds.abs()}s' : '+${seconds}s »';
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekOverlayText = null);
    });
  }

  void _playNextVideo() {
    if (_videos.isEmpty || _activeVideo == null) return;
    final idx = _videos.indexWhere((v) => v.id == _activeVideo!.id);
    if (idx >= 0 && idx + 1 < _videos.length) {
      _playVideo(_videos[idx + 1]);
    }
  }

  void _showQualityPicker(BuildContext ctx) {
    final bundle = _activeBundle;
    if (bundle == null || bundle.options.isEmpty) return;

    showModalBottomSheet(
      context: ctx,
      backgroundColor: MaoneArtTheme.cardBg(ctx),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Pilih Kualitas Video",
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: MaoneArtTheme.textPrimary(ctx),
                  ),
                ),
                const SizedBox(height: 10),
                ...(() {
                  final Map<String, VideoQualityOption> uniqueByLabel = {};
                  for (final o in bundle.options) {
                    uniqueByLabel.putIfAbsent(o.label, () => o);
                  }
                  return uniqueByLabel.values;
                })().map((opt) {
                  final isSel = _selectedQuality?.label == opt.label;
                  final accent = MaoneArtTheme.accent(ctx);
                  return ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: isSel ? accent.withOpacity(0.12) : null,
                    leading: Icon(
                      opt.height >= 720 ? Icons.hd_rounded : Icons.sd_rounded,
                      color: isSel ? accent : MaoneArtTheme.textSecondary(ctx),
                    ),
                    title: Text(
                      "${opt.label}${opt.height >= 720 ? ' HD' : ''}",
                      style: TextStyle(
                        fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                        color: isSel ? accent : MaoneArtTheme.textPrimary(ctx),
                      ),
                    ),
                    trailing: isSel ? Icon(Icons.check_rounded, color: accent) : null,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      if (!isSel) {
                        final pos = _mkPlayer != null ? _mkPos : (_controller?.value.position ?? Duration.zero);
                        _startWithQuality(opt, startAt: pos);
                      }
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openFullscreen() {
    if (_useEmbedPlayer && _webController != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _FullscreenEmbedPlayer(
            controller: _webController!,
            title: _activeVideo?.title ?? '',
          ),
        ),
      );
      return;
    }
    if (_mkPlayer != null && _mkController != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _FullscreenMkPlayer(
            player: _mkPlayer!,
            controller: _mkController!,
            title: _activeVideo?.title ?? '',
            qualityLabel: _selectedQuality?.label ?? '',
            onQualityTap: () => _showQualityPicker(context),
          ),
        ),
      );
      return;
    }
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenVideoPlayer(
          controller: ctrl,
          audioPlayer: _audioPlayer,
          title: _activeVideo?.title ?? 'Video Stream',
          qualityLabel: _selectedQuality?.label ?? '',
          onQualityTap: () => _showQualityPicker(context),
        ),
      ),
    );
  }

  String _formatDur(Duration d) {
    final m = d.inMinutes;
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bottomPad = isLandscape ? 85.0 : 155.0;
    final accent = MaoneArtTheme.accent(context);

    return Scaffold(
      body: SafeArea(
        top: isLandscape,
        child: isLandscape && _activeVideo != null
            ? Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _activeVideo!.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: MaoneArtTheme.textPrimary(context),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: Icon(Icons.close_rounded, color: MaoneArtTheme.textSecondary(context)),
                                onPressed: () {
                                  _disposePlayers();
                                  setState(() {
                                    _activeVideo = null;
                                    _streamError = null;
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: _buildInlinePlayer(context, accent, isLandscape: true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
                          child: Container(
                            height: 38,
                            decoration: BoxDecoration(
                              color: MaoneArtTheme.subtleFill(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: [
                                Icon(Icons.search_rounded, size: 18, color: MaoneArtTheme.textSecondary(context)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    maxLines: 1,
                                    keyboardType: TextInputType.text,
                                    textInputAction: TextInputAction.search,
                                    style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 13.5),
                                    decoration: InputDecoration(
                                      hintText: "Cari video...",
                                      hintStyle: TextStyle(color: MaoneArtTheme.textSecondary(context), fontSize: 13.5),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                                    ),
                                    onChanged: (val) {
                                      if (val.contains('\n')) {
                                        final clean = val.replaceAll('\n', '').trim();
                                        _searchController.text = clean;
                                        FocusScope.of(context).unfocus();
                                        if (clean.isNotEmpty) _loadVideos(clean);
                                      }
                                    },
                                    onSubmitted: (val) {
                                      FocusScope.of(context).unfocus();
                                      if (val.trim().isNotEmpty) _loadVideos(val.trim());
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: _buildVideoListView(context, accent, bottomPad),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isLandscape)
                    MaoneArtTopHeader(
                      onNotificationTap: () => _loadVideos(_categoryQueries[_selectedChip]!),
                      bottomChild: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF9333EA), Color(0xFFEC4899)],
                                    ),
                                  ),
                                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Video Stream",
                                      style: TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.6,
                                        color: MaoneArtTheme.textPrimary(context),
                                      ),
                                    ),
                                    Text(
                                      "Tonton YouTube bebas iklan hingga 1080p",
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: MaoneArtTheme.textSecondary(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (_activeVideo != null)
                              IconButton(
                                icon: Icon(Icons.close_rounded, color: MaoneArtTheme.textSecondary(context)),
                                tooltip: "Tutup Pemutar",
                                onPressed: () {
                                  _disposePlayers();
                                  setState(() {
                                    _activeVideo = null;
                                    _streamError = null;
                                  });
                                },
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  gradient: const LinearGradient(
                                    colors: [Color(0xFF9333EA), Color(0xFFEC4899)],
                                  ),
                                ),
                                child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                "Video Stream",
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.6,
                                  color: MaoneArtTheme.textPrimary(context),
                                ),
                              ),
                            ],
                          ),
                          if (_activeVideo != null)
                            IconButton(
                              icon: Icon(Icons.close_rounded, color: MaoneArtTheme.textSecondary(context)),
                              tooltip: "Tutup Pemutar",
                              onPressed: () {
                                _disposePlayers();
                                setState(() {
                                  _activeVideo = null;
                                  _streamError = null;
                                });
                              },
                            ),
                        ],
                      ),
                    ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: MaoneArtTheme.subtleFill(context),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Icon(Icons.search_rounded, size: 20, color: MaoneArtTheme.textSecondary(context)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              maxLines: 1,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.search,
                              style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 14.5),
                              decoration: InputDecoration(
                                hintText: "Cari video klip, konser, atau podcast...",
                                hintStyle: TextStyle(color: MaoneArtTheme.textSecondary(context), fontSize: 14.5),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(Icons.cancel_rounded, size: 18, color: MaoneArtTheme.textSecondary(context)),
                                        onPressed: () {
                                          _searchController.clear();
                                          _loadVideos(_categoryQueries[_selectedChip]!);
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (val) {
                                if (val.contains('\n')) {
                                  final clean = val.replaceAll('\n', '').trim();
                                  _searchController.text = clean;
                                  FocusScope.of(context).unfocus();
                                  if (clean.isNotEmpty) _loadVideos(clean);
                                }
                              },
                              onSubmitted: (val) {
                                FocusScope.of(context).unfocus();
                                if (val.trim().isNotEmpty) {
                                  _loadVideos(val.trim());
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_activeVideo != null) _buildInlinePlayer(context, accent),

                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                      children: _categoryQueries.keys.map((label) {
                        final selected = _selectedChip == label;
                        final catIcon = _categoryIcons[label] ?? Icons.play_circle_outline_rounded;
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedChip = label);
                            _loadVideos(_categoryQueries[label]!);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: selected
                                  ? const LinearGradient(colors: [Color(0xFF9333EA), Color(0xFFEC4899)])
                                  : null,
                              color: selected ? null : MaoneArtTheme.subtleFill(context),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  catIcon,
                                  size: 16,
                                  color: selected ? Colors.white : MaoneArtTheme.textSecondary(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                    color: selected ? Colors.white : MaoneArtTheme.textPrimary(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  Expanded(
                    child: _buildVideoListView(context, accent, bottomPad),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildVideoListView(BuildContext context, Color accent, double bottomPad) {
    if (_isLoadingList) {
      return Center(child: CircularProgressIndicator(color: accent));
    }
    if (_videos.isEmpty) {
      return Center(
        child: Text(
          "Tidak ada video ditemukan.",
          style: TextStyle(color: MaoneArtTheme.textSecondary(context)),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
      itemCount: _videos.length,
      itemBuilder: (context, idx) {
        final item = _videos[idx];
        final isCurrent = _activeVideo?.id == item.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: MaoneArtTheme.cardBg(context),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _playVideo(item),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isCurrent ? accent : MaoneArtTheme.borderCol(context),
                    width: isCurrent ? 1.3 : 0.7,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: CachedNetworkImage(
                              imageUrl: item.thumbnailUrl,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                color: MaoneArtTheme.subtleFill(context),
                                child: Icon(Icons.videocam_off_rounded, color: MaoneArtTheme.textSecondary(context)),
                              ),
                            ),
                          ),
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.55),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isCurrent ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                          if (item.duration.inSeconds > 0)
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.75),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _formatDur(item.duration),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isCurrent ? accent : MaoneArtTheme.textPrimary(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.uploadDateText.isNotEmpty
                                ? '${item.channel} • ${item.uploadDateText}'
                                : item.channel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: MaoneArtTheme.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildInlinePlayer(BuildContext context, Color accent, {bool isLandscape = false}) {
    if (_useEmbedPlayer && _webController != null) {
      return Container(
        margin: EdgeInsets.fromLTRB(isLandscape ? 12 : 16, 6, isLandscape ? 8 : 16, 8),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: MaoneArtTheme.borderCol(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            children: [
              Positioned.fill(child: WebViewWidget(controller: _webController!)),
              if (_embedLoading)
                const Center(child: CircularProgressIndicator(color: Colors.white)),
              if (_activeVideo != null)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Material(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _playNativeFallback(_activeVideo!),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Text(
                          "Mode Cepat 360p",
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _openFullscreen,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Icons.fullscreen_rounded, color: Colors.white, size: 22),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final ctrl = _controller;
    final hasMk = _mkPlayer != null && _mkController != null;
    final isReady = hasMk || (ctrl != null && ctrl.value.isInitialized);

    return Container(
      margin: EdgeInsets.fromLTRB(isLandscape ? 12 : 16, 6, isLandscape ? 8 : 16, 8),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MaoneArtTheme.borderCol(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: (!hasMk && ctrl != null && ctrl.value.isInitialized) ? ctrl.value.aspectRatio : 16 / 9,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isReady)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (d) => _lastTapPos = d.localPosition,
                      onDoubleTapDown: (d) => _lastTapPos = d.localPosition,
                      onTap: _togglePlayPause,
                      onDoubleTap: () {
                        final w = constraints.maxWidth;
                        final dx = _lastTapPos?.dx ?? (w / 2);
                        if (dx < w * 0.4) {
                          _seekRelative(-10);
                        } else if (dx > w * 0.6) {
                          _seekRelative(10);
                        } else {
                          _togglePlayPause();
                        }
                      },
                      child: hasMk
                          ? Video(
                              controller: _mkController!,
                              controls: NoVideoControls,
                            )
                          : VideoPlayer(ctrl!),
                    );
                  },
                ),
              )
            else if (_isResolvingStream)
              const Center(child: CircularProgressIndicator(color: Colors.white))
            else if (_streamError != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _streamError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            if (_seekOverlayText != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _seekOverlayText!,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            if (isReady)
              Positioned(
                bottom: 6,
                left: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 20),
                        onPressed: () => _seekRelative(-10),
                      ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          (hasMk ? _mkPlaying : ctrl!.value.isPlaying)
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                        onPressed: _togglePlayPause,
                      ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 20),
                        onPressed: () => _seekRelative(10),
                      ),
                      Expanded(
                        child: hasMk
                            ? SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                                ),
                                child: Slider(
                                  value: _mkDur.inMilliseconds > 0
                                      ? (_mkPos.inMilliseconds / _mkDur.inMilliseconds).clamp(0.0, 1.0)
                                      : 0.0,
                                  activeColor: accent,
                                  inactiveColor: Colors.white24,
                                  onChanged: (v) {
                                    if (_mkDur.inMilliseconds > 0) {
                                      _mkPlayer?.seek(
                                        Duration(milliseconds: (v * _mkDur.inMilliseconds).round()),
                                      );
                                    }
                                  },
                                ),
                              )
                            : VideoProgressIndicator(
                                ctrl!,
                                allowScrubbing: true,
                                colors: VideoProgressColors(
                                  playedColor: accent,
                                  bufferedColor: Colors.white38,
                                  backgroundColor: Colors.white12,
                                ),
                              ),
                      ),
                      const SizedBox(width: 6),
                      if (_selectedQuality != null)
                        GestureDetector(
                          onTap: () => _showQualityPicker(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              "${_selectedQuality!.label} ▾",
                              style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 22),
                        tooltip: "Video Berikutnya",
                        onPressed: _playNextVideo,
                      ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.fullscreen_rounded, color: Colors.white, size: 22),
                        onPressed: _openFullscreen,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FullscreenVideoPlayer extends StatefulWidget {
  final VideoPlayerController controller;
  final AudioPlayer? audioPlayer;
  final String title;
  final String qualityLabel;
  final VoidCallback onQualityTap;

  const _FullscreenVideoPlayer({
    required this.controller,
    required this.audioPlayer,
    required this.title,
    required this.qualityLabel,
    required this.onQualityTap,
  });

  @override
  State<_FullscreenVideoPlayer> createState() => _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends State<_FullscreenVideoPlayer> {
  String? _seekOverlay;
  Offset? _tapPos;
  bool _showControls = true;
  Timer? _hideTimer;

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _resetHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  @override
  void initState() {
    super.initState();
    _resetHideTimer();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _togglePlay() {
    final ctrl = widget.controller;
    setState(() {
      if (ctrl.value.isPlaying) {
        ctrl.pause();
        widget.audioPlayer?.pause();
      } else {
        ctrl.play();
        widget.audioPlayer?.play();
      }
      _showControls = true;
    });
    _resetHideTimer();
  }

  void _seekRel(int seconds) {
    final ctrl = widget.controller;
    var target = ctrl.value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > ctrl.value.duration) target = ctrl.value.duration;
    ctrl.seekTo(target);
    widget.audioPlayer?.seek(target);
    setState(() {
      _seekOverlay = seconds < 0 ? '« ${seconds.abs()}s' : '+${seconds}s »';
    });
    if (_showControls) _resetHideTimer();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekOverlay = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _tapPos = d.localPosition,
                  onDoubleTapDown: (d) => _tapPos = d.localPosition,
                  onTap: _toggleControls,
                  onDoubleTap: () {
                    final w = constraints.maxWidth;
                    final dx = _tapPos?.dx ?? (w / 2);
                    if (dx < w * 0.4) {
                      _seekRel(-10);
                    } else if (dx > w * 0.6) {
                      _seekRel(10);
                    } else {
                      _togglePlay();
                    }
                  },
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: ctrl.value.aspectRatio,
                      child: VideoPlayer(ctrl),
                    ),
                  ),
                ),
                if (_seekOverlay != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      _seekOverlay!,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (widget.qualityLabel.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onQualityTap();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  "${widget.qualityLabel} ▾",
                                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 18,
                  left: 18,
                  right: 18,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 26),
                            onPressed: () => _seekRel(-10),
                          ),
                          IconButton(
                            icon: Icon(
                              ctrl.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                            onPressed: _togglePlay,
                          ),
                          IconButton(
                            icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 26),
                            onPressed: () => _seekRel(10),
                          ),
                          Expanded(
                            child: VideoProgressIndicator(
                              ctrl,
                              allowScrubbing: true,
                              colors: const VideoProgressColors(
                                playedColor: Color(0xFF007AFF),
                                bufferedColor: Colors.white38,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FullscreenEmbedPlayer extends StatefulWidget {
  final WebViewController controller;
  final String title;

  const _FullscreenEmbedPlayer({
    required this.controller,
    required this.title,
  });

  @override
  State<_FullscreenEmbedPlayer> createState() => _FullscreenEmbedPlayerState();
}

class _FullscreenEmbedPlayerState extends State<_FullscreenEmbedPlayer> {
  bool _showTopBar = true;
  Timer? _hideTimer;

  void _resetTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showTopBar = false);
    });
  }

  @override
  void initState() {
    super.initState();
    _resetTimer();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Listener(
          onPointerDown: (_) {
            if (!_showTopBar) {
              setState(() => _showTopBar = true);
            }
            _resetTimer();
          },
          child: Stack(
            children: [
              Positioned.fill(child: WebViewWidget(controller: widget.controller)),
              Positioned(
                top: 10,
                left: 12,
                right: 12,
                child: IgnorePointer(
                  ignoring: !_showTopBar,
                  child: AnimatedOpacity(
                    opacity: _showTopBar ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white, size: 26),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullscreenMkPlayer extends StatefulWidget {
  final mk.Player player;
  final VideoController controller;
  final String title;
  final String qualityLabel;
  final VoidCallback onQualityTap;

  const _FullscreenMkPlayer({
    required this.player,
    required this.controller,
    required this.title,
    required this.qualityLabel,
    required this.onQualityTap,
  });

  @override
  State<_FullscreenMkPlayer> createState() => _FullscreenMkPlayerState();
}

class _FullscreenMkPlayerState extends State<_FullscreenMkPlayer> {
  String? _seekOverlay;
  Offset? _tapPos;
  bool _showControls = true;
  Timer? _hideTimer;
  bool _playing = true;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  StreamSubscription? _playSub;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _resetHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  @override
  void initState() {
    super.initState();
    _playing = widget.player.state.playing;
    _pos = widget.player.state.position;
    _dur = widget.player.state.duration;
    _playSub = widget.player.stream.playing.listen((p) {
      if (mounted) setState(() => _playing = p);
    });
    _posSub = widget.player.stream.position.listen((p) {
      if (mounted) setState(() => _pos = p);
    });
    _durSub = widget.player.stream.duration.listen((d) {
      if (mounted) setState(() => _dur = d);
    });
    _resetHideTimer();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _playSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _togglePlay() {
    widget.player.playOrPause();
    setState(() => _showControls = true);
    _resetHideTimer();
  }

  void _seekRel(int seconds) {
    var target = _pos + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (_dur > Duration.zero && target > _dur) target = _dur;
    widget.player.seek(target);
    setState(() {
      _seekOverlay = seconds < 0 ? '« ${seconds.abs()}s' : '+${seconds}s »';
    });
    if (_showControls) _resetHideTimer();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _seekOverlay = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Stack(
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _tapPos = d.localPosition,
                  onDoubleTapDown: (d) => _tapPos = d.localPosition,
                  onTap: _toggleControls,
                  onDoubleTap: () {
                    final w = constraints.maxWidth;
                    final dx = _tapPos?.dx ?? (w / 2);
                    if (dx < w * 0.4) {
                      _seekRel(-10);
                    } else if (dx > w * 0.6) {
                      _seekRel(10);
                    } else {
                      _togglePlay();
                    }
                  },
                  child: Center(
                    child: Video(
                      controller: widget.controller,
                      controls: NoVideoControls,
                    ),
                  ),
                ),
                if (_seekOverlay != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      _seekOverlay!,
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (widget.qualityLabel.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onQualityTap();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  "${widget.qualityLabel} ▾",
                                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 18,
                  left: 18,
                  right: 18,
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: AnimatedOpacity(
                      opacity: _showControls ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 26),
                            onPressed: () => _seekRel(-10),
                          ),
                          IconButton(
                            icon: Icon(
                              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                            onPressed: _togglePlay,
                          ),
                          IconButton(
                            icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 26),
                            onPressed: () => _seekRel(10),
                          ),
                          Expanded(
                            child: Slider(
                              value: _dur.inMilliseconds > 0
                                  ? (_pos.inMilliseconds / _dur.inMilliseconds).clamp(0.0, 1.0)
                                  : 0.0,
                              activeColor: const Color(0xFF007AFF),
                              inactiveColor: Colors.white24,
                              onChanged: (v) {
                                if (_dur.inMilliseconds > 0) {
                                  widget.player.seek(
                                    Duration(milliseconds: (v * _dur.inMilliseconds).round()),
                                  );
                                }
                                _resetHideTimer();
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

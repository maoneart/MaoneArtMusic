import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import '../providers/player_provider.dart';
import '../services/youtube_video_service.dart';
import '../theme/maoneart_theme.dart';

class VideoStreamScreen extends ConsumerStatefulWidget {
  const VideoStreamScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<VideoStreamScreen> createState() => _VideoStreamScreenState();
}

class _VideoStreamScreenState extends ConsumerState<VideoStreamScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<VideoStreamItem> _videos = [];
  bool _isLoadingList = true;
  String _selectedChip = 'Musik Video';

  VideoPlayerController? _controller;
  VideoStreamItem? _activeVideo;
  String? _activeQuality;
  bool _isResolvingStream = false;
  String? _streamError;

  final Map<String, String> _categoryQueries = const {
    'Musik Video': 'official music video indonesia terbaru 2026',
    'Konser Live': 'live performance konser musik indonesia full',
    'Podcast': 'podcast indonesia populer terbaru',
    'FYP Viral': 'video klip lagu viral tiktok 2026',
  };

  @override
  void initState() {
    super.initState();
    _loadVideos(_categoryQueries[_selectedChip]!);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.pause();
      old.dispose();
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
    // Pause background music if playing so audio doesn't overlap
    final audioPlayer = ref.read(playerProvider);
    if (audioPlayer.isPlaying) {
      audioPlayer.togglePlayPause();
    }

    _disposeController();
    setState(() {
      _activeVideo = item;
      _activeQuality = null;
      _isResolvingStream = true;
      _streamError = null;
    });

    final resolved = await YoutubeVideoService.instance.resolveMuxedStream(item.id);
    if (!mounted) return;

    if (resolved == null) {
      setState(() {
        _isResolvingStream = false;
        _streamError = 'Stream video tidak tersedia, coba video lain.';
      });
      return;
    }

    try {
      final ctrl = VideoPlayerController.networkUrl(
        resolved.url,
        httpHeaders: resolved.headers,
      );
      await ctrl.initialize();
      if (!mounted) {
        ctrl.dispose();
        return;
      }
      ctrl.addListener(() {
        if (mounted) setState(() {});
      });
      await ctrl.play();
      setState(() {
        _controller = ctrl;
        _activeQuality = resolved.qualityLabel;
        _isResolvingStream = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isResolvingStream = false;
          _streamError = 'Gagal memuat video player.';
        });
      }
    }
  }

  void _openFullscreen() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenVideoPlayer(
          controller: ctrl,
          title: _activeVideo?.title ?? 'Video Stream',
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
                                  _disposeController();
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
                  // iOS Large Title Header
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, isLandscape ? 8 : 14, 16, 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Video Stream",
                              style: TextStyle(
                                fontSize: isLandscape ? 24 : 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.7,
                                color: MaoneArtTheme.textPrimary(context),
                              ),
                            ),
                            if (!isLandscape)
                              Text(
                                "Tonton YouTube bebas iklan langsung",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: MaoneArtTheme.textSecondary(context),
                                ),
                              ),
                          ],
                        ),
                        if (_activeVideo != null)
                          IconButton(
                            icon: Icon(Icons.close_rounded, color: MaoneArtTheme.textSecondary(context)),
                            tooltip: "Tutup Pemutar",
                            onPressed: () {
                              _disposeController();
                              setState(() {
                                _activeVideo = null;
                                _streamError = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ),

                  // iOS Search Pill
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

                  // Active Inline Video Player Card
                  if (_activeVideo != null) _buildInlinePlayer(context, accent),

                  // Category Pills
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      children: _categoryQueries.keys.map((label) {
                        final selected = _selectedChip == label;
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedChip = label);
                            _loadVideos(_categoryQueries[label]!);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: selected ? accent : MaoneArtTheme.subtleFill(context),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Center(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                  color: selected ? Colors.white : MaoneArtTheme.textPrimary(context),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  // Video List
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
    final ctrl = _controller;
    return Container(
      margin: EdgeInsets.fromLTRB(isLandscape ? 12 : 16, 6, isLandscape ? 8 : 16, 8),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MaoneArtTheme.borderCol(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: (ctrl != null && ctrl.value.isInitialized) ? ctrl.value.aspectRatio : 16 / 9,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (ctrl != null && ctrl.value.isInitialized)
              GestureDetector(
                onTap: () {
                  ctrl.value.isPlaying ? ctrl.pause() : ctrl.play();
                },
                child: VideoPlayer(ctrl),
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
            if (ctrl != null && ctrl.value.isInitialized)
              Positioned(
                bottom: 6,
                left: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          ctrl.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                        onPressed: () {
                          if (ctrl.value.isPlaying) {
                            ctrl.pause();
                          } else {
                            ctrl.play();
                          }
                        },
                      ),
                      Expanded(
                        child: VideoProgressIndicator(
                          ctrl,
                          allowScrubbing: true,
                          colors: VideoProgressColors(
                            playedColor: accent,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_activeQuality != null)
                        Text(
                          _activeQuality!,
                          style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
  final String title;

  const _FullscreenVideoPlayer({required this.controller, required this.title});

  @override
  State<_FullscreenVideoPlayer> createState() => _FullscreenVideoPlayerState();
}

class _FullscreenVideoPlayerState extends State<_FullscreenVideoPlayer> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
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
    final ctrl = widget.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: ctrl.value.aspectRatio,
                child: VideoPlayer(ctrl),
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              right: 12,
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
                ],
              ),
            ),
            Positioned(
              bottom: 18,
              left: 18,
              right: 18,
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      ctrl.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                    onPressed: () {
                      setState(() {
                        ctrl.value.isPlaying ? ctrl.pause() : ctrl.play();
                      });
                    },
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
          ],
        ),
      ),
    );
  }
}

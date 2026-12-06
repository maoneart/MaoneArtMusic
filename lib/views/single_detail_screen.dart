import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/artist.dart';
import '../models/song.dart';
import '../providers/player_provider.dart';
import '../services/music_metadata_service.dart';
import '../services/music_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/song_tile.dart';
import 'artist_profile_screen.dart';
import 'player_screen.dart';

class SingleDetailScreen extends ConsumerStatefulWidget {
  final Song song;

  const SingleDetailScreen({Key? key, required this.song}) : super(key: key);

  @override
  ConsumerState<SingleDetailScreen> createState() => _SingleDetailScreenState();
}

class _SingleDetailScreenState extends ConsumerState<SingleDetailScreen> {
  final MusicService _musicService = MusicService();
  SongReleaseInfo? _info;
  List<Song> _relatedSongs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final cleanTitle = MusicService.formatSongTitle(widget.song.title);
    final results = await Future.wait([
      MusicMetadataService.instance.fetchSongReleaseInfo(widget.song.title, widget.song.artist),
      _musicService.searchSongs('$cleanTitle ${widget.song.artist}', limit: 12),
    ]);
    if (!mounted) return;
    setState(() {
      _info = results[0] as SongReleaseInfo?;
      _relatedSongs = (results[1] as List<Song>)
          .where((s) => s.id != widget.song.id)
          .toList();
      _isLoading = false;
    });
  }

  Future<void> _openArtist() async {
    final artistName = (_info?.artist.isNotEmpty == true ? _info!.artist : widget.song.artist)
        .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
        .trim();
    final found = await _musicService.searchArtists(artistName, limit: 1);
    if (!mounted) return;
    final artist = found.isNotEmpty
        ? found.first
        : Artist(
            id: artistName,
            name: artistName,
            artworkUrl: _info?.artworkUrl.isNotEmpty == true ? _info!.artworkUrl : widget.song.artworkUrl,
          );
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ArtistProfileScreen(artist: artist)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerState = ref.watch(playerProvider);
    final art = (_info?.artworkUrl.isNotEmpty == true) ? _info!.artworkUrl : widget.song.artworkUrl;
    final title = _info?.title.isNotEmpty == true ? _info!.title : MusicService.formatSongTitle(widget.song.title);
    final artist = _info?.artist.isNotEmpty == true ? _info!.artist : widget.song.artist;
    final isSingle = _info?.isSingle ?? true;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            backgroundColor: MaoneArtTheme.bgDark,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: art,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(color: MaoneArtTheme.bgDarkSurface),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withOpacity(0.15),
                          MaoneArtTheme.bgDark.withOpacity(0.92),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFA243C).withOpacity(0.22),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFA243C).withOpacity(0.5)),
                        ),
                        child: Text(
                          isSingle ? "SINGLE" : "ALBUM TRACK",
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFF6B81),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_info != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: MaoneArtTheme.subtleFill(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _info!.genre,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: MaoneArtTheme.textSecondary(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _openArtist,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            artist,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFA243C),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFFA243C)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Info Rilis & Pembuatan Lagu
                  GlassContainer(
                    borderRadius: 16,
                    padding: const EdgeInsets.all(14),
                    child: _isLoading
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _metaRow(context, Icons.album_rounded, "Album / Single", _info?.albumName ?? "Single"),
                              const SizedBox(height: 8),
                              _metaRow(context, Icons.calendar_today_rounded, "Dirilis / Dibuat", _info?.releaseDateFormatted ?? "-"),
                              const SizedBox(height: 8),
                              _metaRow(
                                context,
                                Icons.timer_outlined,
                                "Durasi",
                                widget.song.durationSeconds > 0
                                    ? "${(widget.song.durationSeconds ~/ 60)}:${(widget.song.durationSeconds % 60).toString().padLeft(2, '0')}"
                                    : "-",
                              ),
                              if (_info?.biography != null && _info!.biography!.isNotEmpty) ...[
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(color: Colors.white12, height: 1),
                                ),
                                Text(
                                  "Tentang Lagu / Artis",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: MaoneArtTheme.textPrimary(context),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _info!.biography!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.55,
                                    color: MaoneArtTheme.textSecondary(context),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFA243C),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                      onPressed: () {
                        ref.read(playerProvider).playSong(widget.song);
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const PlayerScreen()),
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text("Putar Lagu Ini", style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),

                  if (_relatedSongs.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Text(
                      "Lagu Terkait",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: MaoneArtTheme.textPrimary(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, idx) {
                final s = _relatedSongs[idx];
                return SongTile(
                  song: s,
                  isPlaying: playerState.currentSong?.id == s.id,
                  onTap: () {
                    ref.read(playerProvider).playSong(s, newQueue: _relatedSongs, index: idx);
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PlayerScreen()),
                    );
                  },
                );
              },
              childCount: _relatedSongs.length,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  Widget _metaRow(BuildContext context, IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: MaoneArtTheme.textSecondary(context)),
        const SizedBox(width: 8),
        Text(
          "$label: ",
          style: TextStyle(fontSize: 12.5, color: MaoneArtTheme.textSecondary(context)),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: MaoneArtTheme.textPrimary(context),
            ),
          ),
        ),
      ],
    );
  }
}

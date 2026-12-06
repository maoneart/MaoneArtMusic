import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/music_provider.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_picker_modal.dart';
import 'about_screen.dart';
import 'search_screen.dart';
import 'player_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final PageController _bannerController = PageController();
  int _bannerIndex = 0;
  Timer? _bannerTimer;

  static const List<String> _bannerAssets = [
    'assets/images/iklan_1.png',
    'assets/images/iklan_2.png',
    'assets/images/iklan_3.png',
  ];

  @override
  void initState() {
    super.initState();
    _bannerTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_bannerController.hasClients) return;
      final next = (_bannerIndex + 1) % _bannerAssets.length;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final musicState = ref.watch(musicProvider);
    final playerState = ref.watch(playerProvider);
    final libraryState = ref.watch(libraryProvider);
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final textPri = MaoneArtTheme.textPrimary(context);
    final textSec = MaoneArtTheme.textSecondary(context);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: MaoneArtTheme.appleRed,
          backgroundColor: MaoneArtTheme.cardBg(context),
          onRefresh: () => ref.read(musicProvider).fetchTrending(refresh: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(bottom: isLandscape ? 85 : 155),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Bar persis Contoh.png: Logo Note + "Music" | Bell & Profile
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Image.asset(
                            'assets/images/logo_note.png',
                            height: 26,
                            color: textPri,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Music",
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              color: textPri,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(Icons.notifications_none_rounded, size: 24, color: textPri),
                            tooltip: "Refresh Top 10 Harian",
                            onPressed: () {
                              ref.read(musicProvider).fetchTrending(refresh: true);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Memperbarui tangga lagu harian..."),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (context) => const AboutScreen()),
                              );
                            },
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: MaoneArtTheme.subtleFill(context),
                              child: Icon(Icons.person_rounded, size: 19, color: textSec),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Carousel Banner Promo (Iklan 1, 2, 3) + Dots Indicator
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    height: isLandscape ? 160 : 178,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: PageView.builder(
                        controller: _bannerController,
                        itemCount: _bannerAssets.length,
                        onPageChanged: (idx) => setState(() => _bannerIndex = idx),
                        itemBuilder: (context, idx) {
                          return GestureDetector(
                            onTap: () {
                              if (musicState.trendingSongs.isNotEmpty) {
                                ref.read(playerProvider).playSong(
                                      musicState.trendingSongs.first,
                                      newQueue: musicState.trendingSongs,
                                      index: 0,
                                    );
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (context) => const PlayerScreen()),
                                );
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute(builder: (context) => const SearchScreen()),
                                );
                              }
                            },
                            child: Image.asset(
                              _bannerAssets[idx],
                              fit: BoxFit.cover,
                              width: double.infinity,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_bannerAssets.length, (i) {
                    final active = _bannerIndex == i;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 7 : 6,
                      height: active ? 7 : 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? textPri : textSec.withOpacity(0.45),
                      ),
                    );
                  }),
                ),

                const SizedBox(height: 16),

                // Section: Live Stream 24/7 >
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Live Stream 24/7",
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: textPri,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: textSec, size: 22),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Lo-Fi Chill Live",
                        subtitle: "Santai & Belajar",
                        query: "lofi hip hop chill beats",
                        colors: [const Color(0xFF7C3AED), const Color(0xFF3B0764)],
                        icon: Icons.headphones_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Indo Pop Radio",
                        subtitle: "Hits Nusantara",
                        query: "lagu pop indonesia hits terbaru",
                        colors: [const Color(0xFFE11D48), const Color(0xFF881337)],
                        icon: Icons.radio_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Acoustic Café",
                        subtitle: "Kopi & Akustik",
                        query: "acoustic chill coffee shop music",
                        colors: [const Color(0xFF0D9488), const Color(0xFF134E4A)],
                        icon: Icons.music_note_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "DJ & Remix Live",
                        subtitle: "Bass & Energi",
                        query: "dj remix viral indonesia",
                        colors: [const Color(0xFF0284C7), const Color(0xFF0C4A6E)],
                        icon: Icons.equalizer_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Focus Beats",
                        subtitle: "Coding & Kerja",
                        query: "deep focus synthwave instrumental",
                        colors: [const Color(0xFF374151), const Color(0xFF111827)],
                        icon: Icons.bolt_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Section: Top 10 Harian • Category >
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
                  child: GestureDetector(
                    onTap: () {
                      if (musicState.trendingSongs.isNotEmpty) {
                        ref.read(playerProvider).playSong(
                              musicState.trendingSongs.first,
                              newQueue: musicState.trendingSongs,
                              index: 0,
                            );
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (context) => const PlayerScreen()),
                        );
                      }
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Top 10 Harian • ${musicState.selectedCategory}",
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: textPri,
                          ),
                        ),
                        if (musicState.isLoadingTrending)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: MaoneArtTheme.appleRed,
                            ),
                          )
                        else
                          Icon(Icons.chevron_right_rounded, color: textSec, size: 22),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Category Filter Chips (Contoh.png Pill Style)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      _buildCategoryChip(context, ref, musicState, 'Trending', 'Trending'),
                      _buildCategoryChip(context, ref, musicState, 'Indonesia', 'Indonesia'),
                      _buildCategoryChip(context, ref, musicState, 'Global', 'Barat / Global'),
                      _buildCategoryChip(context, ref, musicState, 'Viral TikTok', 'FYP TikTok'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Top 10 Songs List
                if (musicState.trendingSongs.isEmpty && musicState.isLoadingTrending)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: MaoneArtTheme.appleRed),
                    ),
                  )
                else if (musicState.trendingSongs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40.0),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.music_off, size: 48, color: textSec.withOpacity(0.5)),
                          const SizedBox(height: 12),
                          Text(
                            "Tidak ada lagu ditemukan",
                            style: TextStyle(color: textSec, fontSize: 14),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: MaoneArtTheme.appleRed),
                            onPressed: () => ref.read(musicProvider).fetchTrending(),
                            child: const Text("Coba Lagi", style: TextStyle(color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: musicState.trendingSongs.length,
                    itemBuilder: (context, index) {
                      final song = musicState.trendingSongs[index];
                      final isPlaying = playerState.currentSong?.id == song.id;
                      final isFavorite = libraryState.isFavorite(song);

                      return SongTile(
                        song: song,
                        rank: index + 1,
                        isPlaying: isPlaying,
                        isFavorite: isFavorite,
                        onFavoriteTap: () {
                          ref.read(libraryProvider).toggleFavorite(song);
                        },
                        onPlaylistTap: () {
                          PlaylistPickerModal.show(context, ref, song);
                        },
                        onTap: () {
                          ref.read(playerProvider).playSong(
                                song,
                                newQueue: musicState.trendingSongs,
                                index: index,
                              );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveStreamCard(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required String subtitle,
    required String query,
    required List<Color> colors,
    required IconData icon,
  }) {
    return GestureDetector(
      onTap: () async {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Menghubungkan ke $title..."),
            duration: const Duration(seconds: 2),
            backgroundColor: const Color(0xFF1C1C1E),
          ),
        );
        final mProv = ref.read(musicProvider);
        await mProv.search(query);
        final results = mProv.searchResults;
        if (results.isNotEmpty) {
          ref.read(playerProvider).playSong(results.first, newQueue: results, index: 0);
          if (context.mounted) {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => const PlayerScreen()),
            );
          }
        }
      },
      child: SizedBox(
        width: 124,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 124,
              height: 124,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  colors: colors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(MaoneArtTheme.isLight(context) ? 0.14 : 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Center(
                    child: Icon(icon, color: Colors.white.withOpacity(0.95), size: 46),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFA243C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.podcasts_rounded, size: 10, color: Colors.white),
                          SizedBox(width: 3),
                          Text(
                            "LIVE",
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: MaoneArtTheme.textPrimary(context),
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: MaoneArtTheme.textSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChip(
    BuildContext context,
    WidgetRef ref,
    dynamic musicState,
    String categoryKey,
    String label,
  ) {
    final isSelected = musicState.selectedCategory == categoryKey;

    return GestureDetector(
      onTap: () {
        if (!isSelected) {
          ref.read(musicProvider).fetchTrending(category: categoryKey);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? MaoneArtTheme.appleRed : MaoneArtTheme.cardBg(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isSelected ? MaoneArtTheme.appleRed : MaoneArtTheme.borderCol(context),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : MaoneArtTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

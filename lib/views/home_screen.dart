import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/music_provider.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_picker_modal.dart';
import 'search_screen.dart';
import 'player_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final musicState = ref.watch(musicProvider);
    final playerState = ref.watch(playerProvider);
    final libraryState = ref.watch(libraryProvider);
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: MaoneArtTheme.spotifyGreenBright,
          backgroundColor: MaoneArtTheme.bgDark,
          onRefresh: () => ref.read(musicProvider).fetchTrending(refresh: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(bottom: isLandscape ? 85 : 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Bar ala iOS Large Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Dengarkan",
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                              color: MaoneArtTheme.textPrimary(context),
                            ),
                          ),
                          Text(
                            "Top 10 Harian & Live Stream • Bebas Iklan",
                            style: TextStyle(
                              fontSize: 12,
                              color: MaoneArtTheme.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(Icons.refresh_rounded, size: 22, color: MaoneArtTheme.accent(context)),
                            tooltip: "Refresh Top 10",
                            onPressed: () => ref.read(musicProvider).fetchTrending(refresh: true),
                          ),
                          IconButton(
                            icon: Icon(Icons.search_rounded, size: 24, color: MaoneArtTheme.textPrimary(context)),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (context) => const SearchScreen()),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Auvalys-style Live Stream Music Channels
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "Live Stream 24/7",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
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
                        colors: [const Color(0xFF1E1B4B), const Color(0xFF312E81)],
                        icon: Icons.headphones_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Indo Pop Radio",
                        subtitle: "Hits Nusantara",
                        query: "lagu pop indonesia hits terbaru",
                        colors: [const Color(0xFF4C0519), const Color(0xFF881337)],
                        icon: Icons.radio_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Acoustic Café",
                        subtitle: "Kopi & Akustik",
                        query: "acoustic chill coffee shop music",
                        colors: [const Color(0xFF064E3B), const Color(0xFF047857)],
                        icon: Icons.music_note_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "DJ & Remix Live",
                        subtitle: "Bass & Energi",
                        query: "dj remix viral indonesia",
                        colors: [const Color(0xFF0C4A6E), const Color(0xFF0369A1)],
                        icon: Icons.equalizer_rounded,
                      ),
                      const SizedBox(width: 12),
                      _buildLiveStreamCard(
                        context,
                        ref,
                        title: "Focus Beats",
                        subtitle: "Coding & Kerja",
                        query: "deep focus synthwave instrumental",
                        colors: [const Color(0xFF1F2937), const Color(0xFF111827)],
                        icon: Icons.bolt_rounded,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Top 10 Harian Header + Putar Semua
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Top 10 Harian • ${musicState.selectedCategory}",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
                      if (musicState.isLoadingTrending)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: MaoneArtTheme.accent(context),
                          ),
                        )
                      else
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: MaoneArtTheme.accent(context),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          ),
                          onPressed: () {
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
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: const Text("Putar", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),

                // Category Filter Chips (iOS Pill Style)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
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

                // Songs List (Ranked Spotify Style)
                if (musicState.trendingSongs.isEmpty && musicState.isLoadingTrending)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(color: MaoneArtTheme.spotifyGreenBright),
                    ),
                  )
                else if (musicState.trendingSongs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40.0),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.music_off, size: 48, color: Colors.white.withOpacity(0.4)),
                          const SizedBox(height: 12),
                          const Text(
                            "Tidak ada lagu ditemukan",
                            style: TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: MaoneArtTheme.spotifyGreen),
                            onPressed: () => ref.read(musicProvider).fetchTrending(),
                            child: const Text("Coba Lagi", style: TextStyle(color: Colors.black)),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 520,
                      mainAxisExtent: 78,
                      crossAxisSpacing: 0,
                      mainAxisSpacing: 0,
                    ),
                    itemCount: musicState.trendingSongs.length,
                    itemBuilder: (context, index) {
                      final song = musicState.trendingSongs[index];
                      final isPlaying = playerState.currentSong?.id == song.id;
                      final isFav = libraryState.isFavorite(song);

                      return SongTile(
                        song: song,
                        rank: index + 1,
                        isPlaying: isPlaying,
                        isFavorite: isFav,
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
                          Navigator.of(context).push(
                            MaterialPageRoute(builder: (context) => const PlayerScreen()),
                          );
                        },
                      );
                    },
                  ),
                SizedBox(height: isLandscape ? 40 : 140),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChartCard(
    WidgetRef ref,
    dynamic musicState, {
    required String title,
    required String subtitle,
    required String categoryKey,
    required List<Color> gradientColors,
    required IconData icon,
  }) {
    final isSelected = musicState.selectedCategory == categoryKey;

    return GestureDetector(
      onTap: () => ref.read(musicProvider).fetchTrending(category: categoryKey),
      child: Container(
        width: 150,
        height: 160,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: isSelected ? MaoneArtTheme.spotifyGreenBright : Colors.white.withOpacity(0.12),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: Colors.white, size: 24),
                if (isSelected)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: MaoneArtTheme.spotifyGreenBright,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check, size: 12, color: Colors.black),
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withOpacity(0.7),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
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
        width: 126,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 126,
              height: 126,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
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
                    child: Icon(icon, color: Colors.white.withOpacity(0.92), size: 44),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF3B30),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        "LIVE",
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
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
                fontWeight: FontWeight.w600,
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

  Widget _buildCategoryChip(BuildContext context, WidgetRef ref, dynamic musicState, String categoryKey, String label) {
    final isSelected = musicState.selectedCategory == categoryKey;
    final accent = MaoneArtTheme.accent(context);

    return GestureDetector(
      onTap: () {
        if (!isSelected) {
          ref.read(musicProvider).fetchTrending(category: categoryKey);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? accent : MaoneArtTheme.subtleFill(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : MaoneArtTheme.textPrimary(context),
          ),
        ),
      ),
    );
  }
}

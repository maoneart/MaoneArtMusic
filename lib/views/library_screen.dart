import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../services/spotify_import_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_modal.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_picker_modal.dart';
import '../widgets/maoneart_top_header.dart';
import 'playlist_detail_screen.dart';
import 'recap_screen.dart';
import 'search_screen.dart';
import 'player_screen.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCreatePlaylistDialog() {
    final TextEditingController nameController = TextEditingController();

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF141927).withOpacity(0.88),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: MaoneArtTheme.primaryCyan.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.playlist_add, color: MaoneArtTheme.primaryCyan, size: 36),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      "Buat Playlist Baru",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: "Nama Playlist...",
                        hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.08),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.white.withOpacity(0.2)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.white.withOpacity(0.2)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: MaoneArtTheme.primaryCyan),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.white.withOpacity(0.3)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: Text(
                                "Batal",
                                style: TextStyle(color: Colors.white.withOpacity(0.8)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: MaoneArtTheme.primaryCyan,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 4,
                              ),
                              onPressed: () {
                                if (nameController.text.trim().isNotEmpty) {
                                  ref.read(libraryProvider).createPlaylist(nameController.text.trim());
                                  Navigator.pop(context);
                                }
                              },
                              child: const Text(
                                "Buat",
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ).whenComplete(() => nameController.dispose());
  }

  void _showSpotifyImportModal() {
    final inputController = TextEditingController();
    final customNameController = TextEditingController();
    final importService = SpotifyImportService();

    bool isImporting = false;
    double progress = 0.0;
    String statusText = 'Tempel link playlist/album Spotify publik atau daftar lagu (1 baris/lagu).';
    String? errorText;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141927).withOpacity(0.92),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFF1DB954).withOpacity(0.35),
                        width: 1,
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1DB954).withOpacity(0.16),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.library_music_rounded,
                              color: Color(0xFF1ED760),
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            "Import Playlist Spotify",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Ala ytm-rs • Otomatis cocokkan ke MaoneArt Music",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withOpacity(0.65),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: inputController,
                            enabled: !isImporting,
                            maxLines: 3,
                            minLines: 2,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: "https://open.spotify.com/playlist/...\natau tempel daftar lagu (Artis - Judul)",
                              hintStyle: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 12),
                              filled: true,
                              fillColor: Colors.white.withOpacity(0.07),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withOpacity(0.18)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withOpacity(0.18)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFF1ED760)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: customNameController,
                            enabled: !isImporting,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: "Nama Playlist (opsional, otomatis dari Spotify)",
                              hintStyle: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 12),
                              filled: true,
                              fillColor: Colors.white.withOpacity(0.07),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withOpacity(0.18)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withOpacity(0.18)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFF1ED760)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (isImporting) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress > 0 ? progress : null,
                                minHeight: 6,
                                backgroundColor: Colors.white.withOpacity(0.12),
                                valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            errorText ?? statusText,
                            style: TextStyle(
                              fontSize: 12,
                              color: errorText != null
                                  ? Colors.redAccent
                                  : Colors.white.withOpacity(0.75),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: Colors.white.withOpacity(0.28)),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: isImporting
                                        ? null
                                        : () => Navigator.of(dialogCtx).pop(),
                                    child: Text(
                                      "Batal",
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(isImporting ? 0.4 : 0.85),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: SizedBox(
                                  height: 46,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF1DB954),
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 3,
                                    ),
                                    onPressed: isImporting
                                        ? null
                                        : () async {
                                            setModalState(() {
                                              isImporting = true;
                                              errorText = null;
                                              progress = 0.0;
                                              statusText = 'Membaca daftar lagu Spotify...';
                                            });
                                            try {
                                              final parsed = await importService.parseInput(
                                                inputController.text,
                                                customName: customNameController.text,
                                              );
                                              setModalState(() {
                                                statusText =
                                                    'Menemukan ${parsed.tracks.length} lagu di "${parsed.name}". Mencocokkan...';
                                              });
                                              final result = await importService.importAndMatch(
                                                parsed,
                                                onProgress: (matched, processed, total, trackTitle) {
                                                  if (ctx.mounted) {
                                                    setModalState(() {
                                                      progress = total > 0 ? (processed / total) : 0.0;
                                                      statusText =
                                                          'Mencocokkan $processed/$total ($matched ketemu)\n$trackTitle';
                                                    });
                                                  }
                                                },
                                              );
                                              if (result.matchedSongs.isEmpty) {
                                                setModalState(() {
                                                  isImporting = false;
                                                  errorText =
                                                      'Tidak ada lagu yang cocok di pencarian. Coba periksa link atau daftar lagu.';
                                                });
                                                return;
                                              }
                                              final created = await ref
                                                  .read(libraryProvider)
                                                  .createPlaylistWithSongs(
                                                    result.playlistName,
                                                    result.matchedSongs,
                                                    description:
                                                        'Diimpor dari ${parsed.sourceLabel} (${result.matchedSongs.length}/${result.totalRequested} lagu)',
                                                  );
                                              if (dialogCtx.mounted) {
                                                Navigator.of(dialogCtx).pop();
                                              }
                                              if (mounted) {
                                                _tabController.animateTo(1);
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) => PlaylistDetailScreen(playlist: created),
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              if (ctx.mounted) {
                                                setModalState(() {
                                                  isImporting = false;
                                                  errorText = e.toString().replaceFirst('Exception: ', '');
                                                });
                                              }
                                            }
                                          },
                                    child: Text(
                                      isImporting ? "Memproses..." : "Impor",
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      inputController.dispose();
      customNameController.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final playerState = ref.watch(playerProvider);

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bottomPadding = isLandscape ? 85.0 : 160.0;

    return Scaffold(
      body: SafeArea(
        top: isLandscape,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isLandscape)
              MaoneArtTopHeader(
                bottomChild: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Koleksi",
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.7,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
                      Text(
                        "Semua musik favoritmu dalam satu tempat",
                        style: TextStyle(
                          fontSize: 12.5,
                          color: MaoneArtTheme.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Koleksi",
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        color: MaoneArtTheme.textPrimary(context),
                      ),
                    ),
                    Text(
                      "Semua musik favoritmu dalam satu tempat",
                      style: TextStyle(
                        fontSize: 12.5,
                        color: MaoneArtTheme.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),

            // Rekap Musik 2026 Quick Banner
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const RecapScreen()),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF581C87), Color(0xFFBE185D)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.auto_graph_rounded, color: Colors.white, size: 22),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Rekap Musikmu",
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                            Text(
                              "Lihat Top Lagu, Top Artis & bagikan statistikmu",
                              style: TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),

            // 3 Summary Cards persis Koleksi.png
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  final idx = _tabController.index;
                  return Row(
                    children: [
                      _buildKoleksiSummaryCard(
                        title: "Favorit",
                        countText: "${libraryState.favorites.length} Lagu",
                        icon: Icons.favorite_rounded,
                        iconColor: const Color(0xFFEC4899),
                        colors: const [Color(0xFF6B133C), Color(0xFF230A18)],
                        selected: idx == 0,
                        onTap: () => _tabController.animateTo(0),
                      ),
                      const SizedBox(width: 10),
                      _buildKoleksiSummaryCard(
                        title: "Playlist",
                        countText: "${libraryState.playlists.length} Playlist",
                        icon: Icons.queue_music_rounded,
                        iconColor: Colors.white,
                        colors: const [Color(0xFF581C87), Color(0xFF230F3A)],
                        selected: idx == 1,
                        onTap: () => _tabController.animateTo(1),
                      ),
                      const SizedBox(width: 10),
                      _buildKoleksiSummaryCard(
                        title: "Offline",
                        countText: "${libraryState.offlineSongs.length} Lagu",
                        icon: Icons.download_rounded,
                        iconColor: Colors.white,
                        colors: const [Color(0xFF1E3A8A), Color(0xFF0F172A)],
                        selected: idx == 2,
                        onTap: () => _tabController.animateTo(2),
                      ),
                    ],
                  );
                },
              ),
            ),

            // Baris Daftar Lagu + Search + Add Playlist + Putar Semua
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _tabController,
                      builder: (_, __) {
                        final labels = ["Daftar Lagu", "Daftar Playlist", "Lagu Offline"];
                        return Text(
                          labels[_tabController.index],
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: MaoneArtTheme.textPrimary(context),
                          ),
                        );
                      },
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.search_rounded, color: MaoneArtTheme.textPrimary(context), size: 22),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SearchScreen()),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.library_add_rounded, color: Color(0xFF1DB954), size: 22),
                    tooltip: "Import Playlist Spotify",
                    onPressed: _showSpotifyImportModal,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.playlist_add_rounded, color: MaoneArtTheme.textPrimary(context), size: 22),
                    tooltip: "Buat Playlist Baru",
                    onPressed: _showCreatePlaylistDialog,
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () {
                      final list = _tabController.index == 2
                          ? libraryState.offlineSongs
                          : libraryState.favorites;
                      if (list.isNotEmpty) {
                        ref.read(playerProvider).playSong(list.first, newQueue: list, index: 0);
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const PlayerScreen()),
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFFEC4899), Color(0xFF9333EA)]),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded, color: Colors.white, size: 17),
                          SizedBox(width: 4),
                          Text(
                            "Putar Semua",
                            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Tab View
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Favorites View
                  libraryState.favorites.isEmpty
                      ? Center(
                          child: Text(
                            "Belum ada lagu favorit.",
                            style: TextStyle(color: MaoneArtTheme.textSecondary(context)),
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.only(bottom: bottomPadding, top: 12),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 520,
                            mainAxisExtent: 78,
                            crossAxisSpacing: 0,
                            mainAxisSpacing: 0,
                          ),
                          itemCount: libraryState.favorites.length,
                          itemBuilder: (context, index) {
                            final song = libraryState.favorites[index];
                            final isPlaying = playerState.currentSong?.id == song.id;

                            return SongTile(
                              song: song,
                              isPlaying: isPlaying,
                              isFavorite: true,
                              onFavoriteTap: () {
                                ref.read(libraryProvider).toggleFavorite(song);
                              },
                              onPlaylistTap: () {
                                PlaylistPickerModal.show(context, ref, song);
                              },
                              onTap: () {
                                ref.read(playerProvider).playSong(
                                      song,
                                      newQueue: libraryState.favorites,
                                      index: index,
                                    );
                              },
                              onMoreTap: () async {
                                final confirm = await MaoneArtGlassModal.showConfirmModal(
                                  context: context,
                                  title: "Hapus dari Favorit?",
                                  message: "Apakah Anda yakin ingin menghapus '${song.title}' dari daftar favorit?",
                                  confirmText: "Hapus",
                                  cancelText: "Batal",
                                  icon: Icons.delete_outline,
                                  iconColor: Colors.redAccent,
                                );
                                if (confirm == true) {
                                  ref.read(libraryProvider).toggleFavorite(song);
                                }
                              },
                            );
                          },
                        ),

                  // Tab 2: Playlists View
                  libraryState.playlists.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.queue_music_rounded, size: 56, color: MaoneArtTheme.textSecondary(context).withOpacity(0.35)),
                              const SizedBox(height: 12),
                              Text(
                                "Belum ada playlist tersimpan.",
                                style: TextStyle(color: MaoneArtTheme.textSecondary(context)),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1DB954),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                onPressed: _showSpotifyImportModal,
                                icon: const Icon(Icons.library_music_rounded, size: 18),
                                label: const Text(
                                  "Import Playlist Spotify",
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(16, 12, 16, bottomPadding),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 420,
                            mainAxisExtent: 78,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 10,
                          ),
                          itemCount: libraryState.playlists.length,
                          itemBuilder: (context, index) {
                            final playlist = libraryState.playlists[index];
                            return Material(
                              color: MaoneArtTheme.cardBg(context),
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) => PlaylistDetailScreen(playlist: playlist),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: MaoneArtTheme.borderCol(context), width: 0.7),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 48,
                                        height: 48,
                                        decoration: BoxDecoration(
                                          color: MaoneArtTheme.accent(context).withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Icon(Icons.music_note_rounded, color: MaoneArtTheme.accent(context)),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              playlist.name,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 15,
                                                color: MaoneArtTheme.textPrimary(context),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        const SizedBox(height: 3),
                                        Text(
                                          "${playlist.songs.length} Lagu",
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: MaoneArtTheme.textSecondary(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                    onPressed: () async {
                                      final confirm = await MaoneArtGlassModal.showConfirmModal(
                                        context: context,
                                        title: "Hapus Playlist?",
                                        message: "Apakah Anda yakin ingin menghapus playlist '${playlist.name}'?",
                                        confirmText: "Hapus",
                                        cancelText: "Batal",
                                        icon: Icons.delete_forever,
                                        iconColor: Colors.redAccent,
                                      );
                                      if (confirm == true) {
                                        ref.read(libraryProvider).deletePlaylist(playlist.id);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                          },
                        ),

                  // Tab 3: Lagu Offline View (0s Delay Playback)
                  libraryState.offlineSongs.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.offline_pin_outlined, size: 56, color: MaoneArtTheme.textSecondary(context).withOpacity(0.35)),
                              const SizedBox(height: 12),
                              Text(
                                "Belum ada lagu tersimpan di memori HP.",
                                style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                "Lagu yang diputar atau diunduh akan otomatis\ntersimpan di sini untuk putar instan tanpa delay.",
                                textAlign: TextAlign.center,
                                style: TextStyle(color: MaoneArtTheme.textSecondary(context), fontSize: 12),
                              ),
                            ],
                          ),
                        )
                      : GridView.builder(
                          padding: EdgeInsets.only(bottom: bottomPadding, top: 12),
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 520,
                            mainAxisExtent: 78,
                            crossAxisSpacing: 0,
                            mainAxisSpacing: 0,
                          ),
                          itemCount: libraryState.offlineSongs.length,
                          itemBuilder: (context, index) {
                            final song = libraryState.offlineSongs[index];
                            final isPlaying = playerState.currentSong?.id == song.id;

                            return SongTile(
                              song: song,
                              isPlaying: isPlaying,
                              isFavorite: libraryState.isFavorite(song),
                              onFavoriteTap: () {
                                ref.read(libraryProvider).toggleFavorite(song);
                              },
                              onPlaylistTap: () {
                                PlaylistPickerModal.show(context, ref, song);
                              },
                              onTap: () {
                                ref.read(playerProvider).playSong(
                                      song,
                                      newQueue: libraryState.offlineSongs,
                                      index: index,
                                    );
                              },
                              onMoreTap: () async {
                                final confirm = await MaoneArtGlassModal.showConfirmModal(
                                  context: context,
                                  title: "Hapus Lagu Offline?",
                                  message: "Apakah Anda ingin menghapus '${song.title}' dari memori HP?",
                                  confirmText: "Hapus",
                                  cancelText: "Batal",
                                  icon: Icons.delete_outline,
                                  iconColor: Colors.redAccent,
                                );
                                if (confirm == true) {
                                  await ref.read(libraryProvider).deleteOfflineSong(song);
                                }
                              },
                            );
                          },
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKoleksiSummaryCard({
    required String title,
    required String countText,
    required IconData icon,
    required Color iconColor,
    required List<Color> colors,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: selected ? Colors.white.withOpacity(0.55) : Colors.white.withOpacity(0.12),
              width: selected ? 1.5 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: iconColor, size: 22),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                countText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withOpacity(0.75),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

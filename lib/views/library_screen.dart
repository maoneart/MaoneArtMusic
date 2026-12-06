import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_modal.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_picker_modal.dart';
import 'playlist_detail_screen.dart';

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

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final playerState = ref.watch(playerProvider);

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bottomPadding = isLandscape ? 85.0 : 160.0;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Header iOS Large Title + Create Button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Koleksi",
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      color: MaoneArtTheme.textPrimary(context),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.add_circle_outline_rounded, color: MaoneArtTheme.accent(context), size: 26),
                    tooltip: "Buat Playlist Baru",
                    onPressed: _showCreatePlaylistDialog,
                  ),
                ],
              ),
            ),

            // iOS Segmented Pill TabBar
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: MaoneArtTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: MaoneArtTheme.cardBg(context),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(MaoneArtTheme.isLight(context) ? 0.08 : 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: MaoneArtTheme.textPrimary(context),
                unselectedLabelColor: MaoneArtTheme.textSecondary(context),
                labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                tabs: const [
                  Tab(height: 34, text: "Favorit"),
                  Tab(height: 34, text: "Playlist"),
                  Tab(height: 34, text: "Offline"),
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
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/music_provider.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/song_tile.dart';
import '../widgets/playlist_picker_modal.dart';
import '../models/song.dart';
import '../models/artist.dart';
import '../models/album.dart';
import '../widgets/artist_bar.dart';
import '../widgets/maoneart_top_header.dart';
import 'artist_profile_screen.dart';
import 'album_detail_screen.dart';
import 'player_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  final String? initialQuery;
  final String? initialTab;

  const SearchScreen({
    Key? key,
    this.initialQuery,
    this.initialTab,
  }) : super(key: key);

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const String _historyKey = 'maoneart_music_search_history';
  final TextEditingController _searchController = TextEditingController();
  String _selectedTab = 'Semua'; // 'Semua', 'Lagu', 'Album', 'Artis'
  List<String> _searchHistory = [];

  final List<String> _quickCategories = [
    'Indonesian Hits',
    'Pop Terpopuler',
    'Lo-Fi Chill',
    'Anime OST',
    'Rock Classics',
    'K-Pop Top 50',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    if (widget.initialTab != null &&
        const ['Semua', 'Lagu', 'Album', 'Artis'].contains(widget.initialTab)) {
      _selectedTab = widget.initialTab!;
    }
    final q = widget.initialQuery?.trim();
    if (q != null && q.isNotEmpty) {
      _searchController.text = q;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _triggerSearch(q);
      });
    }
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_historyKey) ?? [];
      if (mounted) setState(() => _searchHistory = list);
    } catch (_) {}
  }

  Future<void> _saveHistoryQuery(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final updated = List<String>.from(_searchHistory)
      ..removeWhere((e) => e.toLowerCase() == clean.toLowerCase())
      ..insert(0, clean);
    if (updated.length > 10) updated.removeRange(10, updated.length);
    if (mounted) setState(() => _searchHistory = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, updated);
    } catch (_) {}
  }

  Future<void> _removeHistoryItem(String query) async {
    final updated = List<String>.from(_searchHistory)..remove(query);
    if (mounted) setState(() => _searchHistory = updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, updated);
    } catch (_) {}
  }

  Future<void> _clearAllHistory() async {
    if (mounted) setState(() => _searchHistory = []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyKey);
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _triggerSearch(String query) {
    final clean = query.replaceAll('*', '').trim();
    if (clean.isEmpty) return;
    _searchController.text = clean;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: clean.length),
    );
    setState(() {
      _selectedTab = 'Semua';
    });
    _saveHistoryQuery(clean);
    ref.read(musicProvider).search(clean);
  }

  Widget _buildAlbumCard(BuildContext context, Album album, {double size = 135}) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => AlbumDetailScreen(album: album),
          ),
        );
      },
      child: Container(
        width: size,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  CachedNetworkImage(
                    imageUrl: album.artworkUrl,
                    width: size,
                    height: size,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      width: size,
                      height: size,
                      color: Colors.white12,
                      child: const Icon(Icons.album_rounded, color: Colors.white38, size: 36),
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        album.type.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                          color: MaoneArtTheme.spotifyGreenBright,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              album.artist + (album.year != null ? " • ${album.year}" : ""),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final musicState = ref.watch(musicProvider);
    final playerState = ref.watch(playerProvider);
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      body: SafeArea(
        top: isLandscape,
        child: Column(
          children: [
            if (!isLandscape)
              MaoneArtTopHeader(
                bottomChild: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Cari",
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                            color: MaoneArtTheme.textPrimary(context),
                          ),
                        ),
                        Text(
                          "Temukan lagu, artis, dan album favoritmu",
                          style: TextStyle(
                            fontSize: 12.5,
                            color: MaoneArtTheme.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // iOS Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                children: [
                  if (Navigator.of(context).canPop())
                    IconButton(
                      icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: MaoneArtTheme.textPrimary(context)),
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        Navigator.of(context).pop();
                      },
                    ),
                  Expanded(
                    child: Container(
                      height: 44,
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
                              autofocus: false,
                              maxLines: 1,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.search,
                              style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 15),
                              decoration: InputDecoration(
                                hintText: "Artis, Lagu, atau Lirik",
                                hintStyle: TextStyle(color: MaoneArtTheme.textSecondary(context), fontSize: 15),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                suffixIcon: _searchController.text.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(Icons.cancel_rounded, size: 18, color: MaoneArtTheme.textSecondary(context)),
                                        onPressed: () {
                                          _searchController.clear();
                                          ref.read(musicProvider).clearSearch();
                                        },
                                      )
                                    : null,
                              ),
                              onChanged: (val) {
                                if (val.contains('\n')) {
                                  final clean = val.replaceAll('\n', '').replaceAll('*', '').trim();
                                  FocusScope.of(context).unfocus();
                                  _triggerSearch(clean);
                                  return;
                                }
                                final clean = val.replaceAll('*', '');
                                ref.read(musicProvider).onSearchQueryChanged(clean);
                              },
                              onSubmitted: (val) {
                                FocusScope.of(context).unfocus();
                                _triggerSearch(val);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Live Autocomplete Suggestions (As user types)
            if (musicState.suggestions.isNotEmpty && _searchController.text.isNotEmpty)
              Container(
                height: 42,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: musicState.suggestions.length,
                  itemBuilder: (context, index) {
                    final sug = musicState.suggestions[index];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ActionChip(
                        avatar: Icon(Icons.search_rounded, size: 16, color: MaoneArtTheme.accent(context)),
                        backgroundColor: MaoneArtTheme.cardBg(context),
                        side: BorderSide(color: MaoneArtTheme.borderCol(context)),
                        label: Text(
                          sug,
                          style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          _triggerSearch(sug);
                        },
                      ),
                    );
                  },
                ),
              ),

            // Tab Filter Chips (Semua | Lagu | Album | Artis)
            if (_searchController.text.isNotEmpty && !musicState.isSearching)
              Container(
                height: 38,
                margin: const EdgeInsets.only(bottom: 8),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _buildFilterChip('Semua'),
                    _buildFilterChip('Lagu', count: musicState.searchResults.length),
                    _buildFilterChip('Album', count: musicState.searchedAlbums.length),
                    _buildFilterChip('Artis', count: musicState.searchedArtists.length),
                  ],
                ),
              ),

            // Quick Trending Pills (when search is empty)
            if (_searchController.text.isEmpty)
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: _quickCategories.map((cat) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ActionChip(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        backgroundColor: MaoneArtTheme.cardBg(context),
                        side: BorderSide(color: MaoneArtTheme.borderCol(context)),
                        label: Text(
                          cat,
                          style: TextStyle(color: MaoneArtTheme.textPrimary(context), fontSize: 12.5, fontWeight: FontWeight.w500),
                        ),
                        onPressed: () {
                          FocusScope.of(context).unfocus();
                          _triggerSearch(cat);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

            // Results List
            Expanded(
              child: Builder(
                builder: (context) {
                  if (musicState.isSearching) {
                    return const Center(
                      child: CircularProgressIndicator(color: MaoneArtTheme.primaryCyan),
                    );
                  }
                  if (_searchController.text.isEmpty) {
                    if (_searchHistory.isNotEmpty) {
                      return ListView(
                        padding: EdgeInsets.fromLTRB(16, 12, 16, isLandscape ? 85 : 155),
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                "Pencarian Terakhir",
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: MaoneArtTheme.textPrimary(context),
                                ),
                              ),
                              TextButton(
                                onPressed: _clearAllHistory,
                                child: Text(
                                  "Hapus Semua",
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: MaoneArtTheme.accent(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ..._searchHistory.map((item) {
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                              dense: true,
                              leading: Icon(Icons.history_rounded, size: 20, color: MaoneArtTheme.textSecondary(context)),
                              title: Text(
                                item,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  color: MaoneArtTheme.textPrimary(context),
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(Icons.close_rounded, size: 19, color: MaoneArtTheme.textSecondary(context)),
                                onPressed: () => _removeHistoryItem(item),
                              ),
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                _triggerSearch(item);
                              },
                            );
                          }),
                        ],
                      );
                    }
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_rounded, size: 54, color: MaoneArtTheme.textSecondary(context).withOpacity(0.35)),
                          const SizedBox(height: 12),
                          Text(
                            "Cari Lagu, Artis, atau Album",
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: MaoneArtTheme.textPrimary(context)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "Ketik judul lagu atau nama penyanyi favoritmu",
                            style: TextStyle(fontSize: 12.5, color: MaoneArtTheme.textSecondary(context)),
                          ),
                        ],
                      ),
                    );
                  }

                  final hasAny = musicState.searchResults.isNotEmpty ||
                      musicState.searchedAlbums.isNotEmpty ||
                      musicState.searchedArtists.isNotEmpty;

                  if (!hasAny) {
                    return Center(
                      child: Text(
                        "Tidak ada hasil untuk '${_searchController.text}'",
                        style: TextStyle(color: Colors.white.withOpacity(0.6)),
                      ),
                    );
                  }

                  // Render based on selected tab
                  if (_selectedTab == 'Album') {
                    return _buildAlbumsOnlyView(musicState, isLandscape);
                  } else if (_selectedTab == 'Lagu') {
                    return _buildSongsOnlyView(musicState, playerState, isLandscape);
                  } else if (_selectedTab == 'Artis') {
                    return _buildArtistsOnlyView(musicState, isLandscape);
                  }

                  // Default: 'Semua' tab
                  return _buildUnifiedView(musicState, playerState, isLandscape);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String title, {int? count}) {
    final isSelected = _selectedTab == title;
    final accent = MaoneArtTheme.accent(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8.0),
      child: FilterChip(
        selected: isSelected,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
        backgroundColor: MaoneArtTheme.subtleFill(context),
        selectedColor: accent,
        side: BorderSide.none,
        label: Text(
          count != null && count > 0 ? "$title ($count)" : title,
          style: TextStyle(
            color: isSelected ? Colors.white : MaoneArtTheme.textPrimary(context),
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        onSelected: (_) {
          setState(() {
            _selectedTab = title;
          });
        },
      ),
    );
  }

  Widget _buildUnifiedView(
    dynamic musicState,
    dynamic playerState,
    bool isLandscape,
  ) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: isLandscape ? 85 : 160, top: 4),
      children: [
        // 1. Artis Spotlight
        if (musicState.searchedArtists.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Row(
              children: [
                Icon(Icons.person_outline_rounded, color: MaoneArtTheme.spotifyGreenBright, size: 18),
                SizedBox(width: 8),
                Text(
                  "Artis",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ],
            ),
          ),
          ...musicState.searchedArtists.take(2).map((artist) => ArtistBar(
                artist: artist,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => ArtistProfileScreen(artist: artist)),
                  );
                },
                onPlayTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => ArtistProfileScreen(artist: artist)),
                  );
                },
              )),
          const SizedBox(height: 10),
        ],

        // 2. Album & Playlist Carousel
        if (musicState.searchedAlbums.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Row(
              children: [
                const Icon(Icons.album_outlined, color: MaoneArtTheme.spotifyGreenBright, size: 18),
                const SizedBox(width: 8),
                const Text(
                  "Album & Kumpulan Lagu",
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(width: 6),
                Text(
                  "(${musicState.searchedAlbums.length})",
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 195,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              itemCount: musicState.searchedAlbums.length,
              itemBuilder: (context, idx) => _buildAlbumCard(context, musicState.searchedAlbums[idx]),
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 3. Lagu Terpopuler
        if (musicState.searchResults.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.music_note_rounded, color: MaoneArtTheme.primaryCyan, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      musicState.selectedArtist != null
                          ? "Lagu Populer ${musicState.selectedArtist!.name}"
                          : "Lagu Terpopuler",
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "(${musicState.searchResults.length})",
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    if (musicState.searchResults.isEmpty) return;
                    final shuffled = List<Song>.from(musicState.searchResults)..shuffle();
                    final firstSong = shuffled.first;
                    ref.read(playerProvider).playSong(
                          firstSong,
                          newQueue: [firstSong],
                          index: 0,
                        );
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const PlayerScreen()),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: MaoneArtTheme.spotifyGreen.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: MaoneArtTheme.spotifyGreenBright.withOpacity(0.4)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shuffle, size: 14, color: MaoneArtTheme.spotifyGreenBright),
                        SizedBox(width: 6),
                        Text(
                          "Putar Acak",
                          style: TextStyle(
                            color: MaoneArtTheme.spotifyGreenBright,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...List.generate(musicState.searchResults.length, (index) {
            final song = musicState.searchResults[index];
            final isPlaying = playerState.currentSong?.id == song.id;
            final isFav = ref.watch(libraryProvider).isFavorite(song);

            return SongTile(
              song: song,
              isPlaying: isPlaying,
              isFavorite: isFav,
              onFavoriteTap: () {
                ref.read(libraryProvider).toggleFavorite(song);
              },
              onPlaylistTap: () {
                PlaylistPickerModal.show(context, ref, song);
              },
              onTap: () {
                FocusScope.of(context).unfocus();
                ref.read(playerProvider).playSong(
                      song,
                      newQueue: [song],
                      index: 0,
                    );
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (context) => const PlayerScreen()),
                );
              },
            );
          }),
        ],
      ],
    );
  }

  Widget _buildAlbumsOnlyView(dynamic musicState, bool isLandscape) {
    if (musicState.searchedAlbums.isEmpty) {
      return const Center(
        child: Text("Tidak ada album ditemukan", style: TextStyle(color: Colors.white54)),
      );
    }

    return GridView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: isLandscape ? 85 : 160, left: 16, right: 16, top: 8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isLandscape ? 4 : 2,
        childAspectRatio: 0.74,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: musicState.searchedAlbums.length,
      itemBuilder: (context, index) {
        final album = musicState.searchedAlbums[index];
        return _buildAlbumCard(context, album, size: double.infinity);
      },
    );
  }

  Widget _buildSongsOnlyView(dynamic musicState, dynamic playerState, bool isLandscape) {
    if (musicState.searchResults.isEmpty) {
      return const Center(
        child: Text("Tidak ada lagu ditemukan", style: TextStyle(color: Colors.white54)),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Daftar Lagu (${musicState.searchResults.length})",
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  if (musicState.searchResults.isEmpty) return;
                  final shuffled = List<Song>.from(musicState.searchResults)..shuffle();
                  final firstSong = shuffled.first;
                  ref.read(playerProvider).playSong(
                        firstSong,
                        newQueue: [firstSong],
                        index: 0,
                      );
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const PlayerScreen()),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: MaoneArtTheme.spotifyGreen.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: MaoneArtTheme.spotifyGreenBright.withOpacity(0.4)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.shuffle, size: 14, color: MaoneArtTheme.spotifyGreenBright),
                      SizedBox(width: 6),
                      Text(
                        "Putar Acak",
                        style: TextStyle(
                          color: MaoneArtTheme.spotifyGreenBright,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.only(bottom: isLandscape ? 85 : 160, top: 4),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 520,
              mainAxisExtent: 78,
              crossAxisSpacing: 0,
              mainAxisSpacing: 0,
            ),
            itemCount: musicState.searchResults.length,
            itemBuilder: (context, index) {
              final song = musicState.searchResults[index];
              final isPlaying = playerState.currentSong?.id == song.id;
              final isFav = ref.watch(libraryProvider).isFavorite(song);

              return SongTile(
                song: song,
                isPlaying: isPlaying,
                isFavorite: isFav,
                onFavoriteTap: () {
                  ref.read(libraryProvider).toggleFavorite(song);
                },
                onPlaylistTap: () {
                  PlaylistPickerModal.show(context, ref, song);
                },
                onTap: () {
                  FocusScope.of(context).unfocus();
                  ref.read(playerProvider).playSong(
                        song,
                        newQueue: [song],
                        index: 0,
                      );
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const PlayerScreen()),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildArtistsOnlyView(dynamic musicState, bool isLandscape) {
    if (musicState.searchedArtists.isEmpty) {
      return const Center(
        child: Text("Tidak ada artis ditemukan", style: TextStyle(color: Colors.white54)),
      );
    }

    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: isLandscape ? 85 : 160, top: 4),
      itemCount: musicState.searchedArtists.length,
      itemBuilder: (context, index) {
        final artist = musicState.searchedArtists[index];
        return ArtistBar(
          artist: artist,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => ArtistProfileScreen(artist: artist)),
            );
          },
          onPlayTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => ArtistProfileScreen(artist: artist)),
            );
          },
        );
      },
    );
  }
}

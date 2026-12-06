import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:path_provider/path_provider.dart';
import '../models/artist.dart';
import '../providers/player_provider.dart';
import '../services/music_recap_service.dart';
import '../services/music_service.dart';
import '../theme/maoneart_theme.dart';
import 'artist_profile_screen.dart';
import 'player_screen.dart';

class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  static const MethodChannel _shareChannel = MethodChannel('com.maoneart.music/share');
  final GlobalKey _recapCardKey = GlobalKey();
  RecapSummary? _summary;
  bool _isLoading = true;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await MusicRecapService.instance.getSummary();
    if (mounted) {
      setState(() {
        _summary = s;
        _isLoading = false;
      });
    }
  }

  Future<void> _shareRecapImage() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await Future.delayed(const Duration(milliseconds: 50));
      final boundary = _recapCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw Exception('Canvas belum siap');
      final img = await boundary.toImage(pixelRatio: 3.0);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw Exception('Gagal render gambar');

      final dir = await getTemporaryDirectory();
      final outPath = '${dir.path}/maoneart_recap_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(outPath).writeAsBytes(bytes.buffer.asUint8List());

      await _shareChannel.invokeMethod('shareFile', {
        'path': outPath,
        'mimeType': 'image/png',
        'text': 'Rekap Musik Saya di MaoneArt Music 🎵',
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan rekap: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final topSong = (summary != null && summary.topSongs.isNotEmpty) ? summary.topSongs.first : null;
    final topArtist = (summary != null && summary.topArtists.isNotEmpty) ? summary.topArtists.first : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Rekap Musikmu"),
        actions: [
          if (summary != null && summary.totalPlays > 0)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFA243C),
                  foregroundColor: Colors.white,
                ),
                onPressed: _isSharing ? null : _shareRecapImage,
                icon: _isSharing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.ios_share_rounded, size: 17),
                label: const Text("Bagikan"),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : (summary == null || summary.totalPlays == 0)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_graph_rounded, size: 64, color: MaoneArtTheme.textSecondary(context)),
                        const SizedBox(height: 14),
                        Text(
                          "Belum ada data Rekap Musik.\nPutar beberapa lagu dulu untuk melihat statistikmu!",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: MaoneArtTheme.textSecondary(context), fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  children: [
                    // Shareable Recap Hero Card
                    RepaintBoundary(
                      key: _recapCardKey,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF4C1D95), Color(0xFF9D174D), Color(0xFF0F172A)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF9333EA).withOpacity(0.32),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  "MAONEART REKAP 2026",
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    "${summary.totalMinutes} Menit",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "${summary.totalPlays}",
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 38,
                                          fontWeight: FontWeight.w900,
                                          height: 1.0,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        "Total Lagu Diputar",
                                        style: TextStyle(color: Colors.white70, fontSize: 13),
                                      ),
                                    ],
                                  ),
                                ),
                                if (topSong != null)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: CachedNetworkImage(
                                      imageUrl: topSong.song.artworkUrl,
                                      width: 78,
                                      height: 78,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, __, ___) =>
                                          Container(width: 78, height: 78, color: Colors.white12),
                                    ),
                                  ),
                              ],
                            ),
                            if (topArtist != null) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.28),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.workspace_premium_rounded, color: Colors.amberAccent, size: 22),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            "Artis Terfavorit #1",
                                            style: TextStyle(color: Colors.white60, fontSize: 11),
                                          ),
                                          Text(
                                            topArtist.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      "${topArtist.playCount}x",
                                      style: const TextStyle(
                                        color: Colors.amberAccent,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),
                    Text(
                      "Top 5 Lagu Teratas",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: MaoneArtTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...List.generate(summary.topSongs.length, (i) {
                      final st = summary.topSongs[i];
                      final queue = summary.topSongs.map((e) => e.song).toList();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: MaoneArtTheme.cardBg(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: MaoneArtTheme.borderCol(context)),
                        ),
                        child: ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 22,
                                child: Text(
                                  "#${i + 1}",
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: i == 0 ? const Color(0xFFFA243C) : MaoneArtTheme.textSecondary(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: CachedNetworkImage(
                                  imageUrl: st.song.artworkUrl,
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      Container(width: 44, height: 44, color: MaoneArtTheme.subtleFill(context)),
                                ),
                              ),
                            ],
                          ),
                          title: Text(
                            MusicService.formatSongTitle(st.song.title),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: MaoneArtTheme.textPrimary(context),
                            ),
                          ),
                          subtitle: Text(
                            st.song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: MaoneArtTheme.textSecondary(context)),
                          ),
                          trailing: Text(
                            "${st.playCount}x",
                            style: const TextStyle(
                              color: Color(0xFFFA243C),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          onTap: () {
                            ref.read(playerProvider).playSong(st.song, newQueue: queue, index: i);
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const PlayerScreen()),
                            );
                          },
                        ),
                      );
                    }),

                    if (summary.topArtists.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        "Top Artis / Band",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...summary.topArtists.map((art) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: MaoneArtTheme.cardBg(context),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: MaoneArtTheme.borderCol(context)),
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              radius: 22,
                              backgroundImage: art.artworkUrl.isNotEmpty
                                  ? CachedNetworkImageProvider(art.artworkUrl)
                                  : null,
                              child: art.artworkUrl.isEmpty ? const Icon(Icons.person_rounded) : null,
                            ),
                            title: Text(
                              art.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: MaoneArtTheme.textPrimary(context),
                              ),
                            ),
                            subtitle: Text(
                              "${art.playCount} pemutaran",
                              style: TextStyle(fontSize: 12, color: MaoneArtTheme.textSecondary(context)),
                            ),
                            trailing: Icon(Icons.chevron_right_rounded, color: MaoneArtTheme.textSecondary(context)),
                            onTap: () async {
                              final found = await MusicService().searchArtists(art.name);
                              if (!context.mounted) return;
                              final artistObj = found.isNotEmpty
                                  ? found.first
                                  : Artist(id: art.name, name: art.name, avatarUrl: art.artworkUrl);
                              Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => ArtistProfileScreen(artist: artistObj)),
                              );
                            },
                          ),
                        );
                      }),
                    ],
                  ],
                ),
    );
  }
}

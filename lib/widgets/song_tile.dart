import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/song.dart';
import '../providers/library_provider.dart';
import '../theme/maoneart_theme.dart';
import 'glass_container.dart';
import 'app_artwork.dart';

class SongTile extends ConsumerWidget {
  final Song song;
  final bool isPlaying;
  final int? rank;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onFavoriteTap;
  final VoidCallback? onPlaylistTap;
  final VoidCallback? onMoreTap;

  const SongTile({
    Key? key,
    required this.song,
    this.isPlaying = false,
    this.rank,
    this.isFavorite = false,
    required this.onTap,
    this.onFavoriteTap,
    this.onPlaylistTap,
    this.onMoreTap,
  }) : super(key: key);

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Color _getRankColor(BuildContext context, int r) {
    if (r == 1) return const Color(0xFFFF9500); // iOS Gold/Orange
    if (r == 2) return const Color(0xFF8E8E93); // iOS Silver
    if (r == 3) return const Color(0xFFAC8E68); // Bronze
    return MaoneArtTheme.textSecondary(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOffline = ref.watch(libraryProvider.select((l) => l.isOffline(song)));
    final isLight = MaoneArtTheme.isLight(context);
    final accent = MaoneArtTheme.accent(context);
    final textPrimary = MaoneArtTheme.textPrimary(context);
    final textSecondary = MaoneArtTheme.textSecondary(context);

    final activeBorder = isPlaying
        ? Border.all(color: accent.withOpacity(0.55), width: 1.1)
        : Border.all(color: MaoneArtTheme.borderCol(context), width: 0.7);

    final activeBg = isPlaying
        ? (isLight ? accent.withOpacity(0.08) : accent.withOpacity(0.14))
        : MaoneArtTheme.cardBg(context);

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 16.0),
      child: Material(
        color: activeBg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: activeBorder,
            ),
            child: Row(
              children: [
                if (rank != null) ...[
                  SizedBox(
                    width: 26,
                    child: Center(
                      child: Text(
                        '$rank',
                        style: TextStyle(
                          fontSize: rank! <= 3 ? 15 : 13.5,
                          fontWeight: rank! <= 3 ? FontWeight.w800 : FontWeight.w600,
                          color: _getRankColor(context, rank!),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],

            // Track Artwork with Animated Dancing Equalizer Overlay
            Stack(
              children: [
                AppArtwork(
                  artworkUrl: song.artworkUrl,
                  width: 52,
                  height: 52,
                  borderRadius: 12,
                ),
                if (isPlaying)
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.48),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: MaoneArtTheme.primaryCyan.withOpacity(0.4),
                          width: 0.8,
                        ),
                      ),
                      child: const Center(
                        child: _PlayingAnimatedBars(),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 13),

            // Track Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (isOffline) ...[
                        const Icon(
                          Icons.offline_pin_rounded,
                          color: MaoneArtTheme.spotifyGreenBright,
                          size: 15,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                            letterSpacing: -0.2,
                            color: isPlaying ? accent : textPrimary,
                          ),
                        ),
                      ),
                      if (rank != null && rank! <= 3)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            "TOP",
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${song.artist} • ${song.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.0,
                      fontWeight: FontWeight.w400,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            if (onPlaylistTap != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: const EdgeInsets.all(4),
                icon: Icon(
                  Icons.playlist_add_rounded,
                  color: textSecondary,
                  size: 20,
                ),
                tooltip: "Tambah ke Playlist",
                onPressed: onPlaylistTap,
              ),

            if (onFavoriteTap != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: const EdgeInsets.all(4),
                icon: Icon(
                  isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: isFavorite ? MaoneArtTheme.iosPink : textSecondary,
                  size: 19,
                ),
                onPressed: onFavoriteTap,
              ),

            Container(
              margin: const EdgeInsets.only(left: 2, right: 2),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: MaoneArtTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _formatDuration(song.durationSeconds),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: textSecondary,
                ),
              ),
            ),

            if (onMoreTap != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                padding: const EdgeInsets.all(2),
                icon: Icon(Icons.more_horiz_rounded, color: textSecondary, size: 19),
                onPressed: onMoreTap,
              ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// Lightweight Animated Neon Equalizer Bars for Playing Song Artwork Overlay
class _PlayingAnimatedBars extends StatefulWidget {
  const _PlayingAnimatedBars({Key? key}) : super(key: key);

  @override
  State<_PlayingAnimatedBars> createState() => _PlayingAnimatedBarsState();
}

class _PlayingAnimatedBarsState extends State<_PlayingAnimatedBars>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.stop();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final val = _controller.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _bar(9 + val * 11),
            const SizedBox(width: 3),
            _bar(19 - val * 9),
            const SizedBox(width: 3),
            _bar(7 + val * 13),
          ],
        );
      },
    );
  }

  Widget _bar(double height) {
    return Container(
      width: 3.5,
      height: height.clamp(4.0, 20.0),
      decoration: BoxDecoration(
        color: MaoneArtTheme.primaryCyan,
        borderRadius: BorderRadius.circular(2),
        boxShadow: [
          BoxShadow(
            color: MaoneArtTheme.primaryCyan.withOpacity(0.8),
            blurRadius: 4,
          ),
        ],
      ),
    );
  }
}

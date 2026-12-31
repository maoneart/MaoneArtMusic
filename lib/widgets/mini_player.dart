import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../theme/maoneart_theme.dart';
import '../views/player_screen.dart';
import 'app_artwork.dart';
import 'neon_visualizer.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({Key? key}) : super(key: key);

  void _openPlayerScreen(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black45,
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (context, animation, secondaryAnimation) => const PlayerScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: const Cubic(0.22, 1.0, 0.36, 1.0),
            reverseCurve: Curves.easeInCubic,
          );
          final slide = Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved);
          return SlideTransition(
            position: slide,
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playerState = ref.watch(playerProvider);
    final song = playerState.currentSong;

    if (song == null) return const SizedBox.shrink();

    final isFavorite = ref.watch(libraryProvider.select((lib) => lib.isFavorite(song)));
    final durationMs = playerState.duration.inMilliseconds;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: GestureDetector(
          onTap: () => _openPlayerScreen(context),
          onVerticalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0) < -180) {
              _openPlayerScreen(context);
            }
          },
          onHorizontalDragEnd: (details) {
            if (details.primaryVelocity != null) {
              if (details.primaryVelocity! < -200) {
                ref.read(playerProvider).next();
              } else if (details.primaryVelocity! > 200) {
                ref.read(playerProvider).previous();
              }
            }
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                color: MaoneArtTheme.isLight(context)
                    ? Colors.white.withOpacity(0.92)
                    : const Color(0xFF1C1C1E).withOpacity(0.92),
                border: Border.all(
                  color: MaoneArtTheme.borderCol(context),
                  width: 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(MaoneArtTheme.isLight(context) ? 0.12 : 0.45),
                    blurRadius: 18,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        // Artwork
                        Hero(
                          tag: 'player_artwork',
                          child: AppArtwork(
                            artworkUrl: song.artworkUrl,
                            width: 44,
                            height: 44,
                            borderRadius: 22,
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Title & Artist (Spotify Style)
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                  letterSpacing: -0.2,
                                  color: MaoneArtTheme.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  if (playerState.isPlaying) ...[
                                    SizedBox(
                                      width: 14,
                                      height: 10,
                                      child: ValueListenableBuilder<Duration>(
                                        valueListenable: playerState.positionNotifier,
                                        builder: (context, pos, _) => NeonMiniVisualizerStrip(
                                          isPlaying: true,
                                          position: pos,
                                          barCount: 4,
                                          height: 10,
                                          glowColor: MaoneArtTheme.primaryCyan,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      song.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w400,
                                        color: MaoneArtTheme.textSecondary(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // Favorite Heart Button
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: isFavorite ? MaoneArtTheme.iosPink : MaoneArtTheme.textSecondary(context),
                            size: 21,
                          ),
                          onPressed: () {
                            ref.read(libraryProvider).toggleFavorite(song);
                          },
                        ),

                        // Play/Pause Control with sleek round container
                        Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: MaoneArtTheme.subtleFill(context),
                          ),
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            icon: playerState.isLoading
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.0,
                                      valueColor: AlwaysStoppedAnimation<Color>(MaoneArtTheme.textPrimary(context)),
                                    ),
                                  )
                                : Icon(
                                    playerState.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: MaoneArtTheme.textPrimary(context),
                                    size: 24,
                                  ),
                            onPressed: () {
                              ref.read(playerProvider).togglePlayPause();
                            },
                          ),
                        ),

                        // Next Track Control
                        IconButton(
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.skip_next_rounded, color: MaoneArtTheme.textSecondary(context), size: 26),
                          onPressed: () {
                            ref.read(playerProvider).next();
                          },
                        ),
                      ],
                    ),
                  ),

                  // Bottom Mini Gradient Progress Bar (isolated from full MiniPlayer rebuilds)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      height: 2.5,
                      color: Colors.white.withOpacity(0.08),
                      child: ValueListenableBuilder<Duration>(
                        valueListenable: playerState.positionNotifier,
                        builder: (context, pos, _) {
                          final double progress = (durationMs > 0)
                              ? (pos.inMilliseconds / durationMs).clamp(0.0, 1.0)
                              : 0.0;
                          return Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: progress,
                              child: Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [MaoneArtTheme.primaryCyan, MaoneArtTheme.primaryPurple],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

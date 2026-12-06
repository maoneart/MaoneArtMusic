import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../models/lyric_line.dart';
import '../theme/maoneart_theme.dart';

class SyncedLyricsView extends StatefulWidget {
  final List<LyricLine> lyrics;
  final String? plainLyrics;
  final Duration currentPosition;
  final ValueChanged<Duration> onSeek;
  final bool isLoading;

  const SyncedLyricsView({
    Key? key,
    required this.lyrics,
    this.plainLyrics,
    required this.currentPosition,
    required this.onSeek,
    this.isLoading = false,
  }) : super(key: key);

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

const double _kLyricLineHeight = 82.0;

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  late final ScrollController _scrollController;
  int _lastActiveIndex = -1;
  bool _userIsScrolling = false;
  DateTime _lastUserScrollTime = DateTime.now();
  bool _hasInitiallyScrolled = false;

  @override
  void initState() {
    super.initState();
    final activeIndex = _calculateActiveIndex();
    final initialOffset = (activeIndex > 0 && widget.lyrics.isNotEmpty)
        ? (activeIndex * _kLyricLineHeight)
        : 0.0;
    _scrollController = ScrollController(initialScrollOffset: initialOffset);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialJumpToCurrentLine();
    });
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.lyrics.isNotEmpty) {
      if (!_hasInitiallyScrolled || oldWidget.lyrics.isEmpty) {
        _initialJumpToCurrentLine();
      } else {
        _checkAndScrollToActiveLine();
      }
    }
  }

  void _initialJumpToCurrentLine() {
    if (!mounted || widget.lyrics.isEmpty) return;
    final int activeIndex = _calculateActiveIndex();
    if (activeIndex >= 0 && activeIndex < widget.lyrics.length) {
      _lastActiveIndex = activeIndex;
      final double targetOffset = activeIndex * _kLyricLineHeight;
      if (_scrollController.hasClients) {
        final maxScroll = _scrollController.position.maxScrollExtent;
        if (maxScroll > 0) {
          final double clampedOffset = targetOffset.clamp(0.0, maxScroll);
          _scrollController.jumpTo(clampedOffset);
          _hasInitiallyScrolled = true;
        } else {
          _scrollController.jumpTo(targetOffset);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && !_hasInitiallyScrolled) {
              _initialJumpToCurrentLine();
            }
          });
        }
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_hasInitiallyScrolled) {
            _initialJumpToCurrentLine();
          }
        });
      }
    }
  }

  void _checkAndScrollToActiveLine() {
    final int activeIndex = _calculateActiveIndex();
    if (activeIndex != _lastActiveIndex) {
      _lastActiveIndex = activeIndex;

      // Jika user sedang manual scroll dalam 2.5 detik terakhir, tunda auto-scroll
      final isRecentlyScrolled = DateTime.now().difference(_lastUserScrollTime).inMilliseconds < 2500;
      if (!_userIsScrolling && !isRecentlyScrolled && activeIndex >= 0 && activeIndex < widget.lyrics.length) {
        _animateScroll(activeIndex);
      }
    }
  }

  int _calculateActiveIndex() {
    if (widget.lyrics.isEmpty) return -1;
    int idx = -1;
    for (int i = 0; i < widget.lyrics.length; i++) {
      if (widget.currentPosition >= widget.lyrics[i].timestamp - const Duration(milliseconds: 50)) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  void _animateScroll(int index) {
    if (index < 0 || index >= widget.lyrics.length) return;
    if (!_scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _animateScroll(index);
        }
      });
      return;
    }
    final double targetOffset = index * _kLyricLineHeight;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final double clampedOffset = maxScroll > 0 ? targetOffset.clamp(0.0, maxScroll) : targetOffset;

    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: MaoneArtTheme.primaryCyan),
            SizedBox(height: 14),
            Text(
              "Mencari lirik lagu...",
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (widget.lyrics.isEmpty) {
      if (widget.plainLyrics != null && widget.plainLyrics!.trim().isNotEmpty) {
        return ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.0, 0.08, 0.90, 1.0],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
            child: Text(
              widget.plainLyrics!,
              textAlign: TextAlign.left,
              style: TextStyle(
                fontSize: 17,
                height: 1.85,
                letterSpacing: -0.2,
                color: Colors.white.withOpacity(0.92),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      }

      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lyrics_outlined, size: 48, color: Colors.white30),
            SizedBox(height: 12),
            Text(
              "Lirik sinkron belum tersedia untuk lagu ini",
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
          ],
        ),
      );
    }

    final int activeIndex = _calculateActiveIndex();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Menggunakan constraints.maxHeight aktual dari wadah lirik, BUKAN tinggi layar penuh HP
        final double containerHeight = constraints.maxHeight;
        final double topBottomPadding = ((containerHeight / 2) - (_kLyricLineHeight / 2)).clamp(16.0, 500.0);

        return ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.white,
              Colors.white,
              Colors.transparent,
            ],
            stops: [0.0, 0.12, 0.86, 1.0],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: NotificationListener<UserScrollNotification>(
            onNotification: (notification) {
              _userIsScrolling = notification.direction != ScrollDirection.idle;
              _lastUserScrollTime = DateTime.now();
              return false;
            },
            child: ListView.builder(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              itemExtent: _kLyricLineHeight,
              padding: EdgeInsets.symmetric(
                vertical: topBottomPadding,
                horizontal: 8,
              ),
              itemCount: widget.lyrics.length,
              itemBuilder: (context, index) {
                final line = widget.lyrics[index];
                final isActive = index == activeIndex;
                final isPast = index < activeIndex;
                final isLong = line.text.length > 42;
                final isVeryLong = line.text.length > 72;
                final double activeFontSize = isVeryLong ? 15.5 : (isLong ? 18.0 : 21.0);
                final double inactiveFontSize = isVeryLong ? 13.5 : (isLong ? 15.0 : 16.5);

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    widget.onSeek(line.timestamp);
                    _lastActiveIndex = index;
                    _animateScroll(index);
                  },
                  child: Container(
                    height: _kLyricLineHeight,
                    alignment: Alignment.centerLeft,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6.0, horizontal: 12.0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: isActive
                            ? Colors.white.withOpacity(0.08)
                            : Colors.transparent,
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontSize: isActive ? activeFontSize : inactiveFontSize,
                          fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                          height: 1.25,
                          letterSpacing: isActive ? -0.3 : -0.1,
                          color: isActive
                              ? Colors.white
                              : isPast
                                  ? Colors.white.withOpacity(0.30)
                                  : Colors.white.withOpacity(0.54),
                        ),
                        child: Text(
                          line.text,
                          textAlign: TextAlign.left,
                          maxLines: 4,
                          softWrap: true,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

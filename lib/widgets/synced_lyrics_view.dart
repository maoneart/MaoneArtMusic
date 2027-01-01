import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/lyric_line.dart';
import '../theme/maoneart_theme.dart';

class SyncedLyricsView extends StatefulWidget {
  final List<LyricLine> lyrics;
  final String? plainLyrics;
  final Duration currentPosition;
  final ValueChanged<Duration> onSeek;
  final bool isLoading;
  final VoidCallback? onRetry;

  const SyncedLyricsView({
    Key? key,
    required this.lyrics,
    this.plainLyrics,
    required this.currentPosition,
    required this.onSeek,
    this.isLoading = false,
    this.onRetry,
  }) : super(key: key);

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

const double _kLyricLineHeight = 84.0;
const String _kWordByWordPrefKey = 'maoneart_lyrics_word_by_word';

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  late final ScrollController _scrollController;
  int _lastActiveIndex = -1;
  bool _userIsScrolling = false;
  DateTime _lastUserScrollTime = DateTime.now();
  bool _hasInitiallyScrolled = false;
  bool _wordByWordMode = true;

  @override
  void initState() {
    super.initState();
    _loadKaraokePref();
    final activeIndex = _calculateActiveIndex();
    final initialOffset = (activeIndex > 0 && widget.lyrics.isNotEmpty)
        ? (activeIndex * _kLyricLineHeight)
        : 0.0;
    _scrollController = ScrollController(initialScrollOffset: initialOffset);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialJumpToCurrentLine();
    });
  }

  Future<void> _loadKaraokePref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_kWordByWordPrefKey);
      if (saved != null && mounted && saved != _wordByWordMode) {
        setState(() => _wordByWordMode = saved);
      }
    } catch (_) {}
  }

  Future<void> _toggleWordByWord() async {
    final next = !_wordByWordMode;
    setState(() => _wordByWordMode = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kWordByWordPrefKey, next);
    } catch (_) {}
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

      final isRecentlyScrolled =
          DateTime.now().difference(_lastUserScrollTime).inMilliseconds < 2500;
      if (!_userIsScrolling &&
          !isRecentlyScrolled &&
          activeIndex >= 0 &&
          activeIndex < widget.lyrics.length) {
        _animateScroll(activeIndex);
      }
    }
  }

  int _calculateActiveIndex() {
    if (widget.lyrics.isEmpty) return -1;
    int idx = -1;
    for (int i = 0; i < widget.lyrics.length; i++) {
      if (widget.currentPosition >=
          widget.lyrics[i].timestamp - const Duration(milliseconds: 50)) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  /// Menghitung progres halus (0.0 .. 1.0) dalam baris lirik aktif
  /// untuk efek sapuan karaoke per kata ala ytm-rs.
  double _calculateLineProgress(int activeIndex) {
    if (activeIndex < 0 || activeIndex >= widget.lyrics.length) return 0.0;
    final currentLine = widget.lyrics[activeIndex];
    final startMs = currentLine.timestamp.inMilliseconds;
    int endMs;
    if (activeIndex + 1 < widget.lyrics.length) {
      endMs = widget.lyrics[activeIndex + 1].timestamp.inMilliseconds;
      // Batasi durasi maksimal sapuan agar jeda instrumental panjang tidak melambat ekstrem
      final diff = endMs - startMs;
      if (diff > 6500) {
        endMs = startMs + 6500;
      } else if (diff < 600) {
        endMs = startMs + 600;
      }
    } else {
      endMs = startMs + 4200;
    }

    final posMs = widget.currentPosition.inMilliseconds;
    final raw = (posMs - startMs) / (endMs - startMs);
    return raw.clamp(0.0, 1.0);
  }

  Widget _buildWordByWordText({
    required String text,
    required double fontSize,
    required double progress,
    required Color accentColor,
  }) {
    final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length <= 1) {
      return Text(
        text,
        textAlign: TextAlign.left,
        maxLines: 4,
        softWrap: true,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          height: 1.25,
          letterSpacing: -0.3,
          color: Colors.white,
        ),
      );
    }

    // Bobot durasi tiap kata proporsional terhadap panjang karakter (+ bobot jeda spasi)
    final weights = words.map((w) => w.length + 1.5).toList();
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);
    double cursor = 0.0;

    final spans = <InlineSpan>[];
    for (int i = 0; i < words.length; i++) {
      final word = words[i];
      final startFrac = cursor / totalWeight;
      cursor += weights[i];
      final endFrac = cursor / totalWeight;

      final wordProg = ((progress - startFrac) / (endFrac - startFrac)).clamp(0.0, 1.0);
      final isSung = wordProg >= 0.92;
      final isCurrentWord = wordProg > 0.02 && wordProg < 0.92;

      final Color wordColor = isSung
          ? Colors.white
          : isCurrentWord
              ? Color.lerp(accentColor, Colors.white, wordProg) ?? Colors.white
              : Colors.white.withOpacity(0.42);

      spans.add(
        TextSpan(
          text: i == words.length - 1 ? word : '$word ',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isSung || isCurrentWord ? FontWeight.w800 : FontWeight.w700,
            height: 1.25,
            letterSpacing: -0.3,
            color: wordColor,
            shadows: isCurrentWord
                ? [
                    Shadow(
                      color: accentColor.withOpacity(0.55),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
        ),
      );
    }

    return RichText(
      textAlign: TextAlign.left,
      maxLines: 4,
      softWrap: true,
      text: TextSpan(children: spans),
    );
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
    final double clampedOffset =
        maxScroll > 0 ? targetOffset.clamp(0.0, maxScroll) : targetOffset;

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
    final accentColor = MaoneArtTheme.accent(context);

    if (widget.isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: accentColor),
            const SizedBox(height: 14),
            const Text(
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

      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lyrics_outlined, size: 48, color: Colors.white30),
            const SizedBox(height: 12),
            const Text(
              "Lirik belum tersedia untuk lagu ini",
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
            if (widget.onRetry != null) ...[
              const SizedBox(height: 16),
              InkWell(
                onTap: widget.onRetry,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded, color: Colors.white, size: 16),
                      SizedBox(width: 6),
                      Text(
                        "Cari Ulang Lirik",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final int activeIndex = _calculateActiveIndex();
    final double activeLineProgress = _calculateLineProgress(activeIndex);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double containerHeight = constraints.maxHeight;
        final double topBottomPadding =
            ((containerHeight / 2) - (_kLyricLineHeight / 2)).clamp(16.0, 500.0);

        return Stack(
          children: [
            ShaderMask(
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
                    final double activeFontSize =
                        isVeryLong ? 15.5 : (isLong ? 18.0 : 21.0);
                    final double inactiveFontSize =
                        isVeryLong ? 13.5 : (isLong ? 15.0 : 16.5);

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
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                              vertical: 6.0, horizontal: 12.0),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: isActive
                                ? accentColor.withOpacity(0.14)
                                : Colors.transparent,
                            border: isActive
                                ? Border.all(
                                    color: accentColor.withOpacity(0.28),
                                    width: 0.8,
                                  )
                                : null,
                          ),
                          child: isActive && _wordByWordMode
                              ? _buildWordByWordText(
                                  text: line.text,
                                  fontSize: activeFontSize,
                                  progress: activeLineProgress,
                                  accentColor: accentColor,
                                )
                              : AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  style: TextStyle(
                                    fontSize: isActive
                                        ? activeFontSize
                                        : inactiveFontSize,
                                    fontWeight: isActive
                                        ? FontWeight.w800
                                        : FontWeight.w600,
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
            ),
            // Pill Toggle Mode Karaoke Per Kata <-> Per Baris ala ytm-rs
            Positioned(
              top: 4,
              right: 8,
              child: GestureDetector(
                onTap: _toggleWordByWord,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _wordByWordMode
                        ? accentColor.withOpacity(0.22)
                        : Colors.white.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _wordByWordMode
                          ? accentColor.withOpacity(0.55)
                          : Colors.white.withOpacity(0.18),
                      width: 0.9,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _wordByWordMode
                            ? Icons.auto_awesome_rounded
                            : Icons.subject_rounded,
                        size: 12,
                        color: _wordByWordMode ? Colors.white : Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _wordByWordMode ? "Per Kata" : "Per Baris",
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: _wordByWordMode ? Colors.white : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

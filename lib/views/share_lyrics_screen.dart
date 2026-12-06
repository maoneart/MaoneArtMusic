import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../models/lyric_line.dart';
import '../models/song.dart';
import '../services/music_service.dart';
import '../theme/maoneart_theme.dart';

class ShareLyricsScreen extends StatefulWidget {
  final Song song;
  final List<LyricLine> parsedLyrics;
  final String? plainLyrics;

  const ShareLyricsScreen({
    Key? key,
    required this.song,
    required this.parsedLyrics,
    this.plainLyrics,
  }) : super(key: key);

  @override
  State<ShareLyricsScreen> createState() => _ShareLyricsScreenState();
}

class _ShareLyricsScreenState extends State<ShareLyricsScreen> {
  static const MethodChannel _shareChannel = MethodChannel('com.maoneart.music/share');
  final GlobalKey _cardBoundaryKey = GlobalKey();

  late List<String> _allLines;
  final Set<int> _selectedIndices = {0, 1, 2};

  String _ratio = '1:1'; // '1:1', '4:5', '9:16', '16:9'
  String _bgStyle = 'Kaca'; // 'Kaca', 'Polos', 'Buram', 'Gradasi'
  String _fontFamily = 'Sans'; // 'Sans', 'Serif', 'Mono', 'Rounded'
  FontWeight _fontWeight = FontWeight.w700;
  bool _isVideoMode = false;
  bool _isExporting = false;

  // Word-by-word animation state for Video preview
  Timer? _wordTimer;
  int _visibleWordCount = 999;

  @override
  void initState() {
    super.initState();
    if (widget.parsedLyrics.isNotEmpty) {
      _allLines = widget.parsedLyrics.map((e) => e.text.trim()).where((t) => t.isNotEmpty).toList();
    } else if (widget.plainLyrics != null && widget.plainLyrics!.trim().isNotEmpty) {
      _allLines = widget.plainLyrics!
          .split('\n')
          .map((e) => e.trim())
          .where((t) => t.isNotEmpty)
          .toList();
    } else {
      _allLines = ['Lirik belum tersedia untuk lagu ini.'];
    }
    _selectedIndices.removeWhere((i) => i >= _allLines.length);
    if (_selectedIndices.isEmpty && _allLines.isNotEmpty) {
      _selectedIndices.add(0);
    }
  }

  @override
  void dispose() {
    _wordTimer?.cancel();
    super.dispose();
  }

  List<String> get _selectedLines {
    final sorted = _selectedIndices.toList()..sort();
    return sorted.map((i) => _allLines[i]).toList();
  }

  double get _aspectRatioValue {
    switch (_ratio) {
      case '4:5':
        return 4 / 5;
      case '9:16':
        return 9 / 16;
      case '16:9':
        return 16 / 9;
      default:
        return 1.0;
    }
  }

  TextStyle _buildLyricTextStyle(double fontSize, Color color) {
    final base = TextStyle(
      fontSize: fontSize,
      fontWeight: _fontWeight,
      height: 1.32,
      color: color,
    );
    switch (_fontFamily) {
      case 'Serif':
        return GoogleFonts.playfairDisplay(textStyle: base);
      case 'Mono':
        return GoogleFonts.jetBrainsMono(textStyle: base);
      case 'Rounded':
        return GoogleFonts.nunito(textStyle: base);
      default:
        return GoogleFonts.plusJakartaSans(textStyle: base);
    }
  }

  void _startWordPreviewAnimation() {
    _wordTimer?.cancel();
    final totalWords = _selectedLines.join(' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    if (totalWords <= 0) return;
    setState(() => _visibleWordCount = 1);
    _wordTimer = Timer.periodic(const Duration(milliseconds: 260), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_visibleWordCount >= totalWords) {
        timer.cancel();
      } else {
        setState(() => _visibleWordCount++);
      }
    });
  }

  Future<void> _exportAndShare() async {
    if (_isExporting || _selectedLines.isEmpty) return;
    setState(() => _isExporting = true);

    try {
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final cleanTitle = MusicService.formatSongTitle(widget.song.title);

      if (!_isVideoMode) {
        // Export high-res PNG from RepaintBoundary
        await Future.delayed(const Duration(milliseconds: 60));
        final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) throw Exception('Canvas belum siap');
        final image = await boundary.toImage(pixelRatio: 3.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData == null) throw Exception('Gagal render PNG');

        final outPath = '${dir.path}/maoneart_lyric_$ts.png';
        await File(outPath).writeAsBytes(byteData.buffer.asUint8List());

        await _shareChannel.invokeMethod('shareFile', {
          'path': outPath,
          'mimeType': 'image/png',
          'text': '$cleanTitle — ${widget.song.artist} (via MaoneArt Music)',
        });
      } else {
        // Download artwork temporarily for native MediaCodec MP4 background
        String? artPath;
        if (widget.song.artworkUrl.isNotEmpty) {
          try {
            final res = await http.get(Uri.parse(widget.song.artworkUrl)).timeout(const Duration(seconds: 4));
            if (res.statusCode == 200) {
              artPath = '${dir.path}/art_$ts.jpg';
              await File(artPath).writeAsBytes(res.bodyBytes);
            }
          } catch (_) {}
        }

        final outPath = '${dir.path}/maoneart_lyric_$ts.mp4';
        final weightInt = switch (_fontWeight) {
          FontWeight.w400 => 400,
          FontWeight.w500 => 500,
          FontWeight.w900 => 900,
          _ => 700,
        };

        final ok = await _shareChannel.invokeMethod<bool>('exportLyricVideo', {
          'lines': _selectedLines,
          'title': cleanTitle,
          'artist': widget.song.artist,
          'ratio': _ratio,
          'bgStyle': _bgStyle,
          'fontFamily': _fontFamily,
          'fontWeight': weightInt,
          'artworkPath': artPath,
          'outPath': outPath,
        });

        if (ok == true) {
          await _shareChannel.invokeMethod('shareFile', {
            'path': outPath,
            'mimeType': 'video/mp4',
            'text': '$cleanTitle — ${widget.song.artist} (via MaoneArt Music)',
          });
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Gagal mengekspor video lirik di perangkat ini.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan lirik: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _buildWordAnimatedLyrics() {
    final lines = _selectedLines;
    int remaining = _isVideoMode ? _visibleWordCount : 999999;

    final List<Widget> children = [];
    for (final line in lines) {
      final words = line.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final List<InlineSpan> spans = [];
      for (int i = 0; i < words.length; i++) {
        final visible = remaining > 0;
        if (visible) remaining--;
        spans.add(
          TextSpan(
            text: '${words[i]}${i < words.length - 1 ? ' ' : ''}',
            style: _buildLyricTextStyle(
              _ratio == '16:9' ? 16 : 19,
              visible ? Colors.white : Colors.white.withOpacity(0.16),
            ),
          ),
        );
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: RichText(text: TextSpan(children: spans)),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _buildCardPreview() {
    final cleanTitle = MusicService.formatSongTitle(widget.song.title);

    Widget bgLayer() {
      switch (_bgStyle) {
        case 'Polos':
          return Container(color: const Color(0xFF11131A));
        case 'Gradasi':
          return Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4C1D95), Color(0xFF9D174D), Color(0xFF0F172A)],
              ),
            ),
          );
        default:
          return Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: widget.song.artworkUrl,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Container(color: const Color(0xFF1A102B)),
              ),
              BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: Container(color: Colors.black.withOpacity(0.45)),
              ),
            ],
          );
      }
    }

    final innerContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: CachedNetworkImage(
                imageUrl: widget.song.artworkUrl,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => Container(width: 40, height: 40, color: Colors.white12),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cleanTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    widget.song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Flexible(child: SingleChildScrollView(child: _buildWordAnimatedLyrics())),
        const SizedBox(height: 12),
        Text(
          "MaoneArt Music",
          style: TextStyle(
            color: Colors.white.withOpacity(0.65),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );

    return RepaintBoundary(
      key: _cardBoundaryKey,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: _aspectRatioValue,
          child: Stack(
            fit: StackFit.expand,
            children: [
              bgLayer(),
              Padding(
                padding: const EdgeInsets.all(18),
                child: _bgStyle == 'Kaca'
                    ? Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withOpacity(0.28)),
                        ),
                        child: innerContent,
                      )
                    : innerContent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = const Color(0xFFFA243C);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Bagikan Lirik"),
        actions: [
          if (_isVideoMode)
            IconButton(
              icon: const Icon(Icons.replay_rounded),
              tooltip: "Putar Ulang Animasi",
              onPressed: _startWordPreviewAnimation,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
              onPressed: _isExporting ? null : _exportAndShare,
              icon: _isExporting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Icon(_isVideoMode ? Icons.movie_creation_rounded : Icons.ios_share_rounded, size: 17),
              label: Text(_isExporting ? "Memproses..." : (_isVideoMode ? "Bagikan Video" : "Bagikan Gambar")),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live Preview Area
          Expanded(
            flex: 5,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Colors.black.withOpacity(0.22),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 330, maxWidth: 340),
                  child: _buildCardPreview(),
                ),
              ),
            ),
          ),

          // Controls Area
          Expanded(
            flex: 5,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                // Mode Gambar vs Video (Kata demi Kata)
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text("Gambar PNG")),
                        selected: !_isVideoMode,
                        selectedColor: accent,
                        labelStyle: TextStyle(
                          color: !_isVideoMode ? Colors.white : MaoneArtTheme.textPrimary(context),
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) {
                          _wordTimer?.cancel();
                          setState(() {
                            _isVideoMode = false;
                            _visibleWordCount = 999999;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text("Video (Kata demi Kata)")),
                        selected: _isVideoMode,
                        selectedColor: accent,
                        labelStyle: TextStyle(
                          color: _isVideoMode ? Colors.white : MaoneArtTheme.textPrimary(context),
                          fontWeight: FontWeight.w700,
                        ),
                        onSelected: (_) {
                          setState(() => _isVideoMode = true);
                          _startWordPreviewAnimation();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                _sectionLabel("Rasio"),
                _chipRow(['1:1', '4:5', '9:16', '16:9'], _ratio, (v) => setState(() => _ratio = v), accent),
                const SizedBox(height: 10),

                _sectionLabel("Latar Belakang"),
                _chipRow(['Kaca', 'Polos', 'Buram', 'Gradasi'], _bgStyle, (v) => setState(() => _bgStyle = v), accent),
                const SizedBox(height: 10),

                _sectionLabel("Jenis Huruf"),
                _chipRow(['Sans', 'Serif', 'Mono', 'Rounded'], _fontFamily, (v) => setState(() => _fontFamily = v), accent),
                const SizedBox(height: 10),

                _sectionLabel("Ketebalan Huruf"),
                _chipRow(
                  ['Normal', 'Medium', 'Bold', 'ExtraBold'],
                  switch (_fontWeight) {
                    FontWeight.w400 => 'Normal',
                    FontWeight.w500 => 'Medium',
                    FontWeight.w900 => 'ExtraBold',
                    _ => 'Bold',
                  },
                  (v) => setState(() {
                    _fontWeight = switch (v) {
                      'Normal' => FontWeight.w400,
                      'Medium' => FontWeight.w500,
                      'ExtraBold' => FontWeight.w900,
                      _ => FontWeight.w700,
                    };
                  }),
                  accent,
                ),
                const SizedBox(height: 12),

                _sectionLabel("Pilih Baris Lirik (Maks 5 Baris)"),
                const SizedBox(height: 6),
                ...List.generate(_allLines.length, (i) {
                  final sel = _selectedIndices.contains(i);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: sel ? accent.withOpacity(0.14) : MaoneArtTheme.subtleFill(context),
                      borderRadius: BorderRadius.circular(10),
                      border: sel ? Border.all(color: accent.withOpacity(0.6)) : null,
                    ),
                    child: ListTile(
                      dense: true,
                      title: Text(
                        _allLines[i],
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
                      trailing: Icon(
                        sel ? Icons.check_circle_rounded : Icons.circle_outlined,
                        color: sel ? accent : MaoneArtTheme.textSecondary(context),
                        size: 20,
                      ),
                      onTap: () {
                        setState(() {
                          if (sel && _selectedIndices.length > 1) {
                            _selectedIndices.remove(i);
                          } else if (!sel && _selectedIndices.length < 5) {
                            _selectedIndices.add(i);
                          }
                        });
                        if (_isVideoMode) _startWordPreviewAnimation();
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: MaoneArtTheme.textSecondary(context),
        ),
      ),
    );
  }

  Widget _chipRow(List<String> items, String current, ValueChanged<String> onPick, Color accent) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: items.map((item) {
          final sel = item == current;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(item),
              selected: sel,
              selectedColor: accent,
              backgroundColor: MaoneArtTheme.subtleFill(context),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: sel ? Colors.white : MaoneArtTheme.textPrimary(context),
              ),
              side: BorderSide.none,
              onSelected: (_) => onPick(item),
            ),
          );
        }).toList(),
      ),
    );
  }
}

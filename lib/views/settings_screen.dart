import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../providers/theme_provider.dart';
import '../services/storage_service.dart';
import '../services/youtube_audio_extractor.dart';
import '../services/audio_cache_service.dart';
import '../services/audio_dsp_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_modal.dart';
import '../widgets/equalizer_modal.dart';
import '../widgets/maoneart_top_header.dart';
import 'about_screen.dart';
import 'recap_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _audioQuality = 'Tinggi (320kbps)';
  String _cacheSizeText = 'Memuat...';

  double _cacheRatio = 0.0;

  @override
  void initState() {
    super.initState();
    _refreshCacheSize();
  }

  Future<void> _refreshCacheSize() async {
    try {
      final bytes = await AudioCacheService.instance.getTotalCacheSizeBytes();
      final mb = bytes / (1024 * 1024);
      if (mounted) {
        setState(() {
          _cacheRatio = (mb / 500.0).clamp(0.0, 1.0);
          if (mb < 1.0) {
            _cacheSizeText = '${(bytes / 1024).toStringAsFixed(1)} KB / 500 MB Maks';
          } else {
            _cacheSizeText = '${mb.toStringAsFixed(1)} MB / 500 MB Maks';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _cacheRatio = 0.0;
          _cacheSizeText = '0 MB / 500 MB Maks';
        });
      }
    }
  }

  void _showAccentThemeModal() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final themeState = ref.watch(themeProvider);
            final currentId = themeState.accentId;
            final isLight = MaoneArtTheme.isLight(context);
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
                      color: isLight
                          ? Colors.white.withOpacity(0.95)
                          : const Color(0xFF141927).withOpacity(0.94),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isLight
                            ? Colors.black.withOpacity(0.08)
                            : Colors.white.withOpacity(0.16),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: themeState.currentAccent.primary.withOpacity(0.16),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.color_lens_rounded,
                                color: themeState.currentAccent.primary,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Tema Aksen (12 Preset)",
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: MaoneArtTheme.textPrimary(context),
                                    ),
                                  ),
                                  Text(
                                    "Terinspirasi ytm-rs • Ubah aksen & karaoke",
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: MaoneArtTheme.textSecondary(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 360),
                          child: GridView.builder(
                            shrinkWrap: true,
                            itemCount: kMaoneArtAccentThemes.length,
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 2.35,
                            ),
                            itemBuilder: (context, idx) {
                              final preset = kMaoneArtAccentThemes[idx];
                              final selected = preset.id == currentId;
                              return InkWell(
                                onTap: () {
                                  ref.read(themeProvider).setAccentTheme(preset.id);
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? preset.primary.withOpacity(isLight ? 0.14 : 0.22)
                                        : (isLight
                                            ? const Color(0xFFF2F2F7)
                                            : Colors.white.withOpacity(0.06)),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? preset.primary
                                          : (isLight
                                              ? Colors.black.withOpacity(0.08)
                                              : Colors.white.withOpacity(0.10)),
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: preset.primary,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: preset.primary.withOpacity(0.4),
                                              blurRadius: 6,
                                            ),
                                          ],
                                        ),
                                        child: selected
                                            ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          preset.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                            color: MaoneArtTheme.textPrimary(context),
                                            height: 1.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: themeState.currentAccent.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            child: const Text(
                              "Selesai",
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showAudioQualityModal() {
    final qualities = [
      {
        'title': 'Tinggi (320kbps)',
        'desc': 'Audio resolusi tinggi, sangat jernih & detail',
        'val': 'Tinggi (320kbps)',
      },
      {
        'title': 'Sedang (160kbps)',
        'desc': 'Kualitas seimbang, hemat bandwidth & stabil',
        'val': 'Sedang (160kbps)',
      },
      {
        'title': 'Hemat Data (96kbps)',
        'desc': 'Sangat hemat kuota, buffering lebih cepat',
        'val': 'Hemat Data (96kbps)',
      },
    ];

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
                  color: const Color(0xFF141927).withOpacity(0.92),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withOpacity(0.18), width: 1),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: MaoneArtTheme.primaryCyan.withOpacity(0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.high_quality_rounded, color: MaoneArtTheme.primaryCyan, size: 32),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        "Pilih Kualitas Audio",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Sesuaikan bitrate streaming YouTube Music",
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withOpacity(0.6),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ...qualities.map((item) {
                        final isSelected = _audioQuality == item['val'];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _audioQuality = item['val']!;
                              });
                              ref.read(playerProvider).setAudioQuality(item['val']!);
                              Navigator.of(context).pop();
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? MaoneArtTheme.primaryCyan.withOpacity(0.15)
                                    : Colors.white.withOpacity(0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? MaoneArtTheme.primaryCyan.withOpacity(0.5)
                                      : Colors.white.withOpacity(0.1),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item['title']!,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: isSelected ? MaoneArtTheme.primaryCyan : Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item['desc']!,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.white.withOpacity(0.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isSelected)
                                    const Icon(Icons.check_circle_rounded, color: MaoneArtTheme.primaryCyan, size: 20),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.white.withOpacity(0.25)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text(
                            "Tutup",
                            style: TextStyle(color: Colors.white.withOpacity(0.8)),
                          ),
                        ),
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
  }

  Widget _buildSectionHeader(BuildContext context, String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 16, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: MaoneArtTheme.textPrimary(context),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final themeState = ref.watch(themeProvider);
    final isDark = themeState.isDarkMode;

    return Scaffold(
      body: SafeArea(
        top: isLandscape,
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: isLandscape ? 24 : 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isLandscape)
                MaoneArtTopHeader(
                  bottomChild: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Pengaturan",
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            color: MaoneArtTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "Atur tampilan, audio, streaming, dan penyimpanan",
                          style: TextStyle(
                            fontSize: 12.5,
                            color: MaoneArtTheme.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isLandscape) ...[
                      Text(
                        "Pengaturan",
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: MaoneArtTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "Atur tampilan, audio, streaming, dan penyimpanan",
                        style: TextStyle(
                          fontSize: 12.5,
                          color: MaoneArtTheme.textSecondary(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],

              // Section 0: Tampilan
              _buildSectionHeader(context, "Tampilan", Icons.palette_rounded, MaoneArtTheme.accent(context)),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    iconBgColor: isDark ? MaoneArtTheme.accent(context) : const Color(0xFFFF9500),
                    title: isDark ? "Mode Gelap" : "Mode Terang (White)",
                    subtitle: "Gunakan tema gelap untuk kenyamanan",
                    onTap: () => ref.read(themeProvider).toggleTheme(),
                    trailing: Switch.adaptive(
                      value: isDark,
                      activeColor: Colors.white,
                      activeTrackColor: MaoneArtTheme.accent(context),
                      onChanged: (val) => ref.read(themeProvider).setDarkMode(val),
                    ),
                  ),
                  _IosSettingRow(
                    icon: Icons.color_lens_rounded,
                    iconBgColor: ref.watch(themeProvider).currentAccent.primary,
                    title: "Tema Aksen",
                    subtitle: "12 preset warna ala ytm-rs + karaoke highlight",
                    valueText: ref.watch(themeProvider).currentAccent.name,
                    showChevron: true,
                    onTap: _showAccentThemeModal,
                  ),
                ],
              ),

              // Section 1: Audio & Streaming
              _buildSectionHeader(context, "Audio & Streaming", Icons.graphic_eq_rounded, const Color(0xFFEC4899)),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.graphic_eq_rounded,
                    iconBgColor: const Color(0xFF007AFF),
                    title: "Kualitas Audio",
                    subtitle: "Atur kualitas pemutaran musik",
                    valueText: _audioQuality.split(' ')[0],
                    showChevron: true,
                    onTap: _showAudioQualityModal,
                  ),
                  _IosSettingRow(
                    icon: Icons.tune_rounded,
                    iconBgColor: const Color(0xFF34C759),
                    title: "Equalizer & Efek",
                    subtitle: "DAP Audio DSP & Equalizer 5-Band",
                    valueText: AudioDspService.instance.enabled
                        ? AudioDspService.instance.preset
                        : (ref.watch(playerProvider).isEqualizerEnabled
                            ? ref.watch(playerProvider).equalizerPreset
                            : "Mati"),
                    showChevron: true,
                    onTap: () => showEqualizerModal(context),
                  ),
                  _IosSettingRow(
                    icon: Icons.lyrics_rounded,
                    iconBgColor: const Color(0xFFC026D3),
                    title: "Lirik Sinkron",
                    subtitle: "Tampilkan lirik lagu otomatis",
                    valueText: "Aktif",
                    showChevron: true,
                  ),
                  _IosSettingRow(
                    icon: Icons.flash_on_rounded,
                    iconBgColor: const Color(0xFFFF9500),
                    title: "Smart Auto-Cache",
                    subtitle: "Unduh otomatis lagu yang sering diputar",
                    valueText: "Maks 500 MB",
                    showChevron: true,
                  ),
                ],
              ),

              // Section 2: Penyimpanan & Data
              _buildSectionHeader(context, "Penyimpanan & Data", Icons.layers_rounded, const Color(0xFF8B5CF6)),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.storage_rounded,
                    iconBgColor: const Color(0xFF007AFF),
                    title: "Cache Offline",
                    subtitle: _cacheSizeText,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 72,
                          height: 6,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: _cacheRatio,
                              backgroundColor: MaoneArtTheme.subtleFill(context),
                              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFEC4899)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          "${(_cacheRatio * 100).round()}%",
                          style: TextStyle(fontSize: 12, color: MaoneArtTheme.textSecondary(context)),
                        ),
                      ],
                    ),
                  ),
                  _IosSettingRow(
                    icon: Icons.delete_outline_rounded,
                    iconBgColor: const Color(0xFFFF3B30),
                    title: "Bersihkan Auto-Cache",
                    subtitle: "Hapus cache lama untuk menghemat ruang",
                    showChevron: true,
                    onTap: () async {
                      final confirm = await MaoneArtGlassModal.showConfirmModal(
                        context: context,
                        title: "Bersihkan Auto-Cache?",
                        message: "Ini akan membersihkan temporary file auto-cache. Lagu yang Anda simpan/download manual TIDAK akan dihapus.",
                        confirmText: "Bersihkan",
                        cancelText: "Batal",
                        icon: Icons.cleaning_services_outlined,
                        iconColor: Colors.amberAccent,
                      );

                      if (confirm == true && mounted) {
                        YoutubeAudioExtractor.clearCache();
                        await AudioCacheService.instance.clearAutoCacheOnly();
                        await _refreshCacheSize();
                        ref.read(libraryProvider).loadLibrary();

                        if (mounted) {
                          await MaoneArtGlassModal.showAlertModal(
                            context: context,
                            title: "Auto-Cache Dibersihkan",
                            message: "Temporary cache audio berhasil dikosongkan.",
                            icon: Icons.check_circle_outline,
                            iconColor: MaoneArtTheme.accentGreen,
                          );
                        }
                      }
                    },
                  ),
                  _IosSettingRow(
                    icon: Icons.history_toggle_off_rounded,
                    iconBgColor: const Color(0xFFFF3B30),
                    title: "Reset Riwayat Putar",
                    showChevron: true,
                    onTap: () async {
                      final confirm = await MaoneArtGlassModal.showConfirmModal(
                        context: context,
                        title: "Reset Riwayat Putar?",
                        message: "Daftar lagu yang baru diputar akan dikosongkan.",
                        confirmText: "Reset",
                        cancelText: "Batal",
                        icon: Icons.history_toggle_off_rounded,
                        iconColor: const Color(0xFFFF7043),
                      );

                      if (confirm == true && mounted) {
                        await StorageService().saveRecent([]);
                        if (mounted) {
                          await MaoneArtGlassModal.showAlertModal(
                            context: context,
                            title: "Riwayat Direset",
                            message: "Riwayat putar musik berhasil dikosongkan.",
                            icon: Icons.check_circle_outline,
                            iconColor: MaoneArtTheme.accentGreen,
                          );
                        }
                      }
                    },
                  ),
                ],
              ),

              // Section 3: Lainnya
              _buildSectionHeader(context, "Lainnya", Icons.settings_rounded, const Color(0xFF8B5CF6)),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.auto_graph_rounded,
                    iconBgColor: const Color(0xFFEC4899),
                    title: "Rekap Musikmu",
                    subtitle: "Top Lagu, Top Artis & bagikan statistik",
                    showChevron: true,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (context) => const RecapScreen()),
                      );
                    },
                  ),
                  _IosSettingRow(
                    icon: Icons.info_outline_rounded,
                    iconBgColor: const Color(0xFF9333EA),
                    title: "Tentang Aplikasi",
                    subtitle: "MaoneArt Music v1.0.57",
                    showChevron: true,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (context) => const AboutScreen()),
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // App Version Footer
              Center(
                child: Column(
                  children: [
                    Text(
                      "MaoneArt Music v1.0.57",
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: MaoneArtTheme.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Developed with ❤️ by Hermawan",
                      style: TextStyle(
                        fontSize: 11,
                        color: MaoneArtTheme.textSecondary(context).withOpacity(0.75),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: isLandscape ? 12 : 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IosGroupedSection extends StatelessWidget {
  final List<Widget> children;

  const _IosGroupedSection({required this.children});

  @override
  Widget build(BuildContext context) {
    final dividerCol = MaoneArtTheme.borderCol(context);
    return Container(
      decoration: BoxDecoration(
        color: MaoneArtTheme.cardBg(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: dividerCol, width: 0.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 0.5,
                thickness: 0.5,
                indent: 56,
                color: dividerCol,
              ),
          ],
        ],
      ),
    );
  }
}

class _IosSettingRow extends StatelessWidget {
  final IconData icon;
  final Color iconBgColor;
  final String title;
  final String? subtitle;
  final String? valueText;
  final bool showChevron;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _IosSettingRow({
    required this.icon,
    required this.iconBgColor,
    required this.title,
    this.subtitle,
    this.valueText,
    this.showChevron = false,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textSec = MaoneArtTheme.textSecondary(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: MaoneArtTheme.textPrimary(context),
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12,
                          color: textSec,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (valueText != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    valueText!,
                    style: TextStyle(fontSize: 13.5, color: textSec),
                  ),
                ),
              if (trailing != null) trailing!,
              if (showChevron)
                Icon(Icons.chevron_right_rounded, color: textSec.withOpacity(0.7), size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../providers/theme_provider.dart';
import '../services/storage_service.dart';
import '../services/youtube_audio_extractor.dart';
import '../services/audio_cache_service.dart';
import '../theme/maoneart_theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_modal.dart';
import '../widgets/equalizer_modal.dart';
import 'about_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _audioQuality = 'Tinggi (320kbps)';
  String _cacheSizeText = 'Memuat...';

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
          if (mb < 1.0) {
            _cacheSizeText = '${(bytes / 1024).toStringAsFixed(1)} KB';
          } else {
            _cacheSizeText = '${mb.toStringAsFixed(1)} MB / 500 MB Max';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _cacheSizeText = '0 MB / 500 MB Max';
        });
      }
    }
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

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, top: 18, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: MaoneArtTheme.textSecondary(context),
        ),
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
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0).copyWith(
            bottom: isLandscape ? 85 : 140,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // iOS Large Title Header
              Text(
                "Pengaturan",
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: MaoneArtTheme.textPrimary(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "Tampilan tema, audio & cache offline",
                style: TextStyle(
                  fontSize: 13.5,
                  color: MaoneArtTheme.textSecondary(context),
                ),
              ),
              const SizedBox(height: 10),

              // Section 0: Tampilan Dark / White ala iPhone Settings
              _buildSectionHeader(context, "TAMPILAN"),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    iconBgColor: isDark ? const Color(0xFF5E5CE6) : const Color(0xFFFF9500),
                    title: isDark ? "Mode Gelap" : "Mode Terang (White)",
                    onTap: () => ref.read(themeProvider).toggleTheme(),
                    trailing: Switch.adaptive(
                      value: isDark,
                      activeColor: MaoneArtTheme.accent(context),
                      onChanged: (val) => ref.read(themeProvider).setDarkMode(val),
                    ),
                  ),
                ],
              ),

              // Section 1: Audio & Streaming
              _buildSectionHeader(context, "AUDIO & STREAMING"),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.graphic_eq_rounded,
                    iconBgColor: const Color(0xFF007AFF),
                    title: "Kualitas Audio",
                    valueText: _audioQuality.split(' ')[0],
                    showChevron: true,
                    onTap: _showAudioQualityModal,
                  ),
                  _IosSettingRow(
                    icon: Icons.tune_rounded,
                    iconBgColor: const Color(0xFF34C759),
                    title: "Equalizer & Efek",
                    valueText: ref.watch(playerProvider).isEqualizerEnabled
                        ? ref.watch(playerProvider).equalizerPreset
                        : "Mati",
                    showChevron: true,
                    onTap: () => showEqualizerModal(context),
                  ),
                  _IosSettingRow(
                    icon: Icons.lyrics_rounded,
                    iconBgColor: const Color(0xFFAF52DE),
                    title: "Lirik Sinkron",
                    valueText: "Aktif",
                  ),
                  _IosSettingRow(
                    icon: Icons.flash_on_rounded,
                    iconBgColor: const Color(0xFFFF9500),
                    title: "Smart Auto-Cache",
                    valueText: "Maks 500 MB",
                  ),
                ],
              ),

              // Section 2: Penyimpanan & Data
              _buildSectionHeader(context, "PENYIMPANAN & DATA"),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.pie_chart_rounded,
                    iconBgColor: const Color(0xFF32ADE6),
                    title: "Cache Offline",
                    valueText: _cacheSizeText,
                  ),
                  _IosSettingRow(
                    icon: Icons.cleaning_services_rounded,
                    iconBgColor: const Color(0xFFFF9F0A),
                    title: "Bersihkan Auto-Cache",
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

              // Section 3: Informasi Aplikasi
              _buildSectionHeader(context, "INFORMASI"),
              _IosGroupedSection(
                children: [
                  _IosSettingRow(
                    icon: Icons.info_outline_rounded,
                    iconBgColor: const Color(0xFF8E8E93),
                    title: "Tentang MaoneArt Music",
                    valueText: "v1.0.23",
                    showChevron: true,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (context) => const AboutScreen()),
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 28),

              // App Version Footer
              Center(
                child: Column(
                  children: [
                    Text(
                      "MaoneArt Music v1.0.23",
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
              SizedBox(height: isLandscape ? 40 : 140),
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
  final String? valueText;
  final bool showChevron;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _IosSettingRow({
    required this.icon,
    required this.iconBgColor,
    required this.title,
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
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: MaoneArtTheme.textPrimary(context),
                  ),
                ),
              ),
              if (valueText != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    valueText!,
                    style: TextStyle(fontSize: 14, color: textSec),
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

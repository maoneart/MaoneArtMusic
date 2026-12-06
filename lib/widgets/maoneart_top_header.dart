import 'package:flutter/material.dart';
import '../theme/maoneart_theme.dart';
import '../views/about_screen.dart';

class MaoneArtTopHeader extends StatelessWidget {
  final VoidCallback? onNotificationTap;
  final Widget? bottomChild;

  const MaoneArtTopHeader({
    Key? key,
    this.onNotificationTap,
    this.bottomChild,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bgCol = Theme.of(context).scaffoldBackgroundColor;
    final isLight = MaoneArtTheme.isLight(context);
    final headerFg = isLight ? const Color(0xFF1A102B) : Colors.white;

    return Stack(
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: isLight ? 0.22 : 1.0,
            child: Image.asset(
              'assets/images/bg_header.png',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              cacheWidth: 1080,
            ),
          ),
        ),
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isLight
                    ? [
                        const Color(0xFFF3E8FF).withOpacity(0.55),
                        const Color(0xFFFDF2F8).withOpacity(0.65),
                        bgCol,
                      ]
                    : [
                        Colors.black.withOpacity(0.08),
                        bgCol.withOpacity(0.22),
                        bgCol,
                      ],
                stops: const [0.0, 0.72, 1.0],
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Color(0xFFA855F7), Color(0xFFEC4899)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ).createShader(bounds),
                          child: Image.asset(
                            'assets/images/logo_note.png',
                            height: 26,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "MaoneArt",
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                                color: headerFg,
                              ),
                            ),
                            const Text(
                              "Music",
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.05,
                                color: Color(0xFFEC4899),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.notifications_none_rounded, size: 23, color: headerFg),
                          onPressed: onNotificationTap,
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const AboutScreen()),
                            );
                          },
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: isLight
                                ? const Color(0xFF9333EA).withOpacity(0.12)
                                : Colors.white.withOpacity(0.16),
                            child: Icon(Icons.person_rounded, size: 19, color: headerFg),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (bottomChild != null) bottomChild!,
            ],
          ),
        ),
      ],
    );
  }
}

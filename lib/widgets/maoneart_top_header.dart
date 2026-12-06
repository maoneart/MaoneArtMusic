import 'package:flutter/material.dart';
import '../theme/maoneart_theme.dart';
import '../views/about_screen.dart';

class MaoneArtTopHeader extends StatelessWidget {
  final VoidCallback? onNotificationTap;

  const MaoneArtTopHeader({Key? key, this.onNotificationTap}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isLight = MaoneArtTheme.isLight(context);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        image: const DecorationImage(
          image: AssetImage('assets/images/bg_header.png'),
          fit: BoxFit.cover,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isLight ? 0.14 : 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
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
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    "MaoneArt",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                      color: Colors.white,
                    ),
                  ),
                  Text(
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
                icon: const Icon(Icons.notifications_none_rounded, size: 23, color: Colors.white),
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
                  backgroundColor: Colors.white.withOpacity(0.16),
                  child: const Icon(Icons.person_rounded, size: 19, color: Colors.white),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

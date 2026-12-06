import 'package:flutter/material.dart';
import '../theme/maoneart_theme.dart';
import '../views/about_screen.dart';

class MaoneArtTopHeader extends StatelessWidget {
  final VoidCallback? onNotificationTap;

  const MaoneArtTopHeader({Key? key, this.onNotificationTap}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final textPri = MaoneArtTheme.textPrimary(context);
    final textSec = MaoneArtTheme.textSecondary(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 14, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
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
                      color: textPri,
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
                icon: Icon(Icons.notifications_none_rounded, size: 23, color: textPri),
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
                  backgroundColor: MaoneArtTheme.subtleFill(context),
                  child: Icon(Icons.person_rounded, size: 19, color: textSec),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

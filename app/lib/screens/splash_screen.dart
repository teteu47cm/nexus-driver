import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';

/// Abertura cinematográfica da marca antes do app.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NexusColors.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: const Alignment(0, -0.15),
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    NexusColors.accent.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            )
                .animate()
                .fadeIn(duration: 600.ms)
                .scale(
                  begin: const Offset(0.6, 0.6),
                  end: const Offset(1, 1),
                  duration: 900.ms,
                  curve: Curves.easeOutCubic,
                ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 2,
                  width: 48,
                  color: NexusColors.accent,
                )
                    .animate()
                    .fadeIn(duration: 280.ms)
                    .scaleX(
                      begin: 0.05,
                      end: 1,
                      duration: 700.ms,
                      curve: Curves.easeOutCubic,
                    ),
                const SizedBox(height: 22),
                Text(
                  'NEXUS',
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 52,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 6,
                    color: NexusColors.textPrimary,
                    height: 1,
                  ),
                )
                    .animate()
                    .fadeIn(delay: 280.ms, duration: 500.ms)
                    .slideY(
                      begin: 0.35,
                      end: 0,
                      delay: 280.ms,
                      duration: 650.ms,
                      curve: Curves.easeOutCubic,
                    ),
                const SizedBox(height: 8),
                Text(
                  'DRIVER',
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 8,
                    color: NexusColors.textMuted,
                  ),
                )
                    .animate()
                    .fadeIn(delay: 520.ms, duration: 450.ms)
                    .slideY(
                      begin: 0.4,
                      end: 0,
                      delay: 520.ms,
                      duration: 550.ms,
                      curve: Curves.easeOutCubic,
                    ),
                const SizedBox(height: 28),
                Text(
                  'Copiloto para quem vive na rua',
                  style: GoogleFonts.dmSans(
                    fontSize: 14,
                    color: NexusColors.textMuted,
                  ),
                ).animate().fadeIn(delay: 780.ms, duration: 500.ms),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: Container(color: NexusColors.background)
                  .animate()
                  .fadeOut(duration: 1.ms)
                  .then(delay: 1750.ms)
                  .fadeIn(duration: 420.ms, curve: Curves.easeInOut),
            ),
          ),
        ],
      ),
    );
  }
}

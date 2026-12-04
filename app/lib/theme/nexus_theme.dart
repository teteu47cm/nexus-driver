import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Asfalto noturno — marca forte, sem visual “neon gamer”.
abstract final class NexusColors {
  static const background = Color(0xFF07090D);
  static const surface = Color(0xFF10141C);
  static const surfaceHigh = Color(0xFF171C27);
  static const border = Color(0xFF2A3344);
  static const accent = Color(0xFF2EC4B6); // teal sinal
  static const accentSoft = Color(0xFF1A9B90);
  static const signal = Color(0xFFE8A838); // âmbar de pista
  static const neonCyan = accent; // compat
  static const neonPurple = Color(0xFF5B6B8C);
  static const neonGreen = Color(0xFF3DDC97);
  static const neonAmber = signal;
  static const neonRed = Color(0xFFFF5A5F);
  static const textPrimary = Color(0xFFF4F1EA);
  static const textMuted = Color(0xFF8B93A7);
}

ThemeData buildNexusTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: NexusColors.background,
    colorScheme: const ColorScheme.dark(
      primary: NexusColors.accent,
      secondary: NexusColors.signal,
      surface: NexusColors.surface,
      onSurface: NexusColors.textPrimary,
      error: NexusColors.neonRed,
    ),
  );

  final display = GoogleFonts.spaceGroteskTextTheme(base.textTheme);
  final body = GoogleFonts.dmSansTextTheme(base.textTheme);
  final textTheme = body.copyWith(
    displayLarge: display.displayLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -1.2,
      color: NexusColors.textPrimary,
    ),
    displayMedium: display.displayMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.8,
      color: NexusColors.textPrimary,
    ),
    displaySmall: display.displaySmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
      color: NexusColors.textPrimary,
    ),
    headlineLarge: display.headlineLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.6,
      color: NexusColors.textPrimary,
    ),
    headlineMedium: display.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: NexusColors.textPrimary,
    ),
    headlineSmall: display.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: NexusColors.textPrimary,
    ),
    titleLarge: display.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: NexusColors.textPrimary,
    ),
    titleMedium: body.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: NexusColors.textPrimary,
    ),
    bodyLarge: body.bodyLarge?.copyWith(color: NexusColors.textPrimary),
    bodyMedium: body.bodyMedium?.copyWith(color: NexusColors.textPrimary),
    bodySmall: body.bodySmall?.copyWith(color: NexusColors.textMuted),
    labelLarge: body.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: NexusColors.textPrimary,
    ),
    labelMedium: body.labelMedium?.copyWith(color: NexusColors.textMuted),
    labelSmall: body.labelSmall?.copyWith(color: NexusColors.textMuted),
  );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NexusColors.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: NexusColors.accent, width: 1.4),
      ),
      labelStyle: const TextStyle(color: NexusColors.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: NexusColors.accent,
        foregroundColor: const Color(0xFF04110F),
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: NexusColors.textPrimary,
        side: const BorderSide(color: NexusColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: NexusColors.surface.withValues(alpha: 0.96),
      indicatorColor: NexusColors.accent.withValues(alpha: 0.16),
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((s) {
        final selected = s.contains(WidgetState.selected);
        return textTheme.labelSmall?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? NexusColors.accent : NexusColors.textMuted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((s) {
        final selected = s.contains(WidgetState.selected);
        return IconThemeData(
          color: selected ? NexusColors.accent : NexusColors.textMuted,
        );
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: NexusColors.accent,
      inactiveTrackColor: NexusColors.border,
      thumbColor: NexusColors.accent,
      overlayColor: NexusColors.accent.withValues(alpha: 0.15),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return Colors.white;
        return NexusColors.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) {
          return NexusColors.accent.withValues(alpha: 0.7);
        }
        return NexusColors.border;
      }),
    ),
    dividerTheme: const DividerThemeData(color: NexusColors.border, space: 1),
  );
}

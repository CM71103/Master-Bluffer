import 'package:flutter/material.dart';

/// Midnight Table — the design tokens for Bluff Master.
///
/// A near-black stage, warm ivory type and one gold accent. Everything the
/// app draws is built from these values; no screen picks its own colours,
/// sizes or radii.
abstract final class T {
  // Surfaces
  static const bg = Color(0xFF101116);
  static const surface = Color(0xFF181A21);
  static const surfaceHigh = Color(0xFF22252E);
  static const line = Color(0xFF2E323D);

  // Ink
  static const text = Color(0xFFF2EFE8);
  static const heading = Color(0xFFF7F4EC);
  static const muted = Color(0xFF9CA2AE);

  // One accent, plus its two semantic partners
  static const accent = Color(0xFFE8B33A);
  static const onAccent = Color(0xFF191307);
  static const danger = Color(0xFFE2584A);
  static const success = Color(0xFF6FD39B);

  // Tints
  static const accentSoft = Color(0x26E8B33A);
  static const dangerSoft = Color(0x26E2584A);
  static const successSoft = Color(0x266FD39B);
}

/// 4 / 8 px spacing scale.
abstract final class S {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const huge = 48.0;
}

/// Two radii, nothing else.
abstract final class R {
  static const sm = 10.0;
  static const lg = 20.0;
}

abstract final class Shadow {
  static const low = [
    BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4)),
  ];
  static const high = [
    BoxShadow(color: Color(0x99000000), blurRadius: 32, offset: Offset(0, 14)),
  ];
}

/// Type scale: display, headline, title, body, caption, eyebrow, numeral.
abstract final class Type {
  static const display = TextStyle(
    fontSize: 40,
    height: 1.04,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.4,
    color: T.heading,
  );
  static const headline = TextStyle(
    fontSize: 27,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.7,
    color: T.heading,
  );
  static const title = TextStyle(
    fontSize: 19,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: T.heading,
  );
  static const body = TextStyle(
    fontSize: 15,
    height: 1.5,
    color: T.text,
  );
  static const caption = TextStyle(
    fontSize: 13,
    height: 1.4,
    color: T.muted,
  );
  static const eyebrow = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.7,
    color: T.accent,
  );
  static const numeral = TextStyle(
    fontSize: 17,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: T.heading,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  /// The room code, sized to read across a dim room.
  static const roomCode = TextStyle(
    fontSize: 44,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: 10,
    color: T.accent,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

// Legacy names kept so older widgets keep resolving to the new palette.
const Color kBg = T.bg;
const Color kCard = T.surface;
const Color kPrimary = T.accent;
const Color kAccent = T.accent;

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: T.accent,
    onPrimary: T.onAccent,
    secondary: T.accent,
    onSecondary: T.onAccent,
    error: T.danger,
    onError: T.heading,
    surface: T.surface,
    onSurface: T.text,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: T.bg,
    splashFactory: InkSparkle.splashFactory,
    fontFamilyFallback: const ['Inter', 'Roboto', 'Helvetica Neue', 'sans-serif'],
    textTheme: const TextTheme(
      displayLarge: Type.display,
      displayMedium: Type.display,
      headlineMedium: Type.headline,
      headlineSmall: Type.headline,
      titleLarge: Type.title,
      titleMedium: Type.title,
      bodyLarge: Type.body,
      bodyMedium: Type.body,
      bodySmall: Type.caption,
      labelLarge: Type.eyebrow,
      labelSmall: Type.eyebrow,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: T.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: T.heading,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: T.heading,
      ),
    ),
    cardTheme: CardThemeData(
      color: T.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(R.sm),
        side: const BorderSide(color: T.line),
      ),
    ),
    dividerTheme: const DividerThemeData(color: T.line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: T.surfaceHigh,
      hintStyle: const TextStyle(color: T.muted, fontSize: 15),
      labelStyle: const TextStyle(color: T.muted, fontSize: 14),
      floatingLabelStyle: const TextStyle(color: T.accent, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: S.lg,
        vertical: S.lg,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.sm),
        borderSide: const BorderSide(color: T.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.sm),
        borderSide: const BorderSide(color: T.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.sm),
        borderSide: const BorderSide(color: T.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.sm),
        borderSide: const BorderSide(color: T.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(R.sm),
        borderSide: const BorderSide(color: T.danger, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: T.accent,
        foregroundColor: T.onAccent,
        disabledBackgroundColor: T.surfaceHigh,
        disabledForegroundColor: T.muted,
        minimumSize: const Size.fromHeight(54),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.sm),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: T.text,
        disabledForegroundColor: T.muted,
        minimumSize: const Size.fromHeight(54),
        side: const BorderSide(color: T.line),
        textStyle: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.sm),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: T.accent,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: T.surfaceHigh,
      contentTextStyle: const TextStyle(color: T.text, fontSize: 14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sm)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: T.surfaceHigh,
      side: const BorderSide(color: T.line),
      labelStyle: const TextStyle(color: T.text, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.sm)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: T.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.lg)),
      titleTextStyle: Type.title,
      contentTextStyle: Type.body,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: T.accent,
      linearTrackColor: T.surfaceHigh,
      circularTrackColor: T.surfaceHigh,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: T.muted,
      textColor: T.text,
    ),
    iconTheme: const IconThemeData(color: T.muted, size: 20),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: T.surfaceHigh,
        borderRadius: BorderRadius.circular(R.sm),
      ),
      textStyle: const TextStyle(color: T.text, fontSize: 12),
    ),
  );
}

/// The stage: a near-black field with one warm glow behind the content.
class AppBackdrop extends StatelessWidget {
  final Widget child;
  final Alignment glowAt;
  const AppBackdrop({
    super.key,
    required this.child,
    this.glowAt = const Alignment(0, -0.85),
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: T.bg),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: glowAt,
                  radius: 0.9,
                  colors: [T.accent.withValues(alpha: 0.10), Colors.transparent],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Small tracked-out label above a heading.
class Eyebrow extends StatelessWidget {
  final String text;
  final Color? color;
  const Eyebrow(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) => Text(
        text.toUpperCase(),
        style: Type.eyebrow.copyWith(color: color ?? T.accent),
      );
}

/// The one card style: dark surface, hairline border, 10 px radius.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(S.lg),
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? T.surface,
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: borderColor ?? T.line),
        ),
        child: child,
      );
}

/// A small status pill (Ready / Waiting / You).
class Pill extends StatelessWidget {
  final String label;
  final Color tone;
  const Pill(this.label, {super.key, this.tone = T.muted});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: S.sm, vertical: 3),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: tone.withValues(alpha: 0.42)),
        ),
        child: Text(
          label.toUpperCase(),
          style: TextStyle(
            color: tone,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
      );
}

/// Avatar used in lobbies, clue trails and scoreboards.
class PlayerAvatar extends StatelessWidget {
  final String name;
  final double size;
  final Color? tone;
  const PlayerAvatar(this.name, {super.key, this.size = 40, this.tone});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: (tone ?? T.accent).withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(R.sm),
        border: Border.all(color: (tone ?? T.accent).withValues(alpha: 0.4)),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: tone ?? T.accent,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Inline message used for errors and hints, always with a next step.
class InlineNote extends StatelessWidget {
  final String message;
  final Color tone;
  final IconData icon;
  const InlineNote(
    this.message, {
    super.key,
    this.tone = T.danger,
    this.icon = Icons.error_outline,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(S.md),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(R.sm),
          border: Border.all(color: tone.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: tone),
            const SizedBox(width: S.sm),
            Expanded(
              child: Text(
                message,
                style: TextStyle(fontSize: 13.5, height: 1.45, color: tone),
              ),
            ),
          ],
        ),
      );
}

/// Centres content and caps its width so the same screen looks good on a
/// phone and in a wide browser window.
class ResponsiveBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ResponsiveBody({super.key, required this.child, this.maxWidth = 480});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Center(
        child: SizedBox(
          width: constraints.maxWidth.clamp(0.0, maxWidth),
          height: constraints.maxHeight,
          child: child,
        ),
      ),
    );
  }
}

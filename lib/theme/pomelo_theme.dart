import 'dart:io';

import 'package:flutter/material.dart';

import '../desktop/desktop_theme.dart';

/// Semantic color tokens ported directly from PRD.html
/// (Warm Candy Cream Light + Eye-Care Dark).
@immutable
class PomeloColors extends ThemeExtension<PomeloColors> {
  const PomeloColors({
    required this.bgPage,
    required this.bgCard,
    required this.bgCardSoft,
    required this.bgCardHover,
    required this.bgNav,
    required this.bgSheet,
    required this.borderSubtle,
    required this.shadowCard,
    required this.shadowNav,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentMint,
    required this.accentMintDark,
    required this.accentMintBg,
    required this.accentYellow,
    required this.accentYellowText,
    required this.accentYellowBg,
    required this.accentBlue,
    required this.accentBlueBg,
    required this.accentPurple,
    required this.accentPurpleBg,
    required this.accentCoral,
    required this.accentCoralBg,
  });

  final Color bgPage;
  final Color bgCard;
  final Color bgCardSoft;
  final Color bgCardHover;
  final Color bgNav;
  final Color bgSheet;
  final Color borderSubtle;
  final Color shadowCard;
  final Color shadowNav;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentMint;
  final Color accentMintDark;
  final Color accentMintBg;
  final Color accentYellow;
  final Color accentYellowText;
  final Color accentYellowBg;
  final Color accentBlue;
  final Color accentBlueBg;
  final Color accentPurple;
  final Color accentPurpleBg;
  final Color accentCoral;
  final Color accentCoralBg;

  static const light = PomeloColors(
    bgPage: Color(0xFFFDFBF5),
    bgCard: Color(0xFFFFFFFF),
    bgCardSoft: Color(0xFFF6F1E3),
    bgCardHover: Color(0xFFF1EAD7),
    bgNav: Color(0xEBFFFFFF),
    bgSheet: Color(0xFFFDFBF5),
    borderSubtle: Color(0xFFEAE1CC),
    shadowCard: Color(0x14A89266),
    shadowNav: Color(0x248C7850),
    textPrimary: Color(0xFF2D2A24),
    textSecondary: Color(0xFF7A7467),
    textMuted: Color(0xFFA69F91),
    accentMint: Color(0xFF5BB98C),
    accentMintDark: Color(0xFF439E72),
    accentMintBg: Color(0x265BB98C),
    accentYellow: Color(0xFFF4B860),
    accentYellowText: Color(0xFF8C5808),
    accentYellowBg: Color(0x38F4B860),
    accentBlue: Color(0xFF6BA8F5),
    accentBlueBg: Color(0x2E7EB6FF),
    accentPurple: Color(0xFF9E82D1),
    accentPurpleBg: Color(0x33B39DDB),
    accentCoral: Color(0xFFE8746B),
    accentCoralBg: Color(0x2EF28B82),
  );

  static const dark = PomeloColors(
    bgPage: Color(0xFF161618),
    bgCard: Color(0xFF222226),
    bgCardSoft: Color(0xFF2B2B30),
    bgCardHover: Color(0xFF333339),
    bgNav: Color(0xEB222226),
    bgSheet: Color(0xFF1E1E22),
    borderSubtle: Color(0xFF323238),
    shadowCard: Color(0x47000000),
    shadowNav: Color(0x73000000),
    textPrimary: Color(0xFFF2EFE9),
    textSecondary: Color(0xFF9E998F),
    textMuted: Color(0xFF6C6860),
    accentMint: Color(0xFF68C99A),
    accentMintDark: Color(0xFF4FB382),
    accentMintBg: Color(0x2968C99A),
    accentYellow: Color(0xFFF5C270),
    accentYellowText: Color(0xFFF5C270),
    accentYellowBg: Color(0x2EF5C270),
    accentBlue: Color(0xFF89BEFF),
    accentBlueBg: Color(0x2989BEFF),
    accentPurple: Color(0xFFC0ACE6),
    accentPurpleBg: Color(0x2EC0ACE6),
    accentCoral: Color(0xFFF59890),
    accentCoralBg: Color(0x2EF59890),
  );

  @override
  PomeloColors copyWith({
    Color? bgPage,
    Color? bgCard,
    Color? bgCardSoft,
    Color? bgCardHover,
    Color? bgNav,
    Color? bgSheet,
    Color? borderSubtle,
    Color? shadowCard,
    Color? shadowNav,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accentMint,
    Color? accentMintDark,
    Color? accentMintBg,
    Color? accentYellow,
    Color? accentYellowText,
    Color? accentYellowBg,
    Color? accentBlue,
    Color? accentBlueBg,
    Color? accentPurple,
    Color? accentPurpleBg,
    Color? accentCoral,
    Color? accentCoralBg,
  }) {
    return PomeloColors(
      bgPage: bgPage ?? this.bgPage,
      bgCard: bgCard ?? this.bgCard,
      bgCardSoft: bgCardSoft ?? this.bgCardSoft,
      bgCardHover: bgCardHover ?? this.bgCardHover,
      bgNav: bgNav ?? this.bgNav,
      bgSheet: bgSheet ?? this.bgSheet,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      shadowCard: shadowCard ?? this.shadowCard,
      shadowNav: shadowNav ?? this.shadowNav,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accentMint: accentMint ?? this.accentMint,
      accentMintDark: accentMintDark ?? this.accentMintDark,
      accentMintBg: accentMintBg ?? this.accentMintBg,
      accentYellow: accentYellow ?? this.accentYellow,
      accentYellowText: accentYellowText ?? this.accentYellowText,
      accentYellowBg: accentYellowBg ?? this.accentYellowBg,
      accentBlue: accentBlue ?? this.accentBlue,
      accentBlueBg: accentBlueBg ?? this.accentBlueBg,
      accentPurple: accentPurple ?? this.accentPurple,
      accentPurpleBg: accentPurpleBg ?? this.accentPurpleBg,
      accentCoral: accentCoral ?? this.accentCoral,
      accentCoralBg: accentCoralBg ?? this.accentCoralBg,
    );
  }

  @override
  PomeloColors lerp(ThemeExtension<PomeloColors>? other, double t) {
    if (other is! PomeloColors) return this;
    return PomeloColors(
      bgPage: Color.lerp(bgPage, other.bgPage, t)!,
      bgCard: Color.lerp(bgCard, other.bgCard, t)!,
      bgCardSoft: Color.lerp(bgCardSoft, other.bgCardSoft, t)!,
      bgCardHover: Color.lerp(bgCardHover, other.bgCardHover, t)!,
      bgNav: Color.lerp(bgNav, other.bgNav, t)!,
      bgSheet: Color.lerp(bgSheet, other.bgSheet, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      shadowCard: Color.lerp(shadowCard, other.shadowCard, t)!,
      shadowNav: Color.lerp(shadowNav, other.shadowNav, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accentMint: Color.lerp(accentMint, other.accentMint, t)!,
      accentMintDark: Color.lerp(accentMintDark, other.accentMintDark, t)!,
      accentMintBg: Color.lerp(accentMintBg, other.accentMintBg, t)!,
      accentYellow: Color.lerp(accentYellow, other.accentYellow, t)!,
      accentYellowText: Color.lerp(accentYellowText, other.accentYellowText, t)!,
      accentYellowBg: Color.lerp(accentYellowBg, other.accentYellowBg, t)!,
      accentBlue: Color.lerp(accentBlue, other.accentBlue, t)!,
      accentBlueBg: Color.lerp(accentBlueBg, other.accentBlueBg, t)!,
      accentPurple: Color.lerp(accentPurple, other.accentPurple, t)!,
      accentPurpleBg: Color.lerp(accentPurpleBg, other.accentPurpleBg, t)!,
      accentCoral: Color.lerp(accentCoral, other.accentCoral, t)!,
      accentCoralBg: Color.lerp(accentCoralBg, other.accentCoralBg, t)!,
    );
  }
}

class PomeloTheme {
  static ThemeData build(Brightness brightness, {bool isChinese = false}) {
    final isDark = brightness == Brightness.dark;
    final colors = isDark ? PomeloColors.dark : PomeloColors.light;
    final isWindows = Platform.isWindows;
    final desktopPalette = isDark ? DesktopPalette.dark : DesktopPalette.light;

    final String? fontFamily = isWindows
        ? (isChinese ? 'Microsoft YaHei UI' : 'Segoe UI')
        : null;
    final List<String>? fontFallback = isWindows
        ? (isChinese
              ? const [
                  'Microsoft YaHei',
                  'Segoe UI',
                  'Noto Sans SC',
                  'sans-serif',
                ]
              : const [
                  'Microsoft YaHei UI',
                  'Microsoft YaHei',
                  'Noto Sans SC',
                  'sans-serif',
                ])
        : null;

    final baseTextTheme = isWindows
        ? (isDark
              ? Typography.material2021(platform: TargetPlatform.windows).white
              : Typography.material2021(platform: TargetPlatform.windows).black)
        : TextTheme(
            headlineSmall: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: colors.textPrimary,
            ),
            titleMedium: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
            bodyMedium: TextStyle(
              fontSize: 14,
              color: colors.textPrimary,
            ),
            bodySmall: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          );

    final resolvedTextTheme = isWindows
        ? baseTextTheme
              .copyWith(
                headlineSmall: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: desktopPalette.textPrimary,
                ),
                titleMedium: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: desktopPalette.textPrimary,
                ),
                bodyMedium: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  color: desktopPalette.textPrimary,
                ),
                bodySmall: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: desktopPalette.textSecondary,
                ),
              )
              .apply(
                fontFamily: fontFamily,
                fontFamilyFallback: fontFallback,
                bodyColor: desktopPalette.textPrimary,
                displayColor: desktopPalette.textPrimary,
              )
        : baseTextTheme;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      scaffoldBackgroundColor:
          isWindows ? desktopPalette.bgPageTop : colors.bgPage,
      colorScheme: isWindows
          ? ColorScheme(
              brightness: brightness,
              primary: desktopPalette.accentPrimary,
              onPrimary: Colors.white,
              secondary: desktopPalette.accentMint,
              onSecondary: Colors.white,
              error: desktopPalette.accentCoral,
              onError: Colors.white,
              surface: desktopPalette.bgCard,
              onSurface: desktopPalette.textPrimary,
            )
          : ColorScheme(
              brightness: brightness,
              primary: colors.accentYellow,
              onPrimary: const Color(0xFF2D2A24),
              secondary: colors.accentMint,
              onSecondary: Colors.white,
              error: colors.accentCoral,
              onError: Colors.white,
              surface: colors.bgCard,
              onSurface: colors.textPrimary,
            ),
      dividerColor: isWindows ? desktopPalette.borderSubtle : colors.borderSubtle,
      extensions: [colors],
      splashFactory: isWindows
          ? NoSplash.splashFactory
          : InkSparkle.splashFactory,
      textSelectionTheme: isWindows
          ? TextSelectionThemeData(
              cursorColor: desktopPalette.accentPrimary,
              selectionColor: desktopPalette.accentPrimary.withValues(
                alpha: 0.22,
              ),
              selectionHandleColor: desktopPalette.accentPrimary,
            )
          : null,
      scrollbarTheme: isWindows
          ? ScrollbarThemeData(
              thickness: const WidgetStatePropertyAll(6),
              radius: const Radius.circular(999),
              crossAxisMargin: 3,
              mainAxisMargin: 6,
              thumbColor: WidgetStateProperty.resolveWith((states) {
                final active =
                    states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.dragged);
                if (isDark) {
                  return Colors.white.withValues(alpha: active ? 0.34 : 0.18);
                }
                return Colors.black.withValues(alpha: active ? 0.32 : 0.16);
              }),
            )
          : null,
      tooltipTheme: isWindows
          ? TooltipThemeData(
              waitDuration: const Duration(milliseconds: 420),
              showDuration: const Duration(seconds: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              verticalOffset: 10,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xF02B2E36)
                    : const Color(0xF51F242D),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.white.withValues(alpha: isDark ? 0.12 : 0.08),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              textStyle: TextStyle(
                fontFamily: fontFamily,
                fontFamilyFallback: fontFallback,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            )
          : null,
      textTheme: resolvedTextTheme,
    );
  }
}

extension PomeloThemeContext on BuildContext {
  PomeloColors get pomelo =>
      Theme.of(this).extension<PomeloColors>() ?? PomeloColors.light;
}

import 'dart:io';

import 'package:flutter/material.dart';

import '../desktop/desktop_theme.dart';

/// Semantic color and Liquid Glass surface tokens aligned with official iOS
/// system colors (System Light + System Dark OLED).
@immutable
class PomeloColors extends ThemeExtension<PomeloColors> {
  const PomeloColors({
    required this.isDark,
    required this.bgPage,
    required this.bgPageBottom,
    required this.bgCard,
    required this.bgCardSoft,
    required this.bgCardHover,
    required this.bgNav,
    required this.bgSheet,
    required this.borderSubtle,
    required this.separator,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorderTop,
    required this.glassBorderBottom,
    required this.glassSpecular,
    required this.shadowCard,
    required this.shadowNav,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentPrimary,
    required this.accentPrimaryText,
    required this.accentPrimaryBg,
    required this.onAccentPrimary,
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

  final bool isDark;
  final Color bgPage;
  final Color bgPageBottom;
  final Color bgCard;
  final Color bgCardSoft;
  final Color bgCardHover;
  final Color bgNav;
  final Color bgSheet;
  final Color borderSubtle;
  final Color separator;
  final Color glassFill;
  final Color glassFillStrong;
  final Color glassBorderTop;
  final Color glassBorderBottom;
  final Color glassSpecular;
  final Color shadowCard;
  final Color shadowNav;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentPrimary;
  final Color accentPrimaryText;
  final Color accentPrimaryBg;
  final Color onAccentPrimary;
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
    isDark: false,
    bgPage: Color(0xFFF2F2F7),
    bgPageBottom: Color(0xFFE7EDF6),
    bgCard: Color(0xE8FFFFFF),
    bgCardSoft: Color(0x14767680),
    bgCardHover: Color(0x26767680),
    bgNav: Color(0x9EFFFFFF),
    bgSheet: Color(0xCCF2F2F7),
    borderSubtle: Color(0x1A000000),
    separator: Color(0x223C3C43),
    glassFill: Color(0x99FFFFFF),
    glassFillStrong: Color(0xEBFFFFFF),
    glassBorderTop: Color(0xD9FFFFFF),
    glassBorderBottom: Color(0x26FFFFFF),
    glassSpecular: Color(0x88FFFFFF),
    shadowCard: Color(0x0D000000),
    shadowNav: Color(0x22000000),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xB33C3C43),
    textMuted: Color(0x8C3C3C43),
    accentPrimary: Color(0xFF007AFF),
    accentPrimaryText: Color(0xFF0062CC),
    accentPrimaryBg: Color(0x21007AFF),
    onAccentPrimary: Color(0xFFFFFFFF),
    accentMint: Color(0xFF34C759),
    accentMintDark: Color(0xFF248A3D),
    accentMintBg: Color(0x2134C759),
    accentYellow: Color(0xFFFF9500),
    accentYellowText: Color(0xFFB25000),
    accentYellowBg: Color(0x24FF9500),
    accentBlue: Color(0xFF007AFF),
    accentBlueBg: Color(0x1F007AFF),
    accentPurple: Color(0xFFAF52DE),
    accentPurpleBg: Color(0x1FAF52DE),
    accentCoral: Color(0xFFFF3B30),
    accentCoralBg: Color(0x1FFF3B30),
  );

  static const dark = PomeloColors(
    isDark: true,
    bgPage: Color(0xFF000000),
    bgPageBottom: Color(0xFF0B0E16),
    bgCard: Color(0xD91C1C1E),
    bgCardSoft: Color(0x3D767680),
    bgCardHover: Color(0x52767680),
    bgNav: Color(0x8C1C1C1E),
    bgSheet: Color(0xD61C1C1E),
    borderSubtle: Color(0x1FFFFFFF),
    separator: Color(0x26FFFFFF),
    glassFill: Color(0x732C2C2E),
    glassFillStrong: Color(0xC23A3A3C),
    glassBorderTop: Color(0x47FFFFFF),
    glassBorderBottom: Color(0x12FFFFFF),
    glassSpecular: Color(0x29FFFFFF),
    shadowCard: Color(0x52000000),
    shadowNav: Color(0x80000000),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xB3EBEBF5),
    textMuted: Color(0x80EBEBF5),
    accentPrimary: Color(0xFF0A84FF),
    accentPrimaryText: Color(0xFF5EB0FF),
    accentPrimaryBg: Color(0x2E0A84FF),
    onAccentPrimary: Color(0xFFFFFFFF),
    accentMint: Color(0xFF30D158),
    accentMintDark: Color(0xFF45D969),
    accentMintBg: Color(0x2930D158),
    accentYellow: Color(0xFFFF9F0A),
    accentYellowText: Color(0xFFFFB340),
    accentYellowBg: Color(0x2BFF9F0A),
    accentBlue: Color(0xFF0A84FF),
    accentBlueBg: Color(0x2B0A84FF),
    accentPurple: Color(0xFFBF5AF2),
    accentPurpleBg: Color(0x2EBF5AF2),
    accentCoral: Color(0xFFFF453A),
    accentCoralBg: Color(0x2EFF453A),
  );

  @override
  PomeloColors copyWith({
    bool? isDark,
    Color? bgPage,
    Color? bgPageBottom,
    Color? bgCard,
    Color? bgCardSoft,
    Color? bgCardHover,
    Color? bgNav,
    Color? bgSheet,
    Color? borderSubtle,
    Color? separator,
    Color? glassFill,
    Color? glassFillStrong,
    Color? glassBorderTop,
    Color? glassBorderBottom,
    Color? glassSpecular,
    Color? shadowCard,
    Color? shadowNav,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accentPrimary,
    Color? accentPrimaryText,
    Color? accentPrimaryBg,
    Color? onAccentPrimary,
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
      isDark: isDark ?? this.isDark,
      bgPage: bgPage ?? this.bgPage,
      bgPageBottom: bgPageBottom ?? this.bgPageBottom,
      bgCard: bgCard ?? this.bgCard,
      bgCardSoft: bgCardSoft ?? this.bgCardSoft,
      bgCardHover: bgCardHover ?? this.bgCardHover,
      bgNav: bgNav ?? this.bgNav,
      bgSheet: bgSheet ?? this.bgSheet,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      separator: separator ?? this.separator,
      glassFill: glassFill ?? this.glassFill,
      glassFillStrong: glassFillStrong ?? this.glassFillStrong,
      glassBorderTop: glassBorderTop ?? this.glassBorderTop,
      glassBorderBottom: glassBorderBottom ?? this.glassBorderBottom,
      glassSpecular: glassSpecular ?? this.glassSpecular,
      shadowCard: shadowCard ?? this.shadowCard,
      shadowNav: shadowNav ?? this.shadowNav,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      accentPrimaryText: accentPrimaryText ?? this.accentPrimaryText,
      accentPrimaryBg: accentPrimaryBg ?? this.accentPrimaryBg,
      onAccentPrimary: onAccentPrimary ?? this.onAccentPrimary,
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
      isDark: t < 0.5 ? isDark : other.isDark,
      bgPage: Color.lerp(bgPage, other.bgPage, t)!,
      bgPageBottom: Color.lerp(bgPageBottom, other.bgPageBottom, t)!,
      bgCard: Color.lerp(bgCard, other.bgCard, t)!,
      bgCardSoft: Color.lerp(bgCardSoft, other.bgCardSoft, t)!,
      bgCardHover: Color.lerp(bgCardHover, other.bgCardHover, t)!,
      bgNav: Color.lerp(bgNav, other.bgNav, t)!,
      bgSheet: Color.lerp(bgSheet, other.bgSheet, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      separator: Color.lerp(separator, other.separator, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassFillStrong: Color.lerp(glassFillStrong, other.glassFillStrong, t)!,
      glassBorderTop: Color.lerp(glassBorderTop, other.glassBorderTop, t)!,
      glassBorderBottom:
          Color.lerp(glassBorderBottom, other.glassBorderBottom, t)!,
      glassSpecular: Color.lerp(glassSpecular, other.glassSpecular, t)!,
      shadowCard: Color.lerp(shadowCard, other.shadowCard, t)!,
      shadowNav: Color.lerp(shadowNav, other.shadowNav, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      accentPrimaryText:
          Color.lerp(accentPrimaryText, other.accentPrimaryText, t)!,
      accentPrimaryBg: Color.lerp(accentPrimaryBg, other.accentPrimaryBg, t)!,
      onAccentPrimary: Color.lerp(onAccentPrimary, other.onAccentPrimary, t)!,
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
              primary: colors.accentPrimary,
              onPrimary: colors.onAccentPrimary,
              secondary: colors.accentMint,
              onSecondary: Colors.white,
              error: colors.accentCoral,
              onError: Colors.white,
              surface: colors.bgCard,
              onSurface: colors.textPrimary,
            ),
      dividerColor: isWindows ? desktopPalette.borderSubtle : colors.separator,
      extensions: [colors],
      splashFactory: isWindows
          ? NoSplash.splashFactory
          : InkRipple.splashFactory,
      splashColor: isWindows
          ? null
          : colors.accentPrimary.withValues(alpha: 0.08),
      highlightColor: isWindows
          ? null
          : (isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.04)),
      textSelectionTheme: isWindows
          ? TextSelectionThemeData(
              cursorColor: desktopPalette.accentPrimary,
              selectionColor: desktopPalette.accentPrimary.withValues(
                alpha: 0.22,
              ),
              selectionHandleColor: desktopPalette.accentPrimary,
            )
          : TextSelectionThemeData(
              cursorColor: colors.accentPrimary,
              selectionColor: colors.accentPrimary.withValues(alpha: 0.22),
              selectionHandleColor: colors.accentPrimary,
            ),
      bottomSheetTheme: isWindows
          ? null
          : const BottomSheetThemeData(
              backgroundColor: Colors.transparent,
              elevation: 0,
              modalBarrierColor: Color(0x4D000000),
            ),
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

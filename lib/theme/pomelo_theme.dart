import 'dart:io';

import 'package:flutter/material.dart';

import '../desktop/desktop_theme.dart';

/// Semantic tokens for the Android surface system.
///
/// The mobile UI intentionally follows shadcn/ui's visual grammar: zinc
/// surfaces, restrained radii, 1px borders, and one clear primary action.
/// The extension keeps the existing names so feature code stays focused on
/// product state rather than duplicating palette decisions.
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
    bgPage: Color(0xFFFAFAFA),
    bgPageBottom: Color(0xFFF4F4F5),
    bgCard: Color(0xFFFFFFFF),
    bgCardSoft: Color(0xFFF4F4F5),
    bgCardHover: Color(0xFFE4E4E7),
    bgNav: Color(0xF2FFFFFF),
    bgSheet: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFE4E4E7),
    separator: Color(0xFFE4E4E7),
    glassFill: Color(0xFFFFFFFF),
    glassFillStrong: Color(0xFFFFFFFF),
    glassBorderTop: Color(0xFFFFFFFF),
    glassBorderBottom: Color(0xFFE4E4E7),
    glassSpecular: Color(0xFFFFFFFF),
    shadowCard: Color(0x0A000000),
    shadowNav: Color(0x14000000),
    textPrimary: Color(0xFF09090B),
    textSecondary: Color(0xFF52525B),
    textMuted: Color(0xFF71717A),
    accentPrimary: Color(0xFF2563EB),
    accentPrimaryText: Color(0xFF1D4ED8),
    accentPrimaryBg: Color(0xFFEFF6FF),
    onAccentPrimary: Color(0xFFFFFFFF),
    accentMint: Color(0xFF22C55E),
    accentMintDark: Color(0xFF15803D),
    accentMintBg: Color(0xFFF0FDF4),
    accentYellow: Color(0xFFF59E0B),
    accentYellowText: Color(0xFFB45309),
    accentYellowBg: Color(0xFFFFFBEB),
    accentBlue: Color(0xFF2563EB),
    accentBlueBg: Color(0xFFEFF6FF),
    accentPurple: Color(0xFF9333EA),
    accentPurpleBg: Color(0xFFFAF5FF),
    accentCoral: Color(0xFFDC2626),
    accentCoralBg: Color(0xFFFEF2F2),
  );

  static const dark = PomeloColors(
    isDark: true,
    bgPage: Color(0xFF09090B),
    bgPageBottom: Color(0xFF18181B),
    bgCard: Color(0xFF18181B),
    bgCardSoft: Color(0xFF27272A),
    bgCardHover: Color(0xFF3F3F46),
    bgNav: Color(0xF218181B),
    bgSheet: Color(0xFF18181B),
    borderSubtle: Color(0xFF3F3F46),
    separator: Color(0xFF27272A),
    glassFill: Color(0xFF18181B),
    glassFillStrong: Color(0xFF18181B),
    glassBorderTop: Color(0xFF52525B),
    glassBorderBottom: Color(0xFF3F3F46),
    glassSpecular: Color(0xFF52525B),
    shadowCard: Color(0x33000000),
    shadowNav: Color(0x66000000),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA1A1AA),
    textMuted: Color(0xFF71717A),
    accentPrimary: Color(0xFF60A5FA),
    accentPrimaryText: Color(0xFF93C5FD),
    accentPrimaryBg: Color(0xFF172554),
    onAccentPrimary: Color(0xFFFFFFFF),
    accentMint: Color(0xFF4ADE80),
    accentMintDark: Color(0xFF86EFAC),
    accentMintBg: Color(0xFF052E16),
    accentYellow: Color(0xFFFBBF24),
    accentYellowText: Color(0xFFFCD34D),
    accentYellowBg: Color(0xFF422006),
    accentBlue: Color(0xFF60A5FA),
    accentBlueBg: Color(0xFF172554),
    accentPurple: Color(0xFFC084FC),
    accentPurpleBg: Color(0xFF3B0764),
    accentCoral: Color(0xFFF87171),
    accentCoralBg: Color(0xFF450A0A),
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
      glassBorderBottom: Color.lerp(
        glassBorderBottom,
        other.glassBorderBottom,
        t,
      )!,
      glassSpecular: Color.lerp(glassSpecular, other.glassSpecular, t)!,
      shadowCard: Color.lerp(shadowCard, other.shadowCard, t)!,
      shadowNav: Color.lerp(shadowNav, other.shadowNav, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      accentPrimaryText: Color.lerp(
        accentPrimaryText,
        other.accentPrimaryText,
        t,
      )!,
      accentPrimaryBg: Color.lerp(accentPrimaryBg, other.accentPrimaryBg, t)!,
      onAccentPrimary: Color.lerp(onAccentPrimary, other.onAccentPrimary, t)!,
      accentMint: Color.lerp(accentMint, other.accentMint, t)!,
      accentMintDark: Color.lerp(accentMintDark, other.accentMintDark, t)!,
      accentMintBg: Color.lerp(accentMintBg, other.accentMintBg, t)!,
      accentYellow: Color.lerp(accentYellow, other.accentYellow, t)!,
      accentYellowText: Color.lerp(
        accentYellowText,
        other.accentYellowText,
        t,
      )!,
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
            bodyMedium: TextStyle(fontSize: 14, color: colors.textPrimary),
            bodySmall: TextStyle(fontSize: 12, color: colors.textSecondary),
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
      scaffoldBackgroundColor: isWindows
          ? desktopPalette.bgPageTop
          : colors.bgPage,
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
      cardTheme: isWindows
          ? null
          : CardThemeData(
              color: colors.bgCard,
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.borderSubtle),
              ),
            ),
      inputDecorationTheme: isWindows
          ? null
          : InputDecorationTheme(
              filled: true,
              fillColor: colors.bgCard,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.borderSubtle),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.accentPrimary, width: 1.5),
              ),
              hintStyle: TextStyle(color: colors.textMuted),
            ),
      elevatedButtonTheme: isWindows
          ? null
          : ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                elevation: 0,
                minimumSize: const Size(0, 42),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
      textButtonTheme: isWindows
          ? null
          : TextButtonThemeData(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
      bottomSheetTheme: isWindows
          ? null
          : BottomSheetThemeData(
              backgroundColor: colors.bgSheet,
              elevation: 0,
              modalBarrierColor: Colors.black54,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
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

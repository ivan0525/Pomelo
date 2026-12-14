import 'package:flutter/material.dart';

@immutable
class DesktopPalette {
  const DesktopPalette({
    required this.isDark,
    required this.bgPageTop,
    required this.bgPageBottom,
    required this.bgSidebar,
    required this.bgCard,
    required this.bgCardSoft,
    required this.bgCardHover,
    required this.borderSubtle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentPrimary,
    required this.accentPrimaryBg,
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
  final Color bgPageTop;
  final Color bgPageBottom;
  final Color bgSidebar;
  final Color bgCard;
  final Color bgCardSoft;
  final Color bgCardHover;
  final Color borderSubtle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentPrimary;
  final Color accentPrimaryBg;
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

  static const light = DesktopPalette(
    isDark: false,
    bgPageTop: Color(0xFFF6F8FC),
    bgPageBottom: Color(0xFFEEF2F8),
    bgSidebar: Color(0xFFEBEFF6),
    bgCard: Color(0xF5FFFFFF),
    bgCardSoft: Color(0xE8ECEFF5),
    bgCardHover: Color(0xFFE2E7F0),
    borderSubtle: Color(0x18000000),
    textPrimary: Color(0xFF14161B),
    textSecondary: Color(0xFF474D5B),
    textMuted: Color(0xFF6F7685),
    accentPrimary: Color(0xFF2563EB),
    accentPrimaryBg: Color(0x222563EB),
    accentMint: Color(0xFF5BB98C),
    accentMintDark: Color(0xFF348F64),
    accentMintBg: Color(0x265BB98C),
    accentYellow: Color(0xFFF4B860),
    accentYellowText: Color(0xFF8C5808),
    accentYellowBg: Color(0x38F4B860),
    accentBlue: Color(0xFF4F8FF0),
    accentBlueBg: Color(0x2B7EB6FF),
    accentPurple: Color(0xFF8B6EC4),
    accentPurpleBg: Color(0x30B39DDB),
    accentCoral: Color(0xFFDC5B52),
    accentCoralBg: Color(0x2BF28B82),
  );

  static const dark = DesktopPalette(
    isDark: true,
    bgPageTop: Color(0xFF121316),
    bgPageBottom: Color(0xFF17191E),
    bgSidebar: Color(0xFF16181D),
    bgCard: Color(0xEA24262C),
    bgCardSoft: Color(0xFF2C2F36),
    bgCardHover: Color(0xFF353840),
    borderSubtle: Color(0x1AFFFFFF),
    textPrimary: Color(0xFFF3F4F8),
    textSecondary: Color(0xFFB0B5C0),
    textMuted: Color(0xFF7E8390),
    accentPrimary: Color(0xFF3B82F6),
    accentPrimaryBg: Color(0x2B3B82F6),
    accentMint: Color(0xFF5DCE9C),
    accentMintDark: Color(0xFF5DCE9C),
    accentMintBg: Color(0x295DCE9C),
    accentYellow: Color(0xFFF5C270),
    accentYellowText: Color(0xFFF5C270),
    accentYellowBg: Color(0x29F5C270),
    accentBlue: Color(0xFF7EB8FF),
    accentBlueBg: Color(0x267EB8FF),
    accentPurple: Color(0xFFB9A8F0),
    accentPurpleBg: Color(0x29B9A8F0),
    accentCoral: Color(0xFFF58B82),
    accentCoralBg: Color(0x29F58B82),
  );

  static const String monoFontFamily = 'Cascadia Mono';
  static const List<String> monoFontFallback = [
    'Consolas',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
  ];

  static DesktopPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  Color delayColor(int? delay) {
    if (delay == null) return textMuted;
    if (delay <= 0) return accentCoral;
    if (delay < 150) return accentMintDark;
    if (delay < 300) return accentYellowText;
    return accentCoral;
  }

  ({Color bg, Color fg}) protocolColors(String tag) {
    switch (tag.toUpperCase()) {
      case 'VLESS':
      case 'VMESS':
        return (bg: accentBlueBg, fg: accentBlue);
      case 'HY2':
      case 'HY':
      case 'TUIC':
        return (bg: accentPurpleBg, fg: accentPurple);
      case 'TROJAN':
      case 'WG':
        return (bg: accentYellowBg, fg: accentYellowText);
      case 'SS':
      case 'SSR':
      case 'DIRECT':
        return (bg: accentMintBg, fg: accentMintDark);
      case 'REJECT':
        return (bg: accentCoralBg, fg: accentCoral);
      default:
        return (bg: bgCardSoft, fg: textSecondary);
    }
  }
}

class DesktopAmbientCanvas extends StatelessWidget {
  const DesktopAmbientCanvas({
    super.key,
    required this.isConnected,
    required this.child,
  });

  final bool isConnected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final glowColor = isConnected
        ? p.accentMint.withValues(alpha: p.isDark ? 0.11 : 0.12)
        : p.accentPrimary.withValues(alpha: 0.08);

    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: p.isDark ? Alignment.topLeft : Alignment.topCenter,
                end: p.isDark ? Alignment.bottomRight : Alignment.bottomCenter,
                colors: [p.bgPageTop, p.bgPageBottom],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 550),
              curve: Curves.easeInOut,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.88),
                  radius: 1.05,
                  colors: [glowColor, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }
}

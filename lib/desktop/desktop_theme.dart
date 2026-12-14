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
    bgPageTop: Color(0xFFF8F9FC),
    bgPageBottom: Color(0xFFF1F4F9),
    bgSidebar: Color(0xFFEDF1F7),
    bgCard: Color(0xE8FFFFFF),
    bgCardSoft: Color(0xD9EEF1F6),
    bgCardHover: Color(0xFFE5EAF2),
    borderSubtle: Color(0x14000000),
    textPrimary: Color(0xFF181A1F),
    textSecondary: Color(0xFF525763),
    textMuted: Color(0xFF7B8190),
    accentPrimary: Color(0xFF2563EB),
    accentPrimaryBg: Color(0x242563EB),
    accentMint: Color(0xFF5BB98C),
    accentMintDark: Color(0xFF439E72),
    accentMintBg: Color(0x295BB98C),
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

  static const dark = DesktopPalette(
    isDark: true,
    bgPageTop: Color(0xFF121316),
    bgPageBottom: Color(0xFF17191E),
    bgSidebar: Color(0xFF16181D),
    bgCard: Color(0xE025272C),
    bgCardSoft: Color(0xFF2C2F36),
    bgCardHover: Color(0xFF353840),
    borderSubtle: Color(0x14FFFFFF),
    textPrimary: Color(0xFFF1F2F6),
    textSecondary: Color(0xFFA2A6B0),
    textMuted: Color(0xFF717580),
    accentPrimary: Color(0xFF3B82F6),
    accentPrimaryBg: Color(0x293B82F6),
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

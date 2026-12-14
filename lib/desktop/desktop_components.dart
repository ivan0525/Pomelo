import 'package:flutter/material.dart';

import '../core/models/proxy_models.dart';
import 'desktop_theme.dart';

class DesktopSurfaceCard extends StatelessWidget {
  const DesktopSurfaceCard({
    super.key,
    required this.child,
    this.cornerRadius = 18,
    this.padding = const EdgeInsets.all(16),
    this.highlightedBorderColor,
    this.onTap,
  });

  final Widget child;
  final double cornerRadius;
  final EdgeInsetsGeometry padding;
  final Color? highlightedBorderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final radius = BorderRadius.circular(cornerRadius);
    final borderColor = highlightedBorderColor ?? p.borderSubtle;
    final borderWidth = highlightedBorderColor != null ? 1.4 : 0.85;

    final decoration = BoxDecoration(
      color: p.bgCard,
      borderRadius: radius,
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: p.isDark ? 0.28 : 0.045),
          blurRadius: p.isDark ? 14 : 12,
          offset: const Offset(0, 4),
        ),
      ],
    );

    if (onTap == null) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: decoration,
        padding: padding,
        child: child,
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: decoration,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          hoverColor: p.bgCardHover.withValues(alpha: 0.45),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class DesktopGlassButton extends StatefulWidget {
  const DesktopGlassButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.prominent = false,
    this.tint,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.borderRadius = 999,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool prominent;
  final Color? tint;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final String? tooltip;

  @override
  State<DesktopGlassButton> createState() => _DesktopGlassButtonState();
}

class _DesktopGlassButtonState extends State<DesktopGlassButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final disabled = widget.onPressed == null;
    final accent = widget.tint ?? p.accentPrimary;

    Color bg;
    Color fg;
    Color border;
    if (widget.prominent) {
      bg = disabled
          ? accent.withValues(alpha: 0.42)
          : (_hovered ? accent.withValues(alpha: 0.90) : accent);
      fg = Colors.white;
      border = Colors.white.withValues(alpha: p.isDark ? 0.16 : 0.22);
    } else if (widget.tint != null) {
      bg = accent.withValues(alpha: _hovered && !disabled ? 0.20 : 0.12);
      fg = disabled ? accent.withValues(alpha: 0.45) : accent;
      border = accent.withValues(alpha: 0.28);
    } else {
      bg = _hovered && !disabled
          ? p.bgCardHover
          : (p.isDark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.white.withValues(alpha: 0.85));
      fg = disabled ? p.textMuted : p.textPrimary;
      border = p.borderSubtle;
    }

    Widget button = MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: border, width: 0.85),
            boxShadow: [
              if (!disabled && (widget.prominent || !p.isDark))
                BoxShadow(
                  color: widget.prominent
                      ? accent.withValues(alpha: 0.24)
                      : Colors.black.withValues(alpha: 0.04),
                  blurRadius: widget.prominent ? 10 : 4,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: IconTheme(
            data: IconThemeData(color: fg, size: 15),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

class DesktopSearchCapsule extends StatelessWidget {
  const DesktopSearchCapsule({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.borderSubtle, width: 0.85),
        boxShadow: [
          if (!p.isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 16, color: p.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: TextStyle(fontSize: 13, color: p.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hintText,
                hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  controller.clear();
                  onChanged('');
                },
                child: Icon(Icons.cancel_rounded, size: 15, color: p.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class DesktopSegmentedControl<T> extends StatelessWidget {
  const DesktopSegmentedControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.prominentSelection = false,
    this.height = 34,
  });

  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool prominentSelection;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.borderSubtle, width: 0.85),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: items.map((item) {
          final isSelected = item.value == selected;
          final fill = isSelected
              ? (prominentSelection
                    ? p.accentPrimary
                    : (p.isDark ? p.bgCardHover : Colors.white))
              : Colors.transparent;
          final fg = isSelected
              ? (prominentSelection ? Colors.white : p.textPrimary)
              : p.textSecondary;
          return Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onSelected(item.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: p.isDark ? 0.25 : 0.08,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 1.5),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class DesktopLiquidModeControl extends StatelessWidget {
  const DesktopLiquidModeControl({
    super.key,
    required this.selectedMode,
    required this.isConnected,
    required this.isEn,
    required this.onSelect,
  });

  final ProxyMode selectedMode;
  final bool isConnected;
  final bool isEn;
  final ValueChanged<ProxyMode> onSelect;

  IconData _iconFor(ProxyMode mode) {
    switch (mode) {
      case ProxyMode.rule:
        return Icons.alt_route_rounded;
      case ProxyMode.global:
        return Icons.public_rounded;
      case ProxyMode.direct:
        return Icons.arrow_circle_right_outlined;
    }
  }

  String _labelFor(ProxyMode mode) => isEn ? mode.enLabel : mode.zhLabel;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    const modes = ProxyMode.values;
    final selectedIndex = modes.indexOf(selectedMode);

    return SizedBox(
      width: 324,
      height: 42,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const pad = 4.0;
          final innerWidth = constraints.maxWidth - pad * 2;
          final segWidth = innerWidth / modes.length;
          final thumbHeight = constraints.maxHeight - pad * 2;

          return Container(
            padding: const EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.11)
                    : p.borderSubtle,
                width: 0.85,
              ),
            ),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  left: selectedIndex * segWidth,
                  top: 0,
                  width: segWidth,
                  height: thumbHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      color: isConnected
                          ? (p.isDark
                                ? p.accentMint.withValues(alpha: 0.22)
                                : Color.alphaBlend(
                                    p.accentMint.withValues(alpha: 0.14),
                                    Colors.white,
                                  ))
                          : (p.isDark
                                ? Colors.white.withValues(alpha: 0.14)
                                : Colors.white.withValues(alpha: 0.94)),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: p.isDark ? 0.22 : 0.82,
                        ),
                        width: 0.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: p.isDark ? 0.28 : 0.09,
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: modes.map((mode) {
                    final active = mode == selectedMode;
                    final fg = active
                        ? (p.isDark ? Colors.white : const Color(0xFF141210))
                        : p.textSecondary;
                    return Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelect(mode),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(_iconFor(mode), size: 14, color: fg),
                                const SizedBox(width: 6),
                                Text(
                                  _labelFor(mode),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: fg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class DesktopSwitch extends StatelessWidget {
  const DesktopSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final disabled = onChanged == null;
    return MouseRegion(
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: disabled ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 40,
          height: 23,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: value
                ? p.accentPrimary.withValues(alpha: disabled ? 0.45 : 1.0)
                : (p.isDark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.black.withValues(alpha: 0.14)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DesktopEmptyState extends StatelessWidget {
  const DesktopEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: p.bgCardSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 26, color: p.textMuted),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            if (description != null && description!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                description!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: p.textSecondary),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

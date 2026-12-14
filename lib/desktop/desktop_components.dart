import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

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
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    this.minHeight = 34,
    this.borderRadius = 999,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool prominent;
  final Color? tint;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final double borderRadius;
  final String? tooltip;

  @override
  State<DesktopGlassButton> createState() => _DesktopGlassButtonState();
}

class _DesktopGlassButtonState extends State<DesktopGlassButton> {
  bool _hovered = false;
  bool _pressed = false;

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
          : (_pressed
                ? accent.withValues(alpha: 0.82)
                : (_hovered ? accent.withValues(alpha: 0.92) : accent));
      fg = Colors.white;
      border = Colors.white.withValues(alpha: p.isDark ? 0.16 : 0.22);
    } else if (widget.tint != null) {
      bg = accent.withValues(
        alpha: disabled ? 0.08 : (_pressed ? 0.24 : (_hovered ? 0.18 : 0.11)),
      );
      fg = disabled ? accent.withValues(alpha: 0.45) : accent;
      border = accent.withValues(alpha: disabled ? 0.18 : 0.28);
    } else {
      bg = disabled
          ? (p.isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.white.withValues(alpha: 0.55))
          : (_pressed
                ? p.bgCardHover
                : (_hovered
                      ? (p.isDark
                            ? Colors.white.withValues(alpha: 0.11)
                            : Colors.white)
                      : (p.isDark
                            ? Colors.white.withValues(alpha: 0.07)
                            : Colors.white.withValues(alpha: 0.90))));
      fg = disabled ? p.textMuted : p.textPrimary;
      border = _hovered && !disabled
          ? (p.isDark
                ? Colors.white.withValues(alpha: 0.18)
                : Colors.black.withValues(alpha: 0.14))
          : p.borderSubtle;
    }

    Widget button = MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
        onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          constraints: BoxConstraints(minHeight: widget.minHeight),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: border, width: 0.85),
            boxShadow: [
              if (!disabled && (widget.prominent || !p.isDark))
                BoxShadow(
                  color: widget.prominent
                      ? accent.withValues(alpha: _hovered ? 0.30 : 0.22)
                      : Colors.black.withValues(alpha: 0.04),
                  blurRadius: widget.prominent ? 10 : 5,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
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
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

class DesktopIconButton extends StatefulWidget {
  const DesktopIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 32,
    this.iconSize = 16,
    this.iconColor,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final Color? iconColor;
  final bool active;

  @override
  State<DesktopIconButton> createState() => _DesktopIconButtonState();
}

class _DesktopIconButtonState extends State<DesktopIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final disabled = widget.onPressed == null;
    final hoverBg = p.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFF0F172A).withValues(alpha: 0.06);
    final bg = widget.active
        ? p.accentPrimaryBg
        : (_hovered && !disabled ? hoverBg : hoverBg.withValues(alpha: 0.0));
    final fg = widget.active
        ? p.accentPrimary
        : (disabled
              ? p.textMuted
              : (widget.iconColor ??
                    (_hovered ? p.textPrimary : p.textSecondary)));

    Widget button = MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Icon(widget.icon, size: widget.iconSize, color: fg),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

class DesktopTogglePill extends StatefulWidget {
  const DesktopTogglePill({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.icon,
    this.tooltip,
    this.height = 34,
  });

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final String? tooltip;
  final double height;

  @override
  State<DesktopTogglePill> createState() => _DesktopTogglePillState();
}

class _DesktopTogglePillState extends State<DesktopTogglePill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final active = widget.value;

    final bg = active
        ? p.accentPrimary.withValues(
            alpha: p.isDark
                ? (_hovered ? 0.28 : 0.22)
                : (_hovered ? 0.16 : 0.12),
          )
        : (_hovered
              ? (p.isDark
                    ? Colors.white.withValues(alpha: 0.11)
                    : Colors.white)
              : (p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.88)));

    final border = active
        ? p.accentPrimary.withValues(alpha: p.isDark ? 0.45 : 0.36)
        : p.borderSubtle;

    final fg = active
        ? p.accentPrimary
        : (_hovered ? p.textPrimary : p.textSecondary);

    Widget pill = Semantics(
      button: true,
      toggled: active,
      label: widget.label,
      child: MouseRegion(
        hitTestBehavior: HitTestBehavior.opaque,
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onChanged(!active),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border, width: 0.9),
              boxShadow: [
                if (!p.isDark && !active)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 5,
                    offset: const Offset(0, 1.5),
                  ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 14, color: fg),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active
                        ? p.accentPrimary
                        : p.textMuted.withValues(alpha: 0.42),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      pill = Tooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

class DesktopMenuOption<T> {
  const DesktopMenuOption({
    required this.value,
    required this.label,
    this.icon,
    this.destructive = false,
    this.dividerBefore = false,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool destructive;
  final bool dividerBefore;
}

Future<T?> showDesktopPopoverMenu<T>({
  required BuildContext context,
  required Rect anchorRect,
  required List<DesktopMenuOption<T>> items,
  T? selectedValue,
  bool alignRight = false,
  double minWidth = 156,
  double maxWidth = 240,
}) {
  return Navigator.of(context, rootNavigator: true).push<T>(
    _DesktopPopoverRoute<T>(
      anchorRect: anchorRect,
      items: items,
      selectedValue: selectedValue,
      alignRight: alignRight,
      minWidth: minWidth,
      maxWidth: maxWidth,
    ),
  );
}

class _DesktopPopoverRoute<T> extends PopupRoute<T> {
  _DesktopPopoverRoute({
    required this.anchorRect,
    required this.items,
    this.selectedValue,
    required this.alignRight,
    required this.minWidth,
    required this.maxWidth,
  });

  final Rect anchorRect;
  final List<DesktopMenuOption<T>> items;
  final T? selectedValue;
  final bool alignRight;
  final double minWidth;
  final double maxWidth;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 145);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 105);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _DesktopPopoverMenuOverlay<T>(
      anchorRect: anchorRect,
      items: items,
      selectedValue: selectedValue,
      alignRight: alignRight,
      minWidth: minWidth,
      maxWidth: maxWidth,
      animation: animation,
    );
  }
}

class _DesktopPopoverMenuOverlay<T> extends StatefulWidget {
  const _DesktopPopoverMenuOverlay({
    required this.anchorRect,
    required this.items,
    required this.selectedValue,
    required this.alignRight,
    required this.minWidth,
    required this.maxWidth,
    required this.animation,
  });

  final Rect anchorRect;
  final List<DesktopMenuOption<T>> items;
  final T? selectedValue;
  final bool alignRight;
  final double minWidth;
  final double maxWidth;
  final Animation<double> animation;

  @override
  State<_DesktopPopoverMenuOverlay<T>> createState() =>
      _DesktopPopoverMenuOverlayState<T>();
}

class _DesktopPopoverMenuOverlayState<T>
    extends State<_DesktopPopoverMenuOverlay<T>> {
  int? _hoveredIndex;

  @override
  void initState() {
    super.initState();
    final selectedIdx = widget.items.indexWhere(
      (item) => item.value == widget.selectedValue,
    );
    if (selectedIdx >= 0) {
      _hoveredIndex = selectedIdx;
    }
  }

  void _moveSelection(int delta) {
    if (widget.items.isEmpty) return;
    setState(() {
      if (_hoveredIndex == null) {
        _hoveredIndex = delta > 0 ? 0 : widget.items.length - 1;
      } else {
        _hoveredIndex =
            (_hoveredIndex! + delta + widget.items.length) %
            widget.items.length;
      }
    });
  }

  void _confirmSelection() {
    final idx = _hoveredIndex;
    if (idx != null && idx >= 0 && idx < widget.items.length) {
      Navigator.of(context).pop(widget.items[idx].value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final media = MediaQuery.of(context);
    final screen = media.size;
    const edgeMargin = 10.0;
    const gap = 5.0;

    final dividerCount = widget.items.where((e) => e.dividerBefore).length;
    final estimatedHeight =
        widget.items.length * 34.0 + dividerCount * 9.0 + 12.0;
    final menuWidth = widget.anchorRect.width
        .clamp(widget.minWidth, widget.maxWidth)
        .toDouble();

    final spaceBelow = screen.height - widget.anchorRect.bottom - edgeMargin;
    final spaceAbove = widget.anchorRect.top - edgeMargin;
    final openUpwards = spaceBelow < estimatedHeight && spaceAbove > spaceBelow;

    double left = widget.alignRight
        ? widget.anchorRect.right - menuWidth
        : widget.anchorRect.left;
    left = left.clamp(
      edgeMargin,
      (screen.width - menuWidth - edgeMargin).clamp(edgeMargin, screen.width),
    );

    final double top = openUpwards
        ? (widget.anchorRect.top - gap - estimatedHeight).clamp(
            edgeMargin,
            screen.height - edgeMargin,
          )
        : (widget.anchorRect.bottom + gap).clamp(
            edgeMargin,
            (screen.height - estimatedHeight - edgeMargin).clamp(
              edgeMargin,
              screen.height,
            ),
          );

    final curved = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final alignment = openUpwards
        ? (widget.alignRight ? Alignment.bottomRight : Alignment.bottomLeft)
        : (widget.alignRight ? Alignment.topRight : Alignment.topLeft);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _moveSelection(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _moveSelection(-1),
        const SingleActivator(LogicalKeyboardKey.enter): _confirmSelection,
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: FadeTransition(
                opacity: curved,
                child: AnimatedBuilder(
                  animation: curved,
                  builder: (context, child) {
                    final dy = (openUpwards ? 6.0 : -6.0) * (1.0 - curved.value);
                    final scale = 0.96 + 0.04 * curved.value;
                    return Transform.translate(
                      offset: Offset(0, dy),
                      child: Transform.scale(
                        scale: scale,
                        alignment: alignment,
                        child: child,
                      ),
                    );
                  },
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: p.isDark ? 0.42 : 0.12,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: p.isDark ? 0.22 : 0.04,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: p.isDark
                                  ? const Color(0xEE23262E)
                                  : const Color(0xF5FFFFFF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: p.isDark
                                    ? Colors.white.withValues(alpha: 0.13)
                                    : Colors.black.withValues(alpha: 0.09),
                                width: 0.9,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < widget.items.length; i++) ...[
                                  if (widget.items[i].dividerBefore)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: p.borderSubtle,
                                      ),
                                    ),
                                  _DesktopPopoverRow<T>(
                                    option: widget.items[i],
                                    selected:
                                        widget.selectedValue != null &&
                                        widget.items[i].value ==
                                            widget.selectedValue,
                                    highlighted: _hoveredIndex == i,
                                    onHover: (hovered) {
                                      setState(() {
                                        _hoveredIndex = hovered ? i : null;
                                      });
                                    },
                                    onTap: () => Navigator.of(
                                      context,
                                    ).pop(widget.items[i].value),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopPopoverRow<T> extends StatelessWidget {
  const _DesktopPopoverRow({
    required this.option,
    required this.selected,
    required this.highlighted,
    required this.onHover,
    required this.onTap,
  });

  final DesktopMenuOption<T> option;
  final bool selected;
  final bool highlighted;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final isDestructive = option.destructive;

    final hoverBase = isDestructive
        ? p.accentCoral
        : (p.isDark ? Colors.white : p.accentPrimary);
    Color bg = hoverBase.withValues(alpha: 0.0);
    if (highlighted) {
      bg = isDestructive
          ? p.accentCoralBg
          : (p.isDark
                ? Colors.white.withValues(alpha: 0.10)
                : p.accentPrimary.withValues(alpha: 0.10));
    } else if (selected) {
      bg = p.isDark
          ? Colors.white.withValues(alpha: 0.05)
          : Colors.black.withValues(alpha: 0.035);
    }

    final fg = isDestructive
        ? p.accentCoral
        : (highlighted && !p.isDark ? p.accentPrimary : p.textPrimary);

    return MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (option.icon != null) ...[
                Icon(
                  option.icon,
                  size: 15,
                  color: isDestructive
                      ? p.accentCoral
                      : (highlighted ? p.accentPrimary : p.textSecondary),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_rounded, size: 15, color: p.accentPrimary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DesktopSelect<T> extends StatefulWidget {
  const DesktopSelect({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.borderRadius = 10,
    this.minMenuWidth = 148,
    this.alignRight = false,
    this.height = 34,
    this.tooltip,
  });

  final T value;
  final List<DesktopMenuOption<T>> items;
  final ValueChanged<T> onChanged;
  final double borderRadius;
  final double minMenuWidth;
  final bool alignRight;
  final double height;
  final String? tooltip;

  @override
  State<DesktopSelect<T>> createState() => _DesktopSelectState<T>();
}

class _DesktopSelectState<T> extends State<DesktopSelect<T>> {
  final GlobalKey _triggerKey = GlobalKey();
  bool _hovered = false;
  bool _open = false;

  Future<void> _openMenu() async {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;

    setState(() => _open = true);
    try {
      final picked = await showDesktopPopoverMenu<T>(
        context: context,
        anchorRect: rect,
        items: widget.items,
        selectedValue: widget.value,
        alignRight: widget.alignRight,
        minWidth: widget.minMenuWidth,
      );
      if (picked != null && mounted) {
        widget.onChanged(picked);
      }
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final current = widget.items.firstWhere(
      (item) => item.value == widget.value,
      orElse: () => widget.items.first,
    );

    final bg = _open
        ? (p.isDark ? p.bgCardHover : Colors.white)
        : (_hovered
              ? (p.isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.white)
              : (p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.white.withValues(alpha: 0.88)));

    final border = _open
        ? p.accentPrimary.withValues(alpha: 0.65)
        : (_hovered
              ? (p.isDark
                    ? Colors.white.withValues(alpha: 0.18)
                    : Colors.black.withValues(alpha: 0.14))
              : p.borderSubtle);

    Widget trigger = MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: _triggerKey,
        behavior: HitTestBehavior.opaque,
        onTap: _openMenu,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: widget.height,
          padding: const EdgeInsets.only(left: 12, right: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: border, width: _open ? 1.1 : 0.85),
            boxShadow: [
              if (!p.isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 5,
                  offset: const Offset(0, 1.5),
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current.icon != null) ...[
                Icon(current.icon, size: 14, color: p.textSecondary),
                const SizedBox(width: 6),
              ],
              Text(
                current.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.unfold_more_rounded,
                size: 15,
                color: _open ? p.accentPrimary : p.textMuted,
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      trigger = Tooltip(message: widget.tooltip!, child: trigger);
    }
    return trigger;
  }
}

class DesktopMenuButton<T> extends StatefulWidget {
  const DesktopMenuButton({
    super.key,
    required this.items,
    required this.onSelected,
    required this.builder,
    this.alignRight = true,
    this.minMenuWidth = 176,
    this.maxMenuWidth = 240,
  });

  final List<DesktopMenuOption<T>> items;
  final ValueChanged<T> onSelected;
  final Widget Function(
    BuildContext context,
    bool isOpen,
    VoidCallback openMenu,
  )
  builder;
  final bool alignRight;
  final double minMenuWidth;
  final double maxMenuWidth;

  @override
  State<DesktopMenuButton<T>> createState() => _DesktopMenuButtonState<T>();
}

class _DesktopMenuButtonState<T> extends State<DesktopMenuButton<T>> {
  final GlobalKey _triggerKey = GlobalKey();
  bool _open = false;

  Future<void> _openMenu() async {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final offset = box.localToGlobal(Offset.zero);
    final rect = offset & box.size;

    setState(() => _open = true);
    try {
      final picked = await showDesktopPopoverMenu<T>(
        context: context,
        anchorRect: rect,
        items: widget.items,
        alignRight: widget.alignRight,
        minWidth: widget.minMenuWidth,
        maxWidth: widget.maxMenuWidth,
      );
      if (picked != null && mounted) {
        widget.onSelected(picked);
      }
    } finally {
      if (mounted) setState(() => _open = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: _triggerKey,
      child: widget.builder(context, _open, _openMenu),
    );
  }
}

class DesktopSearchCapsule extends StatefulWidget {
  const DesktopSearchCapsule({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.clearTooltip,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final String? clearTooltip;

  @override
  State<DesktopSearchCapsule> createState() => _DesktopSearchCapsuleState();
}

class _DesktopSearchCapsuleState extends State<DesktopSearchCapsule> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted && _focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _focused
            ? (p.isDark ? p.bgCardSoft : Colors.white)
            : (p.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.white.withValues(alpha: 0.88)),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: _focused
              ? p.accentPrimary.withValues(alpha: 0.65)
              : p.borderSubtle,
          width: _focused ? 1.1 : 0.85,
        ),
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
          Icon(
            Icons.search_rounded,
            size: 15,
            color: _focused ? p.accentPrimary : p.textMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              onChanged: widget.onChanged,
              style: TextStyle(fontSize: 13, color: p.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: widget.hintText,
                hintStyle: TextStyle(fontSize: 13, color: p.textMuted),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (widget.controller.text.isNotEmpty)
            Tooltip(
              message: widget.clearTooltip ?? '',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    widget.controller.clear();
                    widget.onChanged('');
                  },
                  child: Icon(
                    Icons.cancel_rounded,
                    size: 15,
                    color: p.textMuted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DesktopSegmentedControl<T> extends StatefulWidget {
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
  State<DesktopSegmentedControl<T>> createState() =>
      _DesktopSegmentedControlState<T>();
}

class _DesktopSegmentedControlState<T>
    extends State<DesktopSegmentedControl<T>> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final selectedIndex = widget.items
        .indexWhere((item) => item.value == widget.selected)
        .clamp(0, widget.items.length - 1);

    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const pad = 3.0;
          final innerWidth = (constraints.maxWidth - pad * 2).clamp(
            0.0,
            double.infinity,
          );
          final segWidth = widget.items.isEmpty
              ? 0.0
              : innerWidth / widget.items.length;
          final thumbHeight = constraints.maxHeight - pad * 2;
          final thumbColor = widget.prominentSelection
              ? p.accentPrimary
              : (p.isDark ? p.bgCardHover : Colors.white);

          return Container(
            padding: const EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.055),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: p.borderSubtle, width: 0.85),
            ),
            child: Stack(
              children: [
                if (segWidth > 0)
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: selectedIndex * segWidth,
                    top: 0,
                    width: segWidth,
                    height: thumbHeight,
                    child: Container(
                      decoration: BoxDecoration(
                        color: thumbColor,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: widget.prominentSelection
                                ? p.accentPrimary.withValues(alpha: 0.25)
                                : Colors.black.withValues(
                                    alpha: p.isDark ? 0.28 : 0.08,
                                  ),
                            blurRadius: 6,
                            offset: const Offset(0, 1.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                Row(
                  children: [
                    for (var i = 0; i < widget.items.length; i++)
                      Expanded(
                        child: MouseRegion(
                          hitTestBehavior: HitTestBehavior.opaque,
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => setState(() => _hoveredIndex = i),
                          onExit: (_) => setState(() => _hoveredIndex = null),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                widget.onSelected(widget.items[i].value),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  widget.items[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: i == selectedIndex
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: i == selectedIndex
                                        ? (widget.prominentSelection
                                              ? Colors.white
                                              : p.textPrimary)
                                        : (_hoveredIndex == i
                                              ? p.textPrimary
                                              : p.textSecondary),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class DesktopLiquidModeControl extends StatefulWidget {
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

  @override
  State<DesktopLiquidModeControl> createState() =>
      _DesktopLiquidModeControlState();
}

class _DesktopLiquidModeControlState extends State<DesktopLiquidModeControl>
    with TickerProviderStateMixin {
  static const double _width = 332;
  static const double _height = 44;
  static const double _pad = 4;
  static const List<ProxyMode> _modes = ProxyMode.values;
  static const SpringDescription _slideSpring = SpringDescription(
    mass: 1.0,
    stiffness: 340.0,
    damping: 26.0,
  );

  late final AnimationController _posController;
  late final AnimationController _liftController;
  Timer? _flightTimer;

  late ProxyMode _displayedMode;
  ProxyMode? _hoveredMode;
  bool _isDragging = false;
  double _dragGrabOffset = 0;
  double _dragVelocity = 0;

  double get _innerWidth => _width - _pad * 2;
  double get _segWidth => _innerWidth / _modes.length;
  double get _thumbHeight => _height - _pad * 2;
  double get _maxThumbX => _innerWidth - _segWidth;

  double _xForMode(ProxyMode mode) {
    final idx = _modes.indexOf(mode).clamp(0, _modes.length - 1);
    return idx * _segWidth;
  }

  @override
  void initState() {
    super.initState();
    _displayedMode = widget.selectedMode;
    _posController = AnimationController.unbounded(
      vsync: this,
      value: _xForMode(_displayedMode),
    );
    _liftController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 190),
      reverseDuration: const Duration(milliseconds: 240),
    );
  }

  @override
  void didUpdateWidget(covariant DesktopLiquidModeControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && widget.selectedMode != _displayedMode) {
      _displayedMode = widget.selectedMode;
      _triggerClickFlight();
      _animateThumbTo(_xForMode(_displayedMode));
    }
  }

  @override
  void dispose() {
    _flightTimer?.cancel();
    _posController.dispose();
    _liftController.dispose();
    super.dispose();
  }

  void _animateThumbTo(double targetX, {double velocity = 0}) {
    final sim = SpringSimulation(
      _slideSpring,
      _posController.value,
      targetX.clamp(0.0, _maxThumbX),
      velocity,
    );
    _posController.animateWith(sim);
  }

  void _triggerClickFlight() {
    _flightTimer?.cancel();
    _liftController.animateTo(1.0, curve: Curves.easeOutCubic);
    _flightTimer = Timer(const Duration(milliseconds: 230), () {
      if (!mounted || _isDragging) return;
      _liftController.animateTo(0.0, curve: Curves.easeOutCubic);
    });
  }

  void _selectModeByClick(double localX) {
    final relX = (localX - _pad).clamp(0.0, _innerWidth - 0.01);
    final idx = (relX / _segWidth).floor().clamp(0, _modes.length - 1);
    final targetMode = _modes[idx];
    if (targetMode != _displayedMode) {
      _displayedMode = targetMode;
      _triggerClickFlight();
      _animateThumbTo(_xForMode(targetMode));
    }
    if (targetMode != widget.selectedMode) {
      widget.onSelect(targetMode);
    }
  }

  void _handleDragStart(DragStartDetails details) {
    _flightTimer?.cancel();
    _posController.stop();
    final relX = details.localPosition.dx - _pad;
    final currentX = _posController.value;
    if (relX >= currentX && relX <= currentX + _segWidth) {
      _dragGrabOffset = relX - currentX;
    } else {
      _dragGrabOffset = _segWidth / 2;
      _posController.value = (relX - _dragGrabOffset).clamp(0.0, _maxThumbX);
    }
    setState(() {
      _isDragging = true;
      _dragVelocity = 0;
    });
    _liftController.animateTo(1.0, curve: Curves.easeOutCubic);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final relX = details.localPosition.dx - _pad;
    final nextX = (relX - _dragGrabOffset).clamp(0.0, _maxThumbX);
    _dragVelocity = details.delta.dx;
    _posController.value = nextX;
  }

  void _handleDragEnd({double velocityPxPerSec = 0}) {
    final projectedCenter =
        _posController.value +
        _segWidth / 2 +
        (velocityPxPerSec * 0.035).clamp(-_segWidth * 0.45, _segWidth * 0.45);
    final idx = (projectedCenter / _segWidth)
        .floor()
        .clamp(0, _modes.length - 1);
    final targetMode = _modes[idx];

    setState(() {
      _isDragging = false;
      _dragVelocity = 0;
      _displayedMode = targetMode;
    });
    _liftController.animateTo(0.0, curve: Curves.easeOutCubic);
    _animateThumbTo(
      _xForMode(targetMode),
      velocity: velocityPxPerSec.clamp(-900.0, 900.0),
    );
    if (targetMode != widget.selectedMode) {
      widget.onSelect(targetMode);
    }
  }

  void _updateHover(Offset localPos) {
    final relX = localPos.dx - _pad;
    final idx = (relX / _segWidth).floor().clamp(0, _modes.length - 1);
    final mode = _modes[idx];
    if (_hoveredMode != mode) {
      setState(() => _hoveredMode = mode);
    }
  }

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

  String _labelFor(ProxyMode mode) => widget.isEn ? mode.enLabel : mode.zhLabel;

  Widget _buildLabelsRow(
    DesktopPalette p, {
    required bool activePass,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _pad),
      child: Row(
        children: _modes.map((mode) {
          final isHovered = !activePass && !_isDragging && mode == _hoveredMode;
          final Color fg;
          if (activePass) {
            fg = p.isDark ? Colors.white : const Color(0xFF121418);
          } else if (isHovered) {
            fg = p.textPrimary.withValues(alpha: 0.90);
          } else {
            fg = p.textSecondary;
          }

          return SizedBox(
            width: _segWidth,
            height: _height,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_iconFor(mode), size: 14, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    _labelFor(mode),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: activePass
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final hoveredIndex = _hoveredMode == null || _isDragging
        ? null
        : _modes.indexOf(_hoveredMode!);

    return SizedBox(
      width: _width,
      height: _height,
      child: MouseRegion(
        hitTestBehavior: HitTestBehavior.opaque,
        cursor: _isDragging
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.click,
        onHover: (event) => _updateHover(event.localPosition),
        onExit: (_) {
          if (_hoveredMode != null) {
            setState(() => _hoveredMode = null);
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _selectModeByClick(details.localPosition.dx),
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: (details) => _handleDragEnd(
            velocityPxPerSec: details.primaryVelocity ?? 0,
          ),
          onHorizontalDragCancel: () => _handleDragEnd(),
          child: AnimatedBuilder(
            animation: Listenable.merge([_posController, _liftController]),
            builder: (context, _) {
              final lift = Curves.easeOutCubic.transform(_liftController.value);
              final currentX = _posController.value.clamp(0.0, _maxThumbX);
              final speedStretch = _isDragging
                  ? (_dragVelocity.abs() * 0.0025).clamp(0.0, 0.03)
                  : 0.0;
              final scaleX =
                  lerpDouble(1.0, _isDragging ? 1.065 : 1.045, lift)! +
                  speedStretch;
              final scaleY = lerpDouble(1.0, _isDragging ? 1.18 : 1.12, lift)!;

              final thumbW = _segWidth * scaleX;
              final thumbH = _thumbHeight * scaleY;
              final centerX = _pad + currentX + _segWidth / 2;
              final centerY = _height / 2;
              final thumbRect = Rect.fromCenter(
                center: Offset(centerX, centerY),
                width: thumbW,
                height: thumbH,
              );
              final thumbRRect = RRect.fromRectAndRadius(
                thumbRect,
                Radius.circular(thumbH / 2),
              );

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Layer 1: Recessed translucent Liquid Glass trough
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: CustomPaint(
                          painter: _LiquidTrackPainter(
                            palette: p,
                            hoveredIndex: hoveredIndex,
                            segmentCount: _modes.length,
                            pad: _pad,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Layer 2: Inactive labels inverse-clipped out under glass lens
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: ClipPath(
                          clipper: _InverseRRectClipper(thumbRRect),
                          child: _buildLabelsRow(p, activePass: false),
                        ),
                      ),
                    ),
                  ),

                  // Layer 3: Elevated contact + ambient shadow beneath the glass lens
                  Positioned.fromRect(
                    rect: thumbRect,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: p.isDark
                                    ? lerpDouble(0.30, 0.44, lift)!
                                    : lerpDouble(0.08, 0.13, lift)!,
                              ),
                              blurRadius: lerpDouble(9, 16, lift)!,
                              spreadRadius: lerpDouble(-0.5, 0.2, lift)!,
                              offset: Offset(0, lerpDouble(2.5, 5.0, lift)!),
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: p.isDark ? 0.20 : 0.05,
                              ),
                              blurRadius: lerpDouble(2.5, 4.5, lift)!,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Layer 4: Liquid Glass optical lens capsule
                  Positioned.fromRect(
                    rect: thumbRect,
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: lerpDouble(14, 5, lift)!,
                            sigmaY: lerpDouble(14, 5, lift)!,
                          ),
                          child: CustomPaint(
                            painter: _LiquidGlassLensPainter(
                              palette: p,
                              isConnected: widget.isConnected,
                              lift: lift,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Layer 5: Crisp active labels clipped to the glass lens with subtle refraction zoom
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipPath(
                        clipper: _RRectClipper(thumbRRect),
                        child: Transform.scale(
                          scale: 1.0 + 0.04 * lift,
                          alignment: Alignment.center,
                          origin: Offset(
                            centerX - _width / 2,
                            centerY - _height / 2,
                          ),
                          child: _buildLabelsRow(p, activePass: true),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RRectClipper extends CustomClipper<Path> {
  const _RRectClipper(this.rrect);

  final RRect rrect;

  @override
  Path getClip(Size size) => Path()..addRRect(rrect);

  @override
  bool shouldReclip(covariant _RRectClipper oldClipper) =>
      oldClipper.rrect != rrect;
}

class _InverseRRectClipper extends CustomClipper<Path> {
  const _InverseRRectClipper(this.rrect);

  final RRect rrect;

  @override
  Path getClip(Size size) {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
  }

  @override
  bool shouldReclip(covariant _InverseRRectClipper oldClipper) =>
      oldClipper.rrect != rrect;
}

class _LiquidTrackPainter extends CustomPainter {
  const _LiquidTrackPainter({
    required this.palette,
    required this.hoveredIndex,
    required this.segmentCount,
    required this.pad,
  });

  final DesktopPalette palette;
  final int? hoveredIndex;
  final int segmentCount;
  final double pad;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = RRect.fromRectAndRadius(
      rect,
      Radius.circular(size.height / 2),
    );

    // Translucent recessed glass base
    final basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: palette.isDark
            ? [
                Colors.black.withValues(alpha: 0.24),
                Colors.white.withValues(alpha: 0.065),
              ]
            : [
                const Color(0xFF0F172A).withValues(alpha: 0.075),
                const Color(0xFF0F172A).withValues(alpha: 0.032),
              ],
      ).createShader(rect);
    canvas.drawRRect(outer, basePaint);

    // Subtle frosted mist tint in light mode
    if (!palette.isDark) {
      canvas.drawRRect(
        outer,
        Paint()..color = Colors.white.withValues(alpha: 0.34),
      );
    }

    // Soft hover whisper on inactive segment
    if (hoveredIndex != null && segmentCount > 0) {
      final innerW = size.width - pad * 2;
      final segW = innerW / segmentCount;
      final segRect = Rect.fromLTWH(
        pad + hoveredIndex! * segW,
        pad,
        segW,
        size.height - pad * 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(segRect, Radius.circular(segRect.height / 2)),
        Paint()
          ..color = palette.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.white.withValues(alpha: 0.38),
      );
    }

    // Top inner concave shadow
    canvas.save();
    canvas.clipRRect(outer);
    final innerShadowPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: const Alignment(0, 0.35),
        colors: [
          Colors.black.withValues(alpha: palette.isDark ? 0.26 : 0.055),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * 0.45),
      innerShadowPaint,
    );
    canvas.restore();

    // Recessed bezel rim stroke (darker top, catching light at bottom)
    final borderRect = rect.deflate(0.5);
    final borderRRect = RRect.fromRectAndRadius(
      borderRect,
      Radius.circular(borderRect.height / 2),
    );
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.95
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: palette.isDark
            ? [
                Colors.white.withValues(alpha: 0.07),
                Colors.white.withValues(alpha: 0.16),
              ]
            : [
                Colors.black.withValues(alpha: 0.11),
                Colors.white.withValues(alpha: 0.85),
              ],
      ).createShader(borderRect);
    canvas.drawRRect(borderRRect, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidTrackPainter oldDelegate) {
    return oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.hoveredIndex != hoveredIndex;
  }
}

class _LiquidGlassLensPainter extends CustomPainter {
  const _LiquidGlassLensPainter({
    required this.palette,
    required this.isConnected,
    required this.lift,
  });

  final DesktopPalette palette;
  final bool isConnected;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(size.height / 2);
    final outer = RRect.fromRectAndRadius(rect, radius);

    // 1. Optical glass body gradient (clears up as it lifts into droplet state)
    final bodyColors = palette.isDark
        ? [
            Colors.white.withValues(alpha: lerpDouble(0.24, 0.18, lift)!),
            Colors.white.withValues(alpha: lerpDouble(0.11, 0.06, lift)!),
            Colors.white.withValues(alpha: lerpDouble(0.16, 0.13, lift)!),
          ]
        : [
            Colors.white.withValues(alpha: lerpDouble(0.86, 0.56, lift)!),
            Colors.white.withValues(alpha: lerpDouble(0.58, 0.24, lift)!),
            Colors.white.withValues(alpha: lerpDouble(0.76, 0.44, lift)!),
          ];
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.55, 1.0],
          colors: bodyColors,
        ).createShader(rect),
    );

    // 2. Subtle connected emerald tint (fades slightly when lifted into clear lens)
    if (isConnected) {
      final tintAlpha = palette.isDark
          ? lerpDouble(0.24, 0.14, lift)!
          : lerpDouble(0.16, 0.09, lift)!;
      canvas.drawRRect(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              palette.accentMint.withValues(alpha: tintAlpha * 0.85),
              palette.accentMint.withValues(alpha: tintAlpha * 1.15),
            ],
          ).createShader(rect),
      );
    }

    // 3. Convex upper specular dome highlight (curved liquid meniscus)
    final domeRect = Rect.fromLTWH(
      2.5,
      1.2,
      size.width - 5.0,
      size.height * 0.48,
    );
    final domeRRect = RRect.fromRectAndRadius(
      domeRect,
      Radius.circular(domeRect.height / 2),
    );
    canvas.drawRRect(
      domeRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(
              alpha: palette.isDark
                  ? lerpDouble(0.32, 0.42, lift)!
                  : lerpDouble(0.76, 0.88, lift)!,
            ),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(domeRect),
    );

    // 4. Lower caustic bounce glow (light refracting through glass base)
    final causticCenter = Offset(size.width * 0.5, size.height * 1.05);
    final causticColor = isConnected
        ? palette.accentMint
        : (palette.isDark ? const Color(0xFF93C5FD) : Colors.white);
    canvas.drawRRect(
      outer,
      Paint()
        ..shader = RadialGradient(
          center: Alignment(
            (causticCenter.dx / size.width) * 2 - 1,
            (causticCenter.dy / size.height) * 2 - 1,
          ),
          radius: 0.95,
          colors: [
            causticColor.withValues(
              alpha: palette.isDark
                  ? lerpDouble(0.22, 0.30, lift)!
                  : lerpDouble(0.42, 0.56, lift)!,
            ),
            causticColor.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );

    // 5. Subtle chromatic prismatic refraction rim
    final prismRect = rect.deflate(1.25);
    final prismRRect = RRect.fromRectAndRadius(
      prismRect,
      Radius.circular(prismRect.height / 2),
    );
    canvas.drawRRect(
      prismRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF93C5FD).withValues(
              alpha: palette.isDark
                  ? lerpDouble(0.16, 0.28, lift)!
                  : lerpDouble(0.18, 0.32, lift)!,
            ),
            Colors.transparent,
            (isConnected ? palette.accentMint : const Color(0xFFFDE68A))
                .withValues(
                  alpha: palette.isDark
                      ? lerpDouble(0.14, 0.24, lift)!
                      : lerpDouble(0.18, 0.30, lift)!,
                ),
          ],
        ).createShader(prismRect),
    );

    // 6. 360-degree diagonal specular Fresnel bevel rim
    final rimRect = rect.deflate(0.65);
    final rimRRect = RRect.fromRectAndRadius(
      rimRect,
      Radius.circular(rimRect.height / 2),
    );
    canvas.drawRRect(
      rimRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.38, 0.62, 1.0],
          colors: palette.isDark
              ? [
                  Colors.white.withValues(alpha: lerpDouble(0.46, 0.64, lift)!),
                  Colors.white.withValues(alpha: 0.12),
                  Colors.white.withValues(alpha: 0.10),
                  Colors.white.withValues(alpha: lerpDouble(0.28, 0.44, lift)!),
                ]
              : [
                  Colors.white.withValues(alpha: 0.96),
                  Colors.white.withValues(alpha: 0.30),
                  Colors.white.withValues(alpha: 0.24),
                  Colors.white.withValues(alpha: 0.80),
                ],
        ).createShader(rimRect),
    );

    // 7. Crisp micro outer hairline for high-luminance separation
    final edgeRect = rect.deflate(0.25);
    canvas.drawRRect(
      RRect.fromRectAndRadius(edgeRect, Radius.circular(edgeRect.height / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.55
        ..color = Colors.black.withValues(
          alpha: palette.isDark ? 0.22 : 0.075,
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassLensPainter oldDelegate) {
    return oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.isConnected != isConnected ||
        (oldDelegate.lift - lift).abs() > 0.001;
  }
}

class DesktopSwitch extends StatefulWidget {
  const DesktopSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  State<DesktopSwitch> createState() => _DesktopSwitchState();
}

class _DesktopSwitchState extends State<DesktopSwitch> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    final disabled = widget.onChanged == null;
    return MouseRegion(
      hitTestBehavior: HitTestBehavior.opaque,
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : () => widget.onChanged!(!widget.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 40,
          height: 23,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: widget.value
                ? p.accentPrimary.withValues(
                    alpha: disabled ? 0.45 : (_hovered ? 0.90 : 1.0),
                  )
                : (p.isDark
                      ? Colors.white.withValues(alpha: _hovered ? 0.20 : 0.14)
                      : Colors.black.withValues(alpha: _hovered ? 0.20 : 0.14)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: widget.value
                ? Alignment.centerRight
                : Alignment.centerLeft,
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

class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.subtitle,
    this.width = 440,
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final List<Widget> actions;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = DesktopPalette.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: p.isDark ? const Color(0xFF1F2229) : const Color(0xFFFCFDFE),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: p.isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.48 : 0.14),
              blurRadius: 32,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: p.textSecondary),
              ),
            ],
            const SizedBox(height: 14),
            content,
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ],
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

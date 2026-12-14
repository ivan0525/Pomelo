import 'dart:ui';

import 'package:flutter/material.dart';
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
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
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
    final bg = widget.active
        ? p.accentPrimaryBg
        : (_hovered && !disabled ? p.bgCardSoft : Colors.transparent);
    final fg = widget.active
        ? p.accentPrimary
        : (disabled
              ? p.textMuted
              : (widget.iconColor ??
                    (_hovered ? p.textPrimary : p.textSecondary)));

    Widget button = MouseRegion(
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

    Color bg = Colors.transparent;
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
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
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
                                : Colors.white.withValues(alpha: 0.96)),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: p.isDark ? 0.22 : 0.85,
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
                                    fontSize: 13,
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
      cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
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

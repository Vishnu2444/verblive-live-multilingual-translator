import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_theme.dart';

/// Tactile Neumorphic Convex Card (neu-convex)
class NeuCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Border? border;
  final Color? color;
  final VoidCallback? onTap;

  const NeuCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.borderRadius = 20,
    this.border,
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final cardColor = color ?? pal.surfaceContainer;
    Widget content = Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: pal.convexShadow,
        border: border ??
            Border.all(
              color: pal.border,
              width: 1,
            ),
      ),
      child: Material(
        color: cardColor,
        borderRadius: BorderRadius.circular(borderRadius),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding ?? EdgeInsets.zero,
          child: child,
        ),
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: content,
      );
    }
    return content;
  }
}

/// Tactile Neumorphic Recessed Bay (neu-concave / neu-recessed)
class NeuRecessed extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? color;

  const NeuRecessed({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.borderRadius = 9999,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? pal.surfaceLowest,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: pal.border,
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

/// Tactile Circular Icon Button (neu-button / neu-raised-sm)
class NeuIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? iconColor;
  final double size;
  final double iconSize;
  final String? tooltip;
  final bool isRecessed;

  const NeuIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.iconColor,
    this.size = 40,
    this.iconSize = 20,
    this.tooltip,
    this.isRecessed = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    Widget button = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(9999),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isRecessed ? pal.surfaceLowest : pal.surfaceContainer,
          shape: BoxShape.circle,
          boxShadow: isRecessed ? null : pal.convexSmShadow,
          border: Border.all(
            color: pal.border,
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: iconSize,
          color: iconColor ?? pal.onSurface,
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Tactile Primary Coral Pill Button with Luminescent Glow (coral-glow)
class NeuPillButton extends StatelessWidget {
  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isDestructive;
  final double height;

  const NeuPillButton({
    super.key,
    required this.text,
    this.icon,
    required this.onPressed,
    this.isDestructive = false,
    this.height = 56,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isDestructive ? const Color(0xFFE53935) : AppTheme.primaryColor;

    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9999),
        boxShadow: isDestructive ? null : AppTheme.neuCoralGlow,
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          elevation: 0,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.max,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: Colors.white),
              const SizedBox(width: 10),
            ],
            Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated Acoustic Waveform Bar (as seen in Cell #23 Session Running)
class NeuWaveform extends StatefulWidget {
  final bool isAnimating;
  final Color? barColor;

  const NeuWaveform({
    super.key,
    this.isAnimating = true,
    this.barColor,
  });

  @override
  State<NeuWaveform> createState() => _NeuWaveformState();
}

class _NeuWaveformState extends State<NeuWaveform>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.barColor ?? AppTheme.primaryColor;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(4, (index) {
            double factor = ((_controller.value + (index * 0.25)) % 1.0);
            if (factor > 0.5) factor = 1.0 - factor;
            factor = factor * 2; // 0 to 1

            final height = widget.isAnimating ? (4.0 + (factor * 14.0)) : 4.0;

            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              width: 3,
              height: height,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Smooth Liquid Morph binary switch with viscous droplet stretching during transition.
class LiquidMorphSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final double width;
  final double height;
  final Color? activeColor;

  const LiquidMorphSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.width = 54,
    this.height = 30,
    this.activeColor,
  });

  @override
  State<LiquidMorphSwitch> createState() => _LiquidMorphSwitchState();
}

class _LiquidMorphSwitchState extends State<LiquidMorphSwitch>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: widget.value ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubicEmphasized,
      reverseCurve: Curves.easeInOutCubicEmphasized,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidMorphSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (widget.value) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (widget.onChanged == null) return;
    HapticFeedback.selectionClick();
    widget.onChanged!(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final activeColor = widget.activeColor ?? AppTheme.primaryColor;

    return Semantics(
      toggled: widget.value,
      enabled: widget.onChanged != null,
      child: GestureDetector(
        onTap: _handleTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedBuilder(
          animation: _curved,
          builder: (context, _) {
            final t = _curved.value.clamp(0.0, 1.0);
            final stretch = math.sin(math.pi * t);
            final trackColor = Color.lerp(
              pal.surfaceLowest,
              activeColor.withValues(alpha: 0.92),
              t,
            )!;
            final borderColor = Color.lerp(
              pal.border,
              activeColor.withValues(alpha: 0.65),
              t,
            )!;

            return Container(
              width: widget.width,
              height: widget.height,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: borderColor, width: 1.1),
                boxShadow: t > 0.1
                    ? [
                        BoxShadow(
                          color: activeColor.withValues(alpha: 0.34 * t),
                          blurRadius: 12 * t,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: CustomPaint(
                painter: _LiquidDropletThumbPainter(
                  t: t,
                  stretch: stretch,
                  thumbColor: Color.lerp(
                    pal.isLight ? Colors.white : pal.onSurface,
                    Colors.white,
                    t,
                  )!,
                  innerTint: Color.lerp(
                    pal.outline.withValues(alpha: 0.35),
                    activeColor.withValues(alpha: 0.25),
                    t,
                  )!,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LiquidDropletThumbPainter extends CustomPainter {
  final double t;
  final double stretch;
  final Color thumbColor;
  final Color innerTint;

  const _LiquidDropletThumbPainter({
    required this.t,
    required this.stretch,
    required this.thumbColor,
    required this.innerTint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final pad = 3.5;
    final baseDia = size.height - pad * 2;
    // Droplet elongates horizontally up to +42% mid-travel while slightly slimming vertically
    final extraW = baseDia * 0.48 * stretch;
    final shrinkH = baseDia * 0.14 * stretch;
    final w = baseDia + extraW;
    final h = baseDia - shrinkH;

    final maxLeft = size.width - pad - w;
    final left = pad + (maxLeft - pad) * t;
    final top = (size.height - h) / 2;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, w, h),
      Radius.circular(h / 2),
    );

    // Subtle organic liquid bridge bulge during fast transition
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawRRect(rect.shift(const Offset(0, 1.5)), shadowPaint);

    final thumbPaint = Paint()..color = thumbColor;
    canvas.drawRRect(rect, thumbPaint);

    // Center liquid meniscus highlight dot
    final dotR = h * (0.16 + 0.04 * (1.0 - stretch));
    canvas.drawCircle(
      Offset(left + w / 2, top + h / 2),
      dotR,
      Paint()..color = innerTint,
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletThumbPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.stretch != stretch ||
        oldDelegate.thumbColor != thumbColor ||
        oldDelegate.innerTint != innerTint;
  }
}

class LiquidMorphSegmentItem<T> {
  final T value;
  final String label;
  final IconData? icon;

  const LiquidMorphSegmentItem({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Smooth Liquid Morph multi-option segmented toggle where the active pill
/// organically stretches and slides like liquid across options.
class LiquidMorphSegmentedControl<T> extends StatefulWidget {
  final List<LiquidMorphSegmentItem<T>> items;
  final T selectedValue;
  final ValueChanged<T> onChanged;
  final double height;
  final double borderRadius;

  const LiquidMorphSegmentedControl({
    super.key,
    required this.items,
    required this.selectedValue,
    required this.onChanged,
    this.height = 40,
    this.borderRadius = 9999,
  });

  @override
  State<LiquidMorphSegmentedControl<T>> createState() =>
      _LiquidMorphSegmentedControlState<T>();
}

class _LiquidMorphSegmentedControlState<T>
    extends State<LiquidMorphSegmentedControl<T>>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late double _fromIndex;
  late double _toIndex;

  int get _selectedIndex {
    final idx = widget.items.indexWhere((e) => e.value == widget.selectedValue);
    return idx < 0 ? 0 : idx;
  }

  @override
  void initState() {
    super.initState();
    final initial = _selectedIndex.toDouble();
    _fromIndex = initial;
    _toIndex = initial;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidMorphSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIdx = _selectedIndex.toDouble();
    if ((nextIdx - _toIndex).abs() > 1e-3) {
      final curvedVal = Curves.easeOutCubic.transform(_controller.value);
      _fromIndex = _fromIndex + (_toIndex - _fromIndex) * curvedVal;
      _toIndex = nextIdx;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);
    final count = widget.items.length;

    return NeuRecessed(
      padding: const EdgeInsets.all(4),
      borderRadius: widget.borderRadius,
      child: SizedBox(
        height: widget.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final segW = constraints.maxWidth / count;

            return AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final t = Curves.easeInOutCubicEmphasized
                    .transform(_controller.value)
                    .clamp(0.0, 1.0);
                final currentPos = _fromIndex + (_toIndex - _fromIndex) * t;
                final travelSpan = (_toIndex - _fromIndex).abs();
                final morphStretch =
                    math.sin(math.pi * t) * math.min(0.28, 0.14 * travelSpan);

                final pillW = segW * (1.0 + morphStretch);
                final pillH =
                    constraints.maxHeight * (1.0 - 0.10 * math.sin(math.pi * t));
                final maxLeft = constraints.maxWidth - pillW;
                final pillLeft = (currentPos * segW - (pillW - segW) * 0.5)
                    .clamp(0.0, maxLeft);
                final pillTop = (constraints.maxHeight - pillH) / 2;

                return Stack(
                  children: [
                    Positioned(
                      left: pillLeft,
                      top: pillTop,
                      width: pillW,
                      height: pillH,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor,
                          borderRadius:
                              BorderRadius.circular(widget.borderRadius),
                          boxShadow: AppTheme.neuCoralGlow,
                        ),
                      ),
                    ),
                    Row(
                      children: List.generate(count, (i) {
                        final item = widget.items[i];
                        final distance = (currentPos - i).abs().clamp(0.0, 1.0);
                        final selectWeight = 1.0 - distance;
                        final unselectedColor =
                            item.icon != null ? pal.onSurface : pal.outline;
                        final labelColor = Color.lerp(
                          unselectedColor,
                          Colors.white,
                          selectWeight,
                        )!;
                        final iconColor = Color.lerp(
                          pal.outline,
                          Colors.white,
                          selectWeight,
                        )!;

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (item.value != widget.selectedValue) {
                                HapticFeedback.selectionClick();
                                widget.onChanged(item.value);
                              }
                            },
                            child: Center(
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (item.icon != null) ...[
                                      Icon(
                                        item.icon,
                                        size: 17,
                                        color: iconColor,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Flexible(
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize:
                                              item.icon != null ? 12.5 : 12,
                                          fontWeight: selectWeight > 0.5
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                          color: labelColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Compact Smooth Liquid Morph Dark/Light Theme Toggle designed for top headers.
class LiquidMorphThemeToggle extends StatefulWidget {
  final bool isDark;
  final ValueChanged<bool> onChanged;
  final double width;
  final double height;

  const LiquidMorphThemeToggle({
    super.key,
    required this.isDark,
    required this.onChanged,
    this.width = 62,
    this.height = 34,
  });

  @override
  State<LiquidMorphThemeToggle> createState() => _LiquidMorphThemeToggleState();
}

class _LiquidMorphThemeToggleState extends State<LiquidMorphThemeToggle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: widget.isDark ? 1.0 : 0.0,
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubicEmphasized,
      reverseCurve: Curves.easeInOutCubicEmphasized,
    );
  }

  @override
  void didUpdateWidget(covariant LiquidMorphThemeToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDark != widget.isDark) {
      if (widget.isDark) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppTheme.paletteOf(context);

    return Tooltip(
      message: widget.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
      child: Semantics(
        button: true,
        toggled: widget.isDark,
        label: 'Dark and Light Mode Toggle',
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onChanged(!widget.isDark);
          },
          behavior: HitTestBehavior.opaque,
          child: AnimatedBuilder(
            animation: _curved,
            builder: (context, _) {
              final t = _curved.value.clamp(0.0, 1.0);
              final stretch = math.sin(math.pi * t);
              final pad = 3.5;
              final baseSize = widget.height - pad * 2;
              final extraW = baseSize * 0.44 * stretch;
              final shrinkH = baseSize * 0.14 * stretch;
              final thumbW = baseSize + extraW;
              final thumbH = baseSize - shrinkH;
              final maxLeft = widget.width - pad - thumbW;
              final thumbLeft = pad + (maxLeft - pad) * t;
              final thumbTop = (widget.height - thumbH) / 2;

              final trackBg = Color.lerp(
                const Color(0xFFFFEFE6),
                pal.surfaceLowest,
                t,
              )!;
              final borderCol = Color.lerp(
                const Color(0xFFFB725E).withValues(alpha: 0.45),
                AppTheme.secondaryColor.withValues(alpha: 0.45),
                t,
              )!;
              final thumbBg = Color.lerp(
                const Color(0xFFFB725E),
                const Color(0xFF282A2F),
                t,
              )!;
              final glowCol = Color.lerp(
                const Color(0xFFFB725E),
                AppTheme.secondaryColor,
                t,
              )!;

              return Container(
                width: widget.width,
                height: widget.height,
                decoration: BoxDecoration(
                  color: trackBg,
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: borderCol, width: 1.1),
                  boxShadow: pal.convexSmShadow,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Subtle resting background icons
                    Positioned(
                      left: 7,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Icon(
                          Icons.light_mode_rounded,
                          size: 13,
                          color: const Color(0xFFD97706)
                              .withValues(alpha: 0.28 + 0.35 * (1.0 - t)),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 7,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Icon(
                          Icons.dark_mode_rounded,
                          size: 13,
                          color: AppTheme.secondaryColor
                              .withValues(alpha: 0.25 + 0.45 * t),
                        ),
                      ),
                    ),
                    // Liquid Morphing Droplet Thumb
                    Positioned(
                      left: thumbLeft,
                      top: thumbTop,
                      width: thumbW,
                      height: thumbH,
                      child: Container(
                        decoration: BoxDecoration(
                          color: thumbBg,
                          borderRadius: BorderRadius.circular(thumbH / 2),
                          boxShadow: [
                            BoxShadow(
                              color: glowCol.withValues(alpha: 0.38),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            t >= 0.5
                                ? Icons.dark_mode_rounded
                                : Icons.light_mode_rounded,
                            size: 15,
                            color: t >= 0.5
                                ? AppTheme.secondaryColor
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}


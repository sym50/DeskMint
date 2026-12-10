import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import '../motion/prism_motion.dart';
import '../theme/ypm_theme.dart';
import 'liquid_glass.dart';

class LocationFilter extends StatefulWidget {
  const LocationFilter(
      {super.key,
      required this.locations,
      required this.selected,
      required this.onSelected});
  final List<String> locations;
  final String selected;
  final ValueChanged<String>? onSelected;

  @override
  State<LocationFilter> createState() => _LocationFilterState();
}

class _LocationFilterState extends State<LocationFilter> {
  double? _pointerX;
  int? _lastHoverIndex;
  bool _pressed = false;

  int? _hitIndex(double? x, List<double> lefts, List<double> widths) {
    if (x == null || lefts.isEmpty) return null;
    if (x < 0) return 0;
    for (var i = 0; i < lefts.length; i++) {
      if (x < lefts[i] + widths[i]) return i;
    }
    return lefts.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final selectedStyle = theme.buttonLabel(emphasized: true);
    final unselectedStyle = theme.buttonLabel(emphasized: false);
    final animate = theme.scene != VisualScenePreset.silentEco &&
        !MediaQuery.disableAnimationsOf(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final effectiveLabelSize = selectedStyle.fontSize ?? 12.5;
    final pillHeight = math
        .max(
          textScaler.scale(16) + 16,
          textScaler.scale(effectiveLabelSize + 3.5) + 14,
        )
        .roundToDouble();

    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: textScaler,
        maxLines: 1,
      );
      final rawWidths = <double>[];
      var totalLabelWidth = 0.0;
      for (final location in widget.locations) {
        painter.text = TextSpan(text: location, style: selectedStyle);
        painter.layout();
        final selectedW = painter.width;
        painter.text = TextSpan(text: location, style: unselectedStyle);
        painter.layout();
        final w = math.max(selectedW, painter.width).ceilToDouble();
        rawWidths.add(w);
        totalLabelWidth += w;
      }
      painter.dispose();

      final horizontalPadding = widget.locations.isEmpty
          ? 14.0
          : ((constraints.maxWidth - totalLabelWidth - 10) /
                  (2 * widget.locations.length))
              .floorToDouble()
              .clamp(8.0, 14.0);
      final tabWidths = [
        for (final w in rawWidths) (w + horizontalPadding * 2).roundToDouble(),
      ];
      final tabLefts = <double>[];
      var cursor = 0.0;
      for (final w in tabWidths) {
        tabLefts.add(cursor);
        cursor += w;
      }
      final totalWidth = cursor;

      final selectedIndex = widget.locations.indexOf(widget.selected);
      final hoverIndex = widget.onSelected == null
          ? null
          : _hitIndex(_pointerX, tabLefts, tabWidths);
      final showHover = hoverIndex != null && hoverIndex != selectedIndex;
      final fallbackHover =
          (_lastHoverIndex != null && _lastHoverIndex! < widget.locations.length)
              ? _lastHoverIndex!
              : (selectedIndex >= 0 ? selectedIndex : 0);
      final activeHoverIdx = showHover ? hoverIndex : fallbackHover;

      var hoverLeft =
          tabLefts.isEmpty ? 0.0 : tabLefts[activeHoverIdx];
      if (showHover && animate && _pointerX != null && tabLefts.isNotEmpty) {
        final center = tabLefts[activeHoverIdx] + tabWidths[activeHoverIdx] / 2;
        final offset = ((_pointerX! - center) * 0.14).clamp(-4.0, 4.0);
        final maxLeft =
            (totalWidth - tabWidths[activeHoverIdx]).clamp(0.0, double.infinity);
        hoverLeft = (tabLefts[activeHoverIdx] + offset).clamp(0.0, maxLeft);
      }

      return LiquidGlassSurface(
        level: theme.liquidGlass,
        shape: StadiumBorder(side: BorderSide(color: theme.lineStrong)),
        floating: true,
        reducedMotion: !animate,
        child: ClipPath(
            clipper: ShapeBorderClipper(
              shape: const StadiumBorder(),
              textDirection: Directionality.maybeOf(context),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: MouseRegion(
                  onHover: widget.onSelected == null
                      ? null
                      : (event) {
                          final x = event.localPosition.dx;
                          final idx = _hitIndex(x, tabLefts, tabWidths);
                          setState(() {
                            _pointerX = x;
                            if (idx != null && idx != selectedIndex) {
                              _lastHoverIndex = idx;
                            }
                          });
                        },
                  onExit: (_) => setState(() {
                    _pointerX = null;
                    _pressed = false;
                  }),
                  child: SizedBox(
                    width: totalWidth,
                    height: pillHeight,
                    child: Stack(
                      children: [
                        if (widget.locations.isNotEmpty)
                          AnimatedPositioned(
                            duration: animate
                                ? const Duration(milliseconds: 145)
                                : Duration.zero,
                            curve: const Cubic(.22, 1.12, .42, 1),
                            top: 0,
                            bottom: 0,
                            left: hoverLeft,
                            width: tabWidths[activeHoverIdx],
                            child: IgnorePointer(
                              child: AnimatedOpacity(
                                opacity: showHover ? 1 : 0,
                                duration: animate
                                    ? const Duration(milliseconds: 130)
                                    : Duration.zero,
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: theme.ink.withValues(
                                        alpha: theme.dark ? .12 : .08),
                                    shape: StadiumBorder(
                                      side: theme.liquidGlass !=
                                              LiquidGlassLevel.none
                                          ? BorderSide(
                                              color: const Color(0xFFFFFFFF)
                                                  .withValues(
                                                      alpha: theme.dark
                                                          ? 0.14
                                                          : 0.45),
                                              width: 0.8,
                                            )
                                          : BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (selectedIndex >= 0)
                          AnimatedPositioned(
                            duration: animate
                                ? const Duration(milliseconds: 240)
                                : Duration.zero,
                            curve: const Cubic(.22, 1.12, .42, 1),
                            top: 0,
                            bottom: 0,
                            left: tabLefts[selectedIndex],
                            width: tabWidths[selectedIndex],
                            child: IgnorePointer(
                              child: AnimatedScale(
                                scale: animate && _pressed ? 1.06 : 1.0,
                                duration: animate
                                    ? const Duration(milliseconds: 130)
                                    : Duration.zero,
                                curve: PrismSprings.detentCurve,
                                child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                    gradient: theme.liquidGlass !=
                                            LiquidGlassLevel.none
                                        ? LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color.lerp(
                                                theme.accentColor,
                                                const Color(0xFFFFFFFF),
                                                theme.dark ? 0.16 : 0.20,
                                              )!,
                                              theme.accentColor,
                                            ],
                                          )
                                        : null,
                                    color: theme.liquidGlass ==
                                            LiquidGlassLevel.none
                                        ? theme.accentColor
                                        : null,
                                    shape: StadiumBorder(
                                      side: theme.liquidGlass ==
                                              LiquidGlassLevel.ultra
                                          ? BorderSide(
                                              color: const Color(0xFFFFFFFF)
                                                  .withValues(
                                                      alpha: theme.dark
                                                          ? 0.35
                                                          : 0.65),
                                              width: 0.9,
                                            )
                                          : BorderSide.none,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Row(
                          children: [
                            for (var i = 0; i < widget.locations.length; i++)
                              SizedBox(
                                width: tabWidths[i],
                                height: pillHeight,
                                child: Semantics(
                                  selected: i == selectedIndex,
                                  button: true,
                                  enabled: widget.onSelected != null,
                                  child: MouseRegion(
                                    cursor: widget.onSelected == null
                                        ? MouseCursor.defer
                                        : SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTapDown: widget.onSelected == null
                                          ? null
                                          : (_) =>
                                              setState(() => _pressed = true),
                                      onTapUp: widget.onSelected == null
                                          ? null
                                          : (_) =>
                                              setState(() => _pressed = false),
                                      onTapCancel: () =>
                                          setState(() => _pressed = false),
                                      onTap: widget.onSelected == null
                                          ? null
                                          : () => widget
                                              .onSelected!(widget.locations[i]),
                                      child: Center(
                                        child: Text(
                                          widget.locations[i],
                                          maxLines: 1,
                                          textHeightBehavior:
                                              YpmTheme.textHeightBehavior,
                                          style: theme.buttonLabel(
                                            emphasized: i == selectedIndex,
                                            color: i == selectedIndex
                                                ? theme.accentInk
                                                : (hoverIndex == i
                                                    ? theme.ink
                                                    : theme.muted),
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
                  ),
                ),
              ),
            ),
          ),
      );
    });
  }
}

class Tap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final double radius;
  final Widget? leading;
  final bool keepContrast;
  final bool scaleOnInteraction;
  final Color? normalBg;
  final Color? hoverBg;
  final EdgeInsetsGeometry? padding;

  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.radius = 14,
    this.leading,
    this.keepContrast = false,
    this.scaleOnInteraction = true,
    this.normalBg,
    this.hoverBg,
    this.padding,
  });

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered ? (widget.hoverBg ?? widget.normalBg) : widget.normalBg;
    final panelOpacity = context
            .dependOnInheritedWidgetOfExactType<YpmThemeScope>()
            ?.theme
            .panelOpacity ??
        1;

    return MouseRegion(
      cursor: (widget.onTap != null || widget.onDoubleTap != null)
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        child: AnimatedScale(
          scale: widget.scaleOnInteraction && widget.leading == null
              ? (_pressed ? 1.035 : (_hovered ? 1.012 : 1.0))
              : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: PrismSprings.detentCurve,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: PrismSprings.fluidCurve,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: bg?.withValues(
                  alpha: bg.a *
                      (widget.keepContrast
                          ? panelOpacity.clamp(.92, 1.0)
                          : panelOpacity)),
              borderRadius: BorderRadius.circular(widget.radius),
            ),
            child: widget.leading == null
                ? widget.child
                : Row(children: [
                    widget.leading!,
                    const SizedBox(width: 16),
                    Expanded(child: widget.child),
                  ]),
          ),
        ),
      ),
    );
  }
}

/// 棘轮刻度迟滞吸附阻尼滑块（参考 Obsidian Prism / dsh-codex-effort-slider）
class YpmSlider extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final List<double> detents;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart;

  const YpmSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.detents = const [],
    required this.onChanged,
    this.onChangeStart,
  });

  void _update(double dx, double width) {
    if (width <= 0) return;
    final t = (dx / width).clamp(0.0, 1.0);
    double next = min + t * (max - min);
    // 刻度迟滞磁吸（进入 2.4% 阈值内自动吸附）
    final snapThreshold = (max - min) * 0.024;
    for (final d in detents) {
      if ((next - d).abs() <= snapThreshold) {
        next = d;
        break;
      }
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final ratio = ((value - min) / (max - min)).clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              onChangeStart?.call();
              _update(d.localPosition.dx, w);
            },
            onHorizontalDragStart: (d) {
              onChangeStart?.call();
              _update(d.localPosition.dx, w);
            },
            onHorizontalDragUpdate: (d) => _update(d.localPosition.dx, w),
            child: SizedBox(
              height: 24,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: theme.raised,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 90),
                    curve: PrismSprings.fluidCurve,
                    width: w * ratio,
                    height: 6,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          theme.accentColor.withValues(alpha: 0.72),
                          theme.accentColor,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: theme.accentColor
                              .withValues(alpha: theme.dark ? 0.38 : 0.22),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                  for (final d in detents)
                    Positioned(
                      left:
                          (((d - min) / (max - min)).clamp(0.0, 1.0) * w - 1.5)
                              .clamp(2.0, (w - 5).clamp(2.0, w)),
                      child: Container(
                        width: 3,
                        height: 3,
                        decoration: BoxDecoration(
                          color: d <= value
                              ? theme.accentInk.withValues(alpha: 0.7)
                              : theme.faint.withValues(alpha: 0.55),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 90),
                    curve: PrismSprings.detentCurve,
                    left: (w * ratio - 8).clamp(0.0, (w - 16).clamp(0.0, w)),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: theme.ink,
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: theme.accentColor, width: 2.2),
                        boxShadow: [
                          BoxShadow(
                            color: theme.accentColor.withValues(alpha: 0.45),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

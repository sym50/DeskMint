import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../motion/prism_motion.dart';
import '../theme/ypm_theme.dart';
import 'tool_glyph.dart';

const String kLiquidGlassShaderAsset = 'shaders/deskmint_liquid_glass.frag';

double _extractUniformRadius(
  BorderRadiusGeometry borderRadius,
  TextDirection? textDirection,
) {
  final resolved = borderRadius.resolve(textDirection);
  final maxRadius = math.max(
    math.max(resolved.topLeft.x, resolved.topRight.x),
    math.max(resolved.bottomLeft.x, resolved.bottomRight.x),
  );
  return maxRadius.clamp(0.0, 999.0);
}

/// Geometry descriptor passed to DeskMint's single-shape optical Liquid Glass
/// fragment shader (`deskmint_liquid_glass.frag`).
class LiquidGlassShapeSpec {
  const LiquidGlassShapeSpec({
    required this.cornerRadius,
    required this.isFullRound,
    required this.isSquircle,
  });

  /// Corner radius in logical pixels (ignored when [isFullRound] is true).
  final double cornerRadius;

  /// True for full-capsule / circular shapes (`CircleBorder`, `OvalBorder`,
  /// `StadiumBorder`).
  final bool isFullRound;

  /// True for continuous/superellipse shapes (`RoundedSuperellipseBorder`,
  /// `ContinuousRectangleBorder`).
  final bool isSquircle;

  double normalizedRadiusForSize(Size size) {
    if (isFullRound) return 1.0;
    final minHalf = math.min(size.width, size.height) * 0.5;
    if (minHalf <= 0.0) return 0.0;
    return (cornerRadius / minHalf).clamp(0.0, 1.0);
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidGlassShapeSpec &&
      other.cornerRadius == cornerRadius &&
      other.isFullRound == isFullRound &&
      other.isSquircle == isSquircle;

  @override
  int get hashCode => Object.hash(cornerRadius, isFullRound, isSquircle);
}

/// Maps a DeskMint [ShapeBorder] to a [LiquidGlassShapeSpec] for optical
/// refraction.
///
/// Returns `null` for non-closed edge borders (such as docked `Border(top: ...)`)
/// so docked bars stay crisp frosted [BackdropFilter] instead of capsules.
LiquidGlassShapeSpec? liquidGlassShapeSpecForBorder(
  ShapeBorder shape, [
  TextDirection? textDirection,
]) {
  if (shape is CircleBorder || shape is OvalBorder || shape is StadiumBorder) {
    return const LiquidGlassShapeSpec(
      cornerRadius: 0.0,
      isFullRound: true,
      isSquircle: false,
    );
  }
  if (shape is RoundedSuperellipseBorder) {
    return LiquidGlassShapeSpec(
      cornerRadius: _extractUniformRadius(shape.borderRadius, textDirection),
      isFullRound: false,
      isSquircle: true,
    );
  }
  if (shape is ContinuousRectangleBorder) {
    return LiquidGlassShapeSpec(
      cornerRadius: _extractUniformRadius(shape.borderRadius, textDirection),
      isFullRound: false,
      isSquircle: true,
    );
  }
  if (shape is RoundedRectangleBorder) {
    return LiquidGlassShapeSpec(
      cornerRadius: _extractUniformRadius(shape.borderRadius, textDirection),
      isFullRound: false,
      isSquircle: false,
    );
  }
  return null;
}

/// Tuned optical parameters for DeskMint's loop-free Liquid Glass shader.
class LiquidGlassOpticalParams {
  const LiquidGlassOpticalParams({
    required this.preBlurSigma,
    required this.shaderBlurPx,
    required this.refractStrength,
    required this.dispersionPx,
    required this.tintColor,
    required this.dark,
    required this.highlight,
  });

  /// Gaussian blur sigma applied by the separate outer backdrop pass.
  final double preBlurSigma;

  /// Soft unrolled 9-tap frosted radius (in logical pixels) inside the shader.
  final double shaderBlurPx;

  /// Edge bevel refraction strength (`u_refract`, 0.0..0.35).
  final double refractStrength;

  /// RGB chromatic dispersion along the rim normal in logical pixels.
  final double dispersionPx;

  /// Balanced glass readability veil tint RGBA.
  final Color tintColor;

  /// Dark theme flag for specular/caustic balance.
  final bool dark;

  /// Interactive hover/press highlight boost (0.0..1.0).
  final double highlight;

  @override
  bool operator ==(Object other) =>
      other is LiquidGlassOpticalParams &&
      other.preBlurSigma == preBlurSigma &&
      other.shaderBlurPx == shaderBlurPx &&
      other.refractStrength == refractStrength &&
      other.dispersionPx == dispersionPx &&
      other.tintColor == tintColor &&
      other.dark == dark &&
      other.highlight == highlight;

  @override
  int get hashCode => Object.hash(
        preBlurSigma,
        shaderBlurPx,
        refractStrength,
        dispersionPx,
        tintColor,
        dark,
        highlight,
      );
}

/// Computes balanced [LiquidGlassOpticalParams] tuned for authentic bevel
/// refraction, subtle prismatic dispersion, and crisp foreground readability
/// across light/dark themes and custom wallpapers.
LiquidGlassOpticalParams liquidGlassOpticalParamsForSurface({
  required LiquidGlassLevel level,
  required bool dark,
  required bool reducedMotion,
  required Color tintColor,
  double highlight = 0.0,
  double? blurOverride,
  double? strengthOverride,
}) {
  final isUltra = level == LiquidGlassLevel.ultra;
  final strength = (strengthOverride ?? 1.0).clamp(0.4, 1.6);
  final clampedHighlight = highlight.clamp(0.0, 1.0);

  if (isUltra) {
    final preBlur = blurOverride != null
        ? (blurOverride * 0.55).clamp(4.0, 9.5)
        : (reducedMotion ? 4.5 : 6.0);
    return LiquidGlassOpticalParams(
      preBlurSigma: preBlur,
      shaderBlurPx: reducedMotion ? 1.0 : 1.6,
      refractStrength: ((0.20 + clampedHighlight * 0.05) * strength)
          .clamp(0.08, 0.30),
      dispersionPx: ((1.35 + clampedHighlight * 0.45) * strength)
          .clamp(0.0, 2.2),
      tintColor: tintColor,
      dark: dark,
      highlight: clampedHighlight,
    );
  }

  final preBlur = blurOverride != null
      ? (blurOverride * 0.80).clamp(6.0, 13.0)
      : (reducedMotion ? 7.0 : 9.5);
  return LiquidGlassOpticalParams(
    preBlurSigma: preBlur,
    shaderBlurPx: reducedMotion ? 0.8 : 1.2,
    refractStrength: ((0.10 + clampedHighlight * 0.03) * strength)
        .clamp(0.04, 0.16),
    dispersionPx: 0.0,
    tintColor: tintColor,
    dark: dark,
    highlight: clampedHighlight,
  );
}

/// Lazy singleton cache for `shaders/deskmint_liquid_glass.frag`.
class _LiquidGlassShaderRegistry {
  static ui.FragmentProgram? _program;
  static bool _loading = false;
  static bool _failed = false;
  static final Set<VoidCallback> _listeners = <VoidCallback>{};

  static ui.FragmentProgram? get program => _program;

  static Future<void> warmUp() async {
    if (!ui.ImageFilter.isShaderFilterSupported) return;
    if (_program != null || _failed || _loading) return;
    _loading = true;
    try {
      _program = await ui.FragmentProgram.fromAsset(kLiquidGlassShaderAsset);
    } catch (_) {
      _failed = true;
    } finally {
      _loading = false;
      final pending = List<VoidCallback>.of(_listeners);
      _listeners.clear();
      for (final cb in pending) {
        cb();
      }
    }
  }

  static void addListener(VoidCallback cb) {
    if (_program != null || _failed) return;
    _listeners.add(cb);
    if (!_loading) {
      unawaited(warmUp());
    }
  }

  static void removeListener(VoidCallback cb) {
    _listeners.remove(cb);
  }
}

/// Preloads the optical Liquid Glass fragment shader when Impeller shader
/// backdrop filters are supported by the active graphics backend.
Future<void> warmUpLiquidGlassShader() => _LiquidGlassShaderRegistry.warmUp();

/// Optional pure-Flutter tactile spring press/drag stretch wrapper for
/// interactive floating glass surfaces.
/// Automatically becomes a no-op when [enabled] is false.
Widget wrapLiquidStretch({
  required bool enabled,
  double interactionScale = 1.04,
  double stretch = 0.28,
  double resistance = 0.14,
  required Widget child,
}) {
  if (!enabled) return child;
  return _TactileGlassStretch(
    interactionScale: interactionScale,
    stretch: stretch,
    resistance: resistance,
    child: child,
  );
}

class _TactileGlassStretch extends StatefulWidget {
  const _TactileGlassStretch({
    required this.interactionScale,
    required this.stretch,
    required this.resistance,
    required this.child,
  });

  final double interactionScale;
  final double stretch;
  final double resistance;
  final Widget child;

  @override
  State<_TactileGlassStretch> createState() => _TactileGlassStretchState();
}

class _TactileGlassStretchState extends State<_TactileGlassStretch> {
  bool _down = false;
  Offset? _downPos;
  Offset _drag = Offset.zero;

  void _reset() {
    if (!_down && _drag == Offset.zero) return;
    setState(() {
      _down = false;
      _downPos = null;
      _drag = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    final damping = widget.resistance.clamp(0.05, 0.5);
    final maxShift = (10.0 * widget.stretch).clamp(1.0, 5.0);
    final dx = (_drag.dx * damping).clamp(-maxShift, maxShift);
    final dy = (_drag.dy * damping).clamp(-maxShift, maxShift);
    final stretchX =
        1.0 + (dx.abs() - dy.abs() * 0.45) * 0.008 * widget.stretch;
    final stretchY =
        1.0 + (dy.abs() - dx.abs() * 0.45) * 0.008 * widget.stretch;
    final baseScale = _down ? widget.interactionScale : 1.0;

    final matrix = Matrix4.identity()
      ..translateByDouble(dx * 0.55, dy * 0.55, 0.0, 1.0)
      ..scaleByDouble(
        (baseScale * stretchX).clamp(0.95, 1.10),
        (baseScale * stretchY).clamp(0.95, 1.10),
        1.0,
        1.0,
      );

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => setState(() {
        _down = true;
        _downPos = e.localPosition;
        _drag = Offset.zero;
      }),
      onPointerMove: (e) {
        if (!_down || _downPos == null) return;
        setState(() => _drag = e.localPosition - _downPos!);
      },
      onPointerUp: (_) => _reset(),
      onPointerCancel: (_) => _reset(),
      child: AnimatedContainer(
        duration: _down
            ? const Duration(milliseconds: 90)
            : const Duration(milliseconds: 220),
        curve: PrismSprings.detentCurve,
        transform: matrix,
        transformAlignment: Alignment.center,
        child: widget.child,
      ),
    );
  }
}

/// Optional pure-Flutter pointer-tracking specular glow inside a
/// [LiquidGlassSurface]. Automatically becomes a no-op when [enabled] is false.
Widget wrapLiquidGlow({
  required bool enabled,
  required Color glowColor,
  double glowRadius = 0.9,
  required Widget child,
}) {
  if (!enabled) return child;
  return _TactileGlassGlow(
    glowColor: glowColor,
    glowRadius: glowRadius,
    child: child,
  );
}

class _TactileGlassGlow extends StatefulWidget {
  const _TactileGlassGlow({
    required this.glowColor,
    required this.glowRadius,
    required this.child,
  });

  final Color glowColor;
  final double glowRadius;
  final Widget child;

  @override
  State<_TactileGlassGlow> createState() => _TactileGlassGlowState();
}

class _TactileGlassGlowState extends State<_TactileGlassGlow> {
  Offset? _localPos;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      opaque: false,
      onHover: (e) => setState(() => _localPos = e.localPosition),
      onExit: (_) => setState(() {
        _localPos = null;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) => setState(() {
          _localPos = e.localPosition;
          _pressed = true;
        }),
        onPointerMove: (e) {
          if (_pressed) setState(() => _localPos = e.localPosition);
        },
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: CustomPaint(
          painter: _PointerGlowPainter(
            position: _localPos,
            color: widget.glowColor,
            radiusFactor: widget.glowRadius,
            intensity: _pressed ? 1.0 : 0.62,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _PointerGlowPainter extends CustomPainter {
  const _PointerGlowPainter({
    required this.position,
    required this.color,
    required this.radiusFactor,
    required this.intensity,
  });

  final Offset? position;
  final Color color;
  final double radiusFactor;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final pos = position;
    if (pos == null || size.isEmpty) return;
    final radius =
        math.max(size.shortestSide, 28.0) * radiusFactor.clamp(0.4, 2.0);
    final effectiveAlpha = (color.a * intensity).clamp(0.0, 0.55);
    if (effectiveAlpha <= 0.001) return;
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        pos,
        radius,
        <Color>[
          color.withValues(alpha: effectiveAlpha),
          color.withValues(alpha: 0.0),
        ],
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _PointerGlowPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.color != color ||
      oldDelegate.radiusFactor != radiusFactor ||
      oldDelegate.intensity != intensity;
}

List<double> _saturationMatrix(double sat) {
  final inv = 1.0 - sat;
  final r = 0.2126 * inv;
  final g = 0.7152 * inv;
  final b = 0.0722 * inv;
  return <double>[
    r + sat, g, b, 0, 0,
    r, g + sat, b, 0, 0,
    r, g, b + sat, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

class _GlassBackdropSpec {
  const _GlassBackdropSpec({
    required this.blurSigma,
    required this.saturation,
  });

  final double blurSigma;
  final double saturation;

  ui.ImageFilter build() {
    final blur = ui.ImageFilter.blur(
      sigmaX: blurSigma,
      sigmaY: blurSigma,
      tileMode: ui.TileMode.clamp,
    );
    if ((saturation - 1.0).abs() < 0.01) return blur;
    return ui.ImageFilter.compose(
      outer: blur,
      inner: ColorFilter.matrix(_saturationMatrix(saturation)),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _GlassBackdropSpec &&
      other.blurSigma == blurSigma &&
      other.saturation == saturation;

  @override
  int get hashCode => Object.hash(blurSigma, saturation);
}

class _CachedBackdropFilter extends SingleChildRenderObjectWidget {
  const _CachedBackdropFilter({
    required this.spec,
    super.child,
  });

  final _GlassBackdropSpec spec;

  @override
  _RenderCachedBackdropFilter createRenderObject(BuildContext context) =>
      _RenderCachedBackdropFilter(spec: spec);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCachedBackdropFilter renderObject,
  ) {
    renderObject.spec = spec;
  }
}

class _RenderCachedBackdropFilter extends RenderProxyBox {
  _RenderCachedBackdropFilter({required _GlassBackdropSpec spec})
      : _spec = spec;

  _GlassBackdropSpec _spec;
  ui.ImageFilter? _cachedFilter;

  set spec(_GlassBackdropSpec value) {
    if (_spec == value) return;
    _spec = value;
    _cachedFilter = null;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final filter = _cachedFilter ??= _spec.build();
    if (layer == null) {
      layer = BackdropFilterLayer(filter: filter);
    } else {
      final backdrop = layer! as BackdropFilterLayer;
      if (backdrop.filter != filter) {
        backdrop.filter = filter;
      }
    }
    context.pushLayer(layer!, super.paint, offset);
  }
}

/// Separate nested [BackdropFilter] pass running `deskmint_liquid_glass.frag`
/// directly via `ui.ImageFilter.shader` (NEVER `ImageFilter.compose(shader, blur)`),
/// so Impeller's bound backdrop texture matches the exact clipped bounds with
/// zero 25px blur-origin padding seam.
class _OpticalGlassShaderFilter extends SingleChildRenderObjectWidget {
  const _OpticalGlassShaderFilter({
    required this.program,
    required this.shapeSpec,
    required this.params,
    required this.devicePixelRatio,
    super.child,
  });

  final ui.FragmentProgram program;
  final LiquidGlassShapeSpec shapeSpec;
  final LiquidGlassOpticalParams params;
  final double devicePixelRatio;

  @override
  _RenderOpticalGlassShaderFilter createRenderObject(BuildContext context) =>
      _RenderOpticalGlassShaderFilter(
        program: program,
        shapeSpec: shapeSpec,
        params: params,
        devicePixelRatio: devicePixelRatio,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderOpticalGlassShaderFilter renderObject,
  ) {
    renderObject
      ..program = program
      ..shapeSpec = shapeSpec
      ..params = params
      ..devicePixelRatio = devicePixelRatio;
  }
}

class _RenderOpticalGlassShaderFilter extends RenderProxyBox {
  _RenderOpticalGlassShaderFilter({
    required ui.FragmentProgram program,
    required LiquidGlassShapeSpec shapeSpec,
    required LiquidGlassOpticalParams params,
    required double devicePixelRatio,
  })  : _program = program,
        _shapeSpec = shapeSpec,
        _params = params,
        _devicePixelRatio = devicePixelRatio;

  ui.FragmentProgram _program;
  LiquidGlassShapeSpec _shapeSpec;
  LiquidGlassOpticalParams _params;
  double _devicePixelRatio;

  ui.FragmentShader? _shader;
  ui.ImageFilter? _cachedFilter;
  Size? _lastSize;

  set program(ui.FragmentProgram value) {
    if (identical(_program, value)) return;
    _program = value;
    _shader?.dispose();
    _shader = null;
    _cachedFilter = null;
    markNeedsPaint();
  }

  set shapeSpec(LiquidGlassShapeSpec value) {
    if (_shapeSpec == value) return;
    _shapeSpec = value;
    _cachedFilter = null;
    markNeedsPaint();
  }

  set params(LiquidGlassOpticalParams value) {
    if (_params == value) return;
    _params = value;
    _cachedFilter = null;
    markNeedsPaint();
  }

  set devicePixelRatio(double value) {
    if (_devicePixelRatio == value) return;
    _devicePixelRatio = value;
    _cachedFilter = null;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void dispose() {
    _shader?.dispose();
    _shader = null;
    _cachedFilter = null;
    super.dispose();
  }

  ui.ImageFilter _ensureFilter(Size paintSize) {
    if (_cachedFilter != null && _lastSize == paintSize) {
      return _cachedFilter!;
    }
    final shader = _shader ??= _program.fragmentShader();
    final dpr = _devicePixelRatio.clamp(1.0, 4.0);
    final aspect =
        paintSize.height > 0.0 ? paintSize.width / paintSize.height : 1.0;
    final radiusNorm = _shapeSpec.normalizedRadiusForSize(paintSize);
    final tint = _params.tintColor;

    // Indices 0..1 are reserved for engine-bound `u_size`; user floats begin at 2.
    shader
      ..setFloat(2, aspect)
      ..setFloat(3, radiusNorm)
      ..setFloat(4, _params.refractStrength)
      ..setFloat(5, _params.dispersionPx * dpr)
      ..setFloat(6, _params.shaderBlurPx * dpr)
      ..setFloat(7, tint.r)
      ..setFloat(8, tint.g)
      ..setFloat(9, tint.b)
      ..setFloat(10, tint.a)
      ..setFloat(11, _params.dark ? 1.0 : 0.0)
      ..setFloat(12, _params.highlight)
      ..setFloat(13, _shapeSpec.isSquircle ? 1.0 : 0.0);

    _lastSize = paintSize;
    return _cachedFilter = ui.ImageFilter.shader(shader);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) {
      super.paint(context, offset);
      return;
    }
    final filter = _ensureFilter(size);
    if (layer == null) {
      layer = BackdropFilterLayer(filter: filter);
    } else {
      final backdrop = layer! as BackdropFilterLayer;
      if (backdrop.filter != filter) {
        backdrop.filter = filter;
      }
    }
    context.pushLayer(layer!, super.paint, offset);
  }
}

class _OuterGlassShadowPainter extends CustomPainter {
  const _OuterGlassShadowPainter({
    required this.shape,
    required this.shadows,
    this.textDirection,
  });

  final ShapeBorder shape;
  final List<BoxShadow>? shadows;
  final TextDirection? textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final list = shadows;
    if (list == null || list.isEmpty || size.isEmpty) return;
    final rect = Offset.zero & size;
    final shapePath = shape.getOuterPath(rect, textDirection: textDirection);
    // Clip strictly OUTSIDE the glass shape so BackdropFilter never samples
    // or blurs its own drop shadow.
    final outsideClip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(48))
      ..addPath(shapePath, Offset.zero);

    canvas.save();
    canvas.clipPath(outsideClip);
    for (final s in list) {
      final paint = s.toPaint();
      final Path shifted;
      if (s.spreadRadius == 0) {
        shifted = shapePath.shift(s.offset);
      } else {
        final spreadRect = rect.inflate(s.spreadRadius);
        if (spreadRect.width <= 0 || spreadRect.height <= 0) continue;
        shifted = shape
            .getOuterPath(spreadRect, textDirection: textDirection)
            .shift(s.offset);
      }
      canvas.drawPath(shifted, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OuterGlassShadowPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.shadows != shadows ||
      oldDelegate.textDirection != textDirection;
}

class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.level,
    required this.shape,
    required this.floating,
    required this.reducedMotion,
    this.shadowWhenFlat = false,
    this.margin,
    this.padding,
    this.highlight = 0.0,
    this.lensBulge = 0.0,
    this.tintOverride,
    this.blurOverride,
    this.strengthOverride,
    required this.child,
  });

  final LiquidGlassLevel level;
  final ShapeBorder shape;
  final bool floating;
  final bool reducedMotion;
  final bool shadowWhenFlat;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double highlight;
  final double lensBulge;
  final Color? tintOverride;
  final double? blurOverride;
  final double? strengthOverride;
  final Widget child;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  void _onShaderReady() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _maybeListenForShader();
  }

  @override
  void didUpdateWidget(covariant LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeListenForShader();
  }

  void _maybeListenForShader() {
    if (widget.level != LiquidGlassLevel.none &&
        widget.floating &&
        ui.ImageFilter.isShaderFilterSupported &&
        _LiquidGlassShaderRegistry.program == null) {
      _LiquidGlassShaderRegistry.addListener(_onShaderReady);
    }
  }

  @override
  void dispose() {
    _LiquidGlassShaderRegistry.removeListener(_onShaderReady);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    if (widget.level == LiquidGlassLevel.none) {
      return Container(
        margin: widget.margin,
        padding: widget.padding,
        decoration: ShapeDecoration(
          color: widget.tintOverride ??
              (theme.dark ? theme.raised : theme.sidebarBg)
                  .withValues(alpha: widget.floating ? 0.96 : 1.0),
          shape: widget.shape,
          shadows: (widget.floating && widget.shadowWhenFlat)
              ? const [
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 16,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: widget.child,
      );
    }

    final isUltra = widget.level == LiquidGlassLevel.ultra;
    final dark = theme.dark;
    final tint = widget.tintOverride ??
        (isUltra
            ? (dark ? const Color(0xFF161820) : const Color(0xFFFAFBFD))
            : (dark ? theme.surface : const Color(0xFFFFFFFF)));
    final tintAlpha = widget.tintOverride != null
        ? tint.a
        : (isUltra ? (dark ? 0.56 : 0.72) : (dark ? 0.74 : 0.82));

    final shadows = widget.floating
        ? (isUltra
            ? [
                BoxShadow(
                  color: Color(dark ? 0x42000000 : 0x160B0B0D),
                  blurRadius: 20,
                  spreadRadius: -2,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Color(dark ? 0x20000000 : 0x0C0B0B0D),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x20000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ])
        : null;

    final dir = Directionality.maybeOf(context);
    final shapeSpec =
        widget.floating ? liquidGlassShapeSpecForBorder(widget.shape, dir) : null;
    final shaderProgram = ui.ImageFilter.isShaderFilterSupported
        ? _LiquidGlassShaderRegistry.program
        : null;

    final Widget glassBody;
    if (shapeSpec != null && shaderProgram != null) {
      final opticalAlpha = widget.tintOverride != null
          ? (tint.a * (isUltra ? 0.86 : 0.92)).clamp(0.18, 0.88)
          : (isUltra ? (dark ? 0.50 : 0.62) : (dark ? 0.66 : 0.74));
      final opticalParams = liquidGlassOpticalParamsForSurface(
        level: widget.level,
        dark: dark,
        reducedMotion: widget.reducedMotion,
        tintColor: tint.withValues(alpha: opticalAlpha),
        highlight: widget.highlight,
        blurOverride: widget.blurOverride,
        strengthOverride: widget.strengthOverride,
      );
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;

      // Layer a separate Gaussian blur BackdropFilter first, then a separate
      // nested optical refraction ImageFilter.shader BackdropFilter (NEVER
      // ImageFilter.compose(shader, blur)) to avoid Impeller's ~25px blur
      // padding origin mismatch.
      glassBody = ClipPath(
        clipper: ShapeBorderClipper(shape: widget.shape, textDirection: dir),
        child: _CachedBackdropFilter(
          spec: _GlassBackdropSpec(
            blurSigma: opticalParams.preBlurSigma,
            saturation: 1.0,
          ),
          child: _OpticalGlassShaderFilter(
            program: shaderProgram,
            shapeSpec: shapeSpec,
            params: opticalParams,
            devicePixelRatio: dpr,
            child: CustomPaint(
              painter: _LiquidGlassSheenPainter(
                level: widget.level,
                dark: dark,
                accentColor: theme.accentColor,
                highlight: widget.highlight,
                optical: true,
              ),
              foregroundPainter: _LiquidGlassRimPainter(
                shape: widget.shape,
                textDirection: dir,
                level: widget.level,
                floating: widget.floating,
                dark: dark,
                accentColor: theme.accentColor,
                lineColor: theme.line,
                highlight: widget.highlight,
                optical: true,
              ),
              child: Padding(
                padding: widget.padding ?? EdgeInsets.zero,
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    } else {
      // Docked edge bars (non-closed Border), Skia test fallback, and initial
      // pre-shader warmup frame use crisp frosted BackdropFilter.
      final blurSigma = widget.blurOverride ??
          switch ((isUltra, widget.reducedMotion)) {
            (true, false) => 12.0,
            (true, true) => 8.0,
            (false, false) => 14.0,
            (false, true) => 9.0,
          };

      final spec = _GlassBackdropSpec(
        blurSigma: blurSigma,
        saturation: isUltra ? (dark ? 1.24 : 1.16) : 1.0,
      );

      glassBody = ClipPath(
        clipper: ShapeBorderClipper(shape: widget.shape, textDirection: dir),
        child: _CachedBackdropFilter(
          spec: spec,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tint.withValues(alpha: tintAlpha),
            ),
            child: CustomPaint(
              painter: _LiquidGlassSheenPainter(
                level: widget.level,
                dark: dark,
                accentColor: theme.accentColor,
                highlight: widget.highlight,
              ),
              foregroundPainter: _LiquidGlassRimPainter(
                shape: widget.shape,
                textDirection: dir,
                level: widget.level,
                floating: widget.floating,
                dark: dark,
                accentColor: theme.accentColor,
                lineColor: theme.line,
                highlight: widget.highlight,
              ),
              child: Padding(
                padding: widget.padding ?? EdgeInsets.zero,
                child: widget.child,
              ),
            ),
          ),
        ),
      );
    }

    final glass = CustomPaint(
      painter: _OuterGlassShadowPainter(
        shape: widget.shape,
        shadows: shadows,
        textDirection: dir,
      ),
      child: glassBody,
    );

    if (widget.margin != null) {
      return Padding(padding: widget.margin!, child: glass);
    }
    return glass;
  }
}

class _LiquidGlassSheenPainter extends CustomPainter {
  const _LiquidGlassSheenPainter({
    required this.level,
    required this.dark,
    required this.accentColor,
    required this.highlight,
    this.optical = false,
  });

  final LiquidGlassLevel level;
  final bool dark;
  final Color accentColor;
  final double highlight;
  final bool optical;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final isUltra = level == LiquidGlassLevel.ultra;
    final sheenScale = optical ? 0.45 : 1.0;

    // 1. Curved top caustic glass sheen (widget-local, behind child content).
    final topBand = Rect.fromLTWH(0, 0, size.width, size.height * 0.44);
    final topPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFFFFFF).withValues(
            alpha: (((isUltra ? (dark ? 0.14 : 0.48) : (dark ? 0.08 : 0.28)) +
                        highlight * 0.10) *
                    sheenScale)
                .clamp(0.0, 0.80),
          ),
          const Color(0x00FFFFFF),
        ],
      ).createShader(topBand);
    canvas.drawRect(topBand, topPaint);

    // 2. Subtle bottom ambient bounce (ultra).
    if (isUltra) {
      final bottomBand = Rect.fromLTWH(
        0,
        size.height * 0.76,
        size.width,
        size.height * 0.24,
      );
      final bounceColor = dark
          ? accentColor.withValues(
              alpha: (0.06 + highlight * 0.04) * sheenScale)
          : const Color(0xFFFFFFFF).withValues(alpha: 0.24 * sheenScale);
      final bottomPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [bounceColor, bounceColor.withValues(alpha: 0)],
        ).createShader(bottomBand);
      canvas.drawRect(bottomBand, bottomPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassSheenPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.dark != dark ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.highlight != highlight ||
      oldDelegate.optical != optical;
}

class _LiquidGlassRimPainter extends CustomPainter {
  const _LiquidGlassRimPainter({
    required this.shape,
    required this.level,
    required this.floating,
    required this.dark,
    required this.accentColor,
    required this.lineColor,
    required this.highlight,
    this.textDirection,
    this.optical = false,
  });

  final ShapeBorder shape;
  final TextDirection? textDirection;
  final LiquidGlassLevel level;
  final bool floating;
  final bool dark;
  final Color accentColor;
  final Color lineColor;
  final double highlight;
  final bool optical;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final isUltra = level == LiquidGlassLevel.ultra;
    final rimScale = optical ? 0.78 : 1.0;

    // Exact Fresnel specular glass rim following `shape`'s true contour
    // (top-left bright key, subtle sides, bottom-right cool bounce, plus faint
    // inner prism highlight in ultra).
    if (floating) {
      final edgeGain = (1.0 + highlight * 0.25) * rimScale;
      final innerRect = rect.deflate(1.7);
      if (isUltra && innerRect.width > 0 && innerRect.height > 0) {
        final innerPath = shape.getOuterPath(
          innerRect,
          textDirection: textDirection,
        );
        final innerPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              const Color(0xFFFFFFFF).withValues(
                  alpha: ((dark ? 0.14 : 0.55) * edgeGain).clamp(0.0, 1.0)),
              const Color(0x00FFFFFF),
              accentColor.withValues(alpha: (dark ? 0.10 : 0.06) * rimScale),
              const Color(0xFFFFFFFF).withValues(
                  alpha: ((dark ? 0.09 : 0.35) * edgeGain).clamp(0.0, 1.0)),
            ],
            stops: const [0.0, 0.38, 0.72, 1.0],
          ).createShader(rect);
        canvas.drawPath(innerPath, innerPaint);
      }

      final rimRect = rect.deflate(0.6);
      if (rimRect.width > 0 && rimRect.height > 0) {
        final rimPath = shape.getOuterPath(
          rimRect,
          textDirection: textDirection,
        );
        final rimPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isUltra ? 1.05 : 0.95
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isUltra
                ? [
                    const Color(0xFFFFFFFF).withValues(
                        alpha:
                            ((dark ? 0.34 : 0.90) * edgeGain).clamp(0.0, 1.0)),
                    lineColor,
                    lineColor,
                    const Color(0xFFFFFFFF).withValues(
                        alpha:
                            ((dark ? 0.20 : 0.62) * edgeGain).clamp(0.0, 1.0)),
                  ]
                : [
                    const Color(0xFFFFFFFF)
                        .withValues(alpha: (dark ? 0.18 : 0.50) * rimScale),
                    lineColor,
                    const Color(0xFFFFFFFF)
                        .withValues(alpha: (dark ? 0.10 : 0.30) * rimScale),
                  ],
            stops:
                isUltra ? const [0.0, 0.35, 0.70, 1.0] : const [0.0, 0.5, 1.0],
          ).createShader(rect);
        canvas.drawPath(rimPath, rimPaint);
      }
    } else {
      final topEdge = Paint()
        ..strokeWidth = 1.0
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            lineColor,
            const Color(0xFFFFFFFF)
                .withValues(alpha: isUltra ? (dark ? 0.28 : 0.75) : 0.20),
            lineColor,
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, 2));
      canvas.drawLine(
        const Offset(0, 0.5),
        Offset(size.width, 0.5),
        topEdge,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassRimPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.level != level ||
      oldDelegate.floating != floating ||
      oldDelegate.dark != dark ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.highlight != highlight ||
      oldDelegate.optical != optical;
}

class LiquidLensPill extends StatelessWidget {
  const LiquidLensPill({
    super.key,
    required this.level,
    required this.activity,
    required this.animate,
    this.tintedAccent = false,
    this.stretchOffset = Offset.zero,
  });

  final LiquidGlassLevel level;

  /// 0.0 = resting selected capsule, 1.0 = active tap/drag glass droplet.
  final double activity;
  final bool animate;
  final bool tintedAccent;
  final Offset stretchOffset;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final active = activity.clamp(0.0, 1.0);

    final Widget pill;
    switch (level) {
      case LiquidGlassLevel.none:
        pill = DecoratedBox(
          decoration: ShapeDecoration(
            color: tintedAccent
                ? theme.accentSoft
                : theme.ink.withValues(alpha: theme.dark ? 0.08 : 0.08),
            shape: const StadiumBorder(),
          ),
        );
      case LiquidGlassLevel.standard:
        pill = DecoratedBox(
          decoration: ShapeDecoration(
            color: theme.dark
                ? const Color(0xFFFFFFFF)
                    .withValues(alpha: 0.10 + active * 0.06)
                : const Color(0xFF000000)
                    .withValues(alpha: 0.06 + active * 0.04),
            shape: StadiumBorder(
              side: BorderSide(
                color: theme.dark
                    ? const Color(0xFFFFFFFF)
                        .withValues(alpha: 0.14 + active * 0.14)
                    : const Color(0xFFFFFFFF)
                        .withValues(alpha: 0.50 + active * 0.25),
                width: 0.9,
              ),
            ),
          ),
        );
      case LiquidGlassLevel.ultra:
        pill = CustomPaint(
          painter: _LiquidLensPainter(
            dark: theme.dark,
            accentColor: theme.accentColor,
            activity: active,
          ),
        );
    }

    final bool hasStretch =
        animate && level != LiquidGlassLevel.none && stretchOffset != Offset.zero;
    final double dragX = hasStretch ? stretchOffset.dx.clamp(-12.0, 12.0) : 0.0;
    final double dragY = hasStretch ? stretchOffset.dy.clamp(-12.0, 12.0) : 0.0;
    final double stretchScaleX = 1.0 + dragX.abs() * 0.008 - dragY.abs() * 0.004;
    final double stretchScaleY = 1.0 + dragY.abs() * 0.008 - dragX.abs() * 0.005;

    return Transform.scale(
      scaleY: (animate ? 1.0 + 0.08 * active : 1.0) * stretchScaleY,
      scaleX: (animate ? 1.0 + 0.03 * active : 1.0) * stretchScaleX,
      child: hasStretch
          ? Transform.translate(
              offset: Offset(dragX * 0.25, dragY * 0.25),
              child: pill,
            )
          : pill,
    );
  }
}

class _LiquidLensPainter extends CustomPainter {
  const _LiquidLensPainter({
    required this.dark,
    required this.accentColor,
    required this.activity,
  });

  final bool dark;
  final Color accentColor;
  final double activity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(size.height / 2),
    );

    // Subtle lift shadow when tapped/dragged
    if (activity > 0.02) {
      canvas.drawRRect(
        rrect.shift(const Offset(0, 1.5)),
        Paint()
          ..color = Color(dark ? 0x38000000 : 0x18000000)
              .withValues(alpha: (dark ? 0.22 : 0.10) * activity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.lerp(
            const Color(0xFFFFFFFF),
            accentColor,
            0.16,
          )!
              .withValues(alpha: (dark ? 0.13 : 0.42) + activity * 0.14),
          accentColor.withValues(
              alpha: (dark ? 0.10 : 0.11) + activity * 0.06),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bodyPaint);

    canvas.save();
    canvas.clipRRect(rrect);
    final sheenRect = Rect.fromLTWH(0, 0, size.width, size.height * 0.46);
    final sheenPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFFFFFFFF)
              .withValues(alpha: (dark ? 0.20 : 0.62) + activity * 0.22),
          const Color(0x00FFFFFF),
        ],
      ).createShader(sheenRect);
    canvas.drawRect(sheenRect, sheenPaint);
    canvas.restore();

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0 + activity * 0.35
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          const Color(0xFFFFFFFF)
              .withValues(alpha: (dark ? 0.36 : 0.85) + activity * 0.15),
          accentColor.withValues(alpha: dark ? 0.20 : 0.18),
          const Color(0xFFFFFFFF)
              .withValues(alpha: (dark ? 0.22 : 0.56) + activity * 0.14),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidLensPainter oldDelegate) =>
      oldDelegate.dark != dark ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.activity != activity;
}

Offset _tooltipBelowPosition(TooltipPositionContext ctx) =>
    positionDependentBox(
      size: ctx.overlaySize,
      childSize: ctx.tooltipSize,
      target: ctx.target,
      verticalOffset: ctx.targetSize.height / 2 + 8,
      margin: 10,
      preferBelow: true,
    );

/// Wraps any hoverable control with a frosted Liquid Glass tooltip that always
/// appears cleanly below the control (flipping above only at the bottom edge).
Widget wrapGlassTooltip(
  BuildContext context,
  YpmTheme theme,
  String label,
  Widget child,
) {
  if (label.isEmpty || Overlay.maybeOf(context) == null) return child;
  final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
      MediaQuery.disableAnimationsOf(context);
  return RawTooltip(
    semanticsTooltip: label,
    hoverDelay: const Duration(milliseconds: 220),
    positionDelegate: _tooltipBelowPosition,
    tooltipBuilder: (context, animation) {
      final hasGlass = theme.liquidGlass != LiquidGlassLevel.none;
      final curved = reducedMotion
          ? null
          : CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
      final labelWidget = Text(
        label,
        style: theme.caption(color: theme.ink, weight: FontWeight.w500),
      );
      final pill = YpmThemeScope(
        theme: theme,
        child: LiquidGlassSurface(
          level: theme.liquidGlass,
          shape: StadiumBorder(side: BorderSide(color: theme.lineStrong)),
          floating: true,
          shadowWhenFlat: true,
          reducedMotion: reducedMotion,
          blurOverride: reducedMotion ? 8.0 : 14.0,
          tintOverride: theme.liquidGlass == LiquidGlassLevel.none
              ? null
              : (theme.dark
                      ? const Color(0xFF1C1E26)
                      : const Color(0xFFFFFFFF))
                  .withValues(alpha: theme.dark ? 0.78 : 0.86),
          highlight: 0.16,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5.5),
          child: curved != null && hasGlass
              ? FadeTransition(opacity: curved, child: labelWidget)
              : labelWidget,
        ),
      );
      if (curved == null) {
        return IgnorePointer(child: pill);
      }
      final animated = SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.16),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: hasGlass ? 0.86 : 0.94, end: 1.0)
              .animate(curved),
          child: pill,
        ),
      );
      return IgnorePointer(
        child: hasGlass
            ? animated
            : FadeTransition(opacity: curved, child: animated),
      );
    },
    child: child,
  );
}

class LiquidGlassCircleButton extends StatefulWidget {
  const LiquidGlassCircleButton({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
    this.active = false,
    this.iconSize = 20,
    this.size,
  });

  final String label;
  final ToolGlyphKind icon;
  final VoidCallback? onTap;
  final bool active;
  final double iconSize;
  final double? size;

  @override
  State<LiquidGlassCircleButton> createState() =>
      _LiquidGlassCircleButtonState();
}

class _LiquidGlassCircleButtonState extends State<LiquidGlassCircleButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final enabled = widget.onTap != null;
    final dimension = widget.size ?? YpmTheme.toolButtonSize(context);
    final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
        MediaQuery.disableAnimationsOf(context);
    final useTactileGlass =
        !reducedMotion && enabled && theme.liquidGlass != LiquidGlassLevel.none;
    final scale = !reducedMotion
        ? (useTactileGlass
            ? (_hovered ? 1.03 : 1.0)
            : (_pressed ? 1.06 : (_hovered ? 1.03 : 1.0)))
        : 1.0;

    final tintOverride = widget.active
        ? theme.accentSoft.withValues(alpha: theme.dark ? 0.34 : 0.28)
        : null;

    final surface = LiquidGlassSurface(
      level: theme.liquidGlass,
      shape: CircleBorder(
        side: BorderSide(
          color: widget.active
              ? theme.accentColor.withValues(alpha: 0.45)
              : theme.lineStrong,
        ),
      ),
      floating: true,
      reducedMotion: reducedMotion,
      highlight:
          !enabled ? 0.0 : (_pressed ? 0.55 : (_hovered ? 0.25 : 0.0)),
      tintOverride: tintOverride,
      child: wrapLiquidGlow(
        enabled: useTactileGlass,
        glowColor: (widget.active ? theme.accentColor : const Color(0xFFFFFFFF))
            .withValues(alpha: theme.dark ? 0.22 : 0.34),
        glowRadius: 0.95,
        child: SizedBox.square(
          dimension: dimension,
          child: Center(
            child: ToolGlyph(
              widget.icon,
              size: widget.iconSize,
              color: !enabled
                  ? theme.faint
                  : widget.active
                      ? theme.accentColor
                      : theme.ink,
            ),
          ),
        ),
      ),
    );

    final button = Semantics(
      label: widget.label,
      button: true,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: scale,
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 140),
            curve: PrismSprings.detentCurve,
            child: wrapLiquidStretch(
              enabled: useTactileGlass,
              interactionScale: 1.04,
              stretch: 0.30,
              resistance: 0.14,
              child: surface,
            ),
          ),
        ),
      ),
    );

    return wrapGlassTooltip(context, theme, widget.label, button);
  }
}

class LiquidGlassToolbarAction {
  const LiquidGlassToolbarAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final ToolGlyphKind icon;
  final VoidCallback? onTap;
  final bool active;
}

class LiquidGlassToolbarGroup extends StatefulWidget {
  const LiquidGlassToolbarGroup({
    super.key,
    required this.actions,
    this.iconSize = 20,
  });

  final List<LiquidGlassToolbarAction> actions;
  final double iconSize;

  @override
  State<LiquidGlassToolbarGroup> createState() =>
      _LiquidGlassToolbarGroupState();
}

class _LiquidGlassToolbarGroupState extends State<LiquidGlassToolbarGroup> {
  int? _hoverIndex;
  int? _lastHoverIndex;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final btnSize = YpmTheme.toolButtonSize(context);
    final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
        MediaQuery.disableAnimationsOf(context);
    final pad = 3.0;
    final activeIdx = widget.actions.isEmpty
        ? 0
        : (_hoverIndex ?? _lastHoverIndex ?? 0)
            .clamp(0, widget.actions.length - 1);
    final showIndicator = _hoverIndex != null &&
        widget.actions.isNotEmpty &&
        widget.actions[_hoverIndex!].onTap != null;

    final useTactileGlass = !reducedMotion &&
        theme.liquidGlass != LiquidGlassLevel.none &&
        widget.actions.any((a) => a.onTap != null);

    return wrapLiquidStretch(
      enabled: useTactileGlass,
      interactionScale: 1.025,
      stretch: 0.20,
      resistance: 0.18,
      child: LiquidGlassSurface(
        level: theme.liquidGlass,
        shape: StadiumBorder(side: BorderSide(color: theme.lineStrong)),
        floating: true,
        reducedMotion: reducedMotion,
        padding: EdgeInsets.all(pad),
        highlight: _pressed ? 0.35 : 0.0,
        child: wrapLiquidGlow(
          enabled: useTactileGlass,
          glowColor: const Color(0xFFFFFFFF)
              .withValues(alpha: theme.dark ? 0.18 : 0.30),
          glowRadius: 0.85,
          child: SizedBox(
            width: btnSize * widget.actions.length,
            height: btnSize - pad * 2,
            child: Stack(
              children: [
                if (widget.actions.isNotEmpty)
                  AnimatedPositioned(
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    curve: const Cubic(.22, 1.12, .42, 1),
                    left: activeIdx * btnSize,
                    top: 0,
                    bottom: 0,
                    width: btnSize,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: showIndicator ? 1.0 : 0.0,
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 130),
                        child: AnimatedScale(
                          scale: _pressed ? 1.06 : 1.0,
                          duration: reducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 120),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: theme.ink
                                  .withValues(alpha: theme.dark ? 0.12 : 0.09),
                              shape: StadiumBorder(
                                side: BorderSide(
                                  color: const Color(0xFFFFFFFF).withValues(
                                      alpha: theme.dark ? 0.16 : 0.45),
                                  width: 0.8,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    for (var i = 0; i < widget.actions.length; i++)
                      _buildItem(context, theme, widget.actions[i], i, btnSize,
                          btnSize - pad * 2),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context,
    YpmTheme theme,
    LiquidGlassToolbarAction action,
    int index,
    double width,
    double height,
  ) {
    final enabled = action.onTap != null;
    final button = Semantics(
      label: action.label,
      button: true,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() {
          _hoverIndex = index;
          _lastHoverIndex = index;
        }),
        onExit: (_) => setState(() {
          if (_hoverIndex == index) _hoverIndex = null;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: action.onTap,
          child: SizedBox(
            width: width,
            height: height,
            child: Center(
              child: ToolGlyph(
                action.icon,
                size: widget.iconSize,
                color: !enabled
                    ? theme.faint
                    : action.active
                        ? theme.accentColor
                        : theme.ink,
              ),
            ),
          ),
        ),
      ),
    );
    return wrapGlassTooltip(context, theme, action.label, button);
  }
}

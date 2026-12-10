import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show HSLColor;

import 'icon_smart_trim.dart';

export 'icon_smart_trim.dart'
    show
        SmartTrimAnalysis,
        SmartTrimBounds,
        SmartTrimResult,
        SmartTrimShapeKind,
        SmartTrimmedArtwork,
        StudioStylePreset;

enum IconShape { roundedPlate, squarePlate, preserve }

/// Master icon export resolution (matches Rust `MASTER_SIZE` and ICO decoder limit).
const int styledIconMasterSize = 512;

/// Apple iOS-style superellipse exponent (`|x/a|^n + |y/b|^n = 1`).
const double squircleExponent = 5.2;

Future<IconShape> classifyIcon(Uint8List? png) async {
  if (png == null) return IconShape.preserve;
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(
      png,
      targetWidth: 64,
      allowUpscaling: false,
    );
    image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData();
    if (rgba == null) return IconShape.preserve;
    return classifyIconAlpha(rgba, image.width, image.height);
  } catch (_) {
    return IconShape.preserve;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

IconShape classifyIconAlpha(ByteData rgba, int width, int height) {
  bool solid(int x, int y) => rgba.getUint8((y * width + x) * 4 + 3) >= 192;
  var left = width, top = height, right = -1, bottom = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (!solid(x, y)) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  final w = right - left + 1;
  final h = bottom - top + 1;
  if (w < 20 || h < 20 || w / h < .9 || w / h > 1.11) {
    return IconShape.preserve;
  }

  bool sample(double x, double y) =>
      solid(left + (x * (w - 1)).round(), top + (y * (h - 1)).round());
  const middle = [.25, .375, .5, .625, .75];
  for (final q in middle) {
    if (!sample(q, .035) ||
        !sample(q, .965) ||
        !sample(.035, q) ||
        !sample(.965, q)) {
      return IconShape.preserve;
    }
  }
  for (final y in middle) {
    for (final x in middle) {
      if (!sample(x, y)) return IconShape.preserve;
    }
  }

  var squareCorners = 0, roundedCorners = 0;
  for (final x in [.035, .965]) {
    for (final y in [.035, .965]) {
      final innerX = x < .5 ? .15 : .85;
      final innerY = y < .5 ? .15 : .85;
      if (sample(x, y)) {
        squareCorners++;
      } else if (sample(innerX, innerY) &&
          sample(x, innerY) &&
          sample(innerX, y)) {
        roundedCorners++;
      }
    }
  }
  if (squareCorners == 4) return IconShape.squarePlate;
  if (roundedCorners == 4) return IconShape.roundedPlate;
  return IconShape.preserve;
}

typedef AutoEdgeFit = ({double scale, double radius, bool fill});

/// For a [roundedPlate] or [squarePlate] icon, computes the minimum scale
/// (`100..116`) + `radius: 0, fill: true` so the icon's visible bounding box
/// reaches the outer DeskMint superellipse corners with zero background bleed.
/// Returns `null` for irregular / circular icons so they stay at default `76%`.
AutoEdgeFit? computeAutoEdgeFitAlpha(ByteData rgba, int width, int height) {
  final shape = classifyIconAlpha(rgba, width, height);
  if (shape == IconShape.preserve) return null;
  if (shape == IconShape.squarePlate) {
    return (scale: 100.0, radius: 24.0, fill: true);
  }

  bool opaque(int x, int y) =>
      x >= 0 &&
      y >= 0 &&
      x < width &&
      y < height &&
      rgba.getUint8((y * width + x) * 4 + 3) >= 192;

  var left = width, top = height, right = -1, bottom = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (!opaque(x, y)) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  final bw = right - left + 1;
  final bh = bottom - top + 1;
  if (bw < 20 || bh < 20) return (scale: 100.0, radius: 24.0, fill: true);

  // Superellipse (|u|^5.2 + |v|^5.2 = 1) diagonal corner sits at ~0.8752.
  // Sample at 0.895 so anti-aliased outer corners are 100% covered with zero bleed.
  const cornerDiag = 0.895;
  for (var s = 100; s <= 116; s++) {
    final factor = s / 100.0;
    final sampleOffset = cornerDiag / factor;
    var allCovered = true;
    for (final sx in const [-1.0, 1.0]) {
      for (final sy in const [-1.0, 1.0]) {
        final nx = (0.5 + 0.5 * sx * sampleOffset).clamp(0.0, 1.0);
        final ny = (0.5 + 0.5 * sy * sampleOffset).clamp(0.0, 1.0);
        final px = left + (nx * (bw - 1)).round();
        final py = top + (ny * (bh - 1)).round();
        if (!opaque(px, py)) {
          allCovered = false;
          break;
        }
      }
      if (!allCovered) break;
    }
    if (allCovered) {
      return (scale: s.toDouble(), radius: 24.0, fill: true);
    }
  }
  return (scale: 116.0, radius: 24.0, fill: true);
}

/// Maps the user-facing outer corner `radius` (`0%..50%`) to a continuous
/// Apple-style superellipse exponent: `0%` = sharp square, `24%` = exact
/// Apple squircle (`n = 5.2`), `50%` = exact circle (`n = 2.0`).
double outerSquircleExponent(double radiusPercent) {
  final r = radiusPercent.clamp(0.0, 50.0);
  if (r <= 0.5) return 200.0;
  final t = (50.0 - r) / 26.0;
  return 2.0 + 3.2 * math.pow(t, 1.45).toDouble();
}

Future<AutoEdgeFit?> computeAutoEdgeFit(Uint8List? png) async {
  if (png == null || png.isEmpty) return null;
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(
      png,
      targetWidth: 64,
      allowUpscaling: false,
    );
    image = (await codec.getNextFrame()).image;
    final rgba = await image.toByteData();
    if (rgba == null) return null;
    return computeAutoEdgeFitAlpha(rgba, image.width, image.height);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

/// Builds a smooth mathematical superellipse (`|x/a|^n + |y/b|^n = 1`) inscribed
/// inside [rect], matching DeskMint's Rust master squircle geometry.
ui.Path buildSquirclePath(
  ui.Rect rect, {
  double exponent = squircleExponent,
  int segmentsPerQuadrant = 28,
}) {
  final cx = rect.center.dx;
  final cy = rect.center.dy;
  final rx = rect.width * 0.5;
  final ry = rect.height * 0.5;
  final p = 2.0 / exponent.clamp(2.0, 12.0);
  final path = ui.Path();
  if (rx <= 0 || ry <= 0) return path;

  final steps = math.max(8, segmentsPerQuadrant);
  for (var i = 0; i < steps * 4; i++) {
    final quadrant = i ~/ steps;
    final frac = (i % steps) / steps;
    final theta = frac * (math.pi * 0.5);
    final cosP = math.pow(math.cos(theta).clamp(0.0, 1.0), p).toDouble();
    final sinP = math.pow(math.sin(theta).clamp(0.0, 1.0), p).toDouble();

    final double x;
    final double y;
    switch (quadrant) {
      case 0:
        x = cx + rx * cosP;
        y = cy + ry * sinP;
      case 1:
        x = cx - rx * sinP;
        y = cy + ry * cosP;
      case 2:
        x = cx - rx * cosP;
        y = cy - ry * sinP;
      default:
        x = cx + rx * sinP;
        y = cy - ry * cosP;
    }
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}

(ui.Offset, ui.Offset) _gradientEndpoints(ui.Rect rect, double angleDegrees) {
  final safeAngle = angleDegrees.isFinite ? angleDegrees : 135.0;
  final rad = safeAngle * math.pi / 180.0;
  final dx = math.cos(rad);
  final dy = math.sin(rad);
  final cx = rect.center.dx;
  final cy = rect.center.dy;
  final hx = rect.width * 0.5;
  final hy = rect.height * 0.5;
  return (
    ui.Offset(cx - dx * hx, cy - dy * hy),
    ui.Offset(cx + dx * hx, cy + dy * hy),
  );
}

ui.Color _glassTint(ui.Color color, double alpha) {
  final opaque = color.withValues(alpha: 1.0);
  final hsl = HSLColor.fromColor(opaque);
  final softened = hsl
      .withSaturation((hsl.saturation * 0.58).clamp(0.0, 0.72))
      .withLightness((hsl.lightness * 0.52 + 0.36).clamp(0.32, 0.88))
      .toColor();
  final frosted = ui.Color.lerp(softened, const ui.Color(0xFFF3F7FF), 0.24)!;
  return frosted.withValues(alpha: alpha);
}

ui.Color _darkGlowTint(ui.Color start, ui.Color end) {
  final seed = start.computeLuminance() >= end.computeLuminance() ? start : end;
  final hsl = HSLColor.fromColor(seed.withValues(alpha: 1.0));
  final monochrome = hsl.saturation < 0.08;
  final hue = monochrome ? 218.0 : hsl.hue;
  final sat = monochrome ? 0.24 : hsl.saturation.clamp(0.24, 0.76);
  final light = hsl.lightness < 0.32 ? 0.52 : hsl.lightness.clamp(0.46, 0.68);
  return HSLColor.fromAHSL(1.0, hue, sat, light).toColor();
}

/// Computes high-contrast ink color for fallback vector glyphs on [stylePreset].
ui.Color glyphInkForStyle(StudioStylePreset stylePreset, ui.Color start) {
  switch (stylePreset) {
    case StudioStylePreset.dark:
      return const ui.Color(0xFFFFFFFF);
    case StudioStylePreset.liquidGlass:
      return start.computeLuminance() > 0.84
          ? const ui.Color(0xFF18181B)
          : const ui.Color(0xFFFFFFFF);
    case StudioStylePreset.classic:
    case StudioStylePreset.skeuo:
    case StudioStylePreset.original:
      return start.computeLuminance() > 0.72
          ? const ui.Color(0xFF18181B)
          : const ui.Color(0xFFFFFFFF);
  }
}

/// Paints the stylized squircle plate background for [stylePreset].
/// Shared verbatim between the live widget badge and the 512px PNG/ICO exporter.
void paintStyledIconPlate(
  ui.Canvas canvas,
  ui.Size size, {
  required ui.Color start,
  required ui.Color end,
  required double angle,
  double radius = 24.0,
  double glassLightIntensity = 0.65,
  required StudioStylePreset stylePreset,
}) {
  if (!stylePreset.usesPlate) return;

  final s = math.min(size.width, size.height);
  final rect = ui.Rect.fromLTWH(
    (size.width - s) * 0.5,
    (size.height - s) * 0.5,
    s,
    s,
  );
  final clipPath = buildSquirclePath(
    rect,
    exponent: outerSquircleExponent(radius),
  );
  final (gradStart, gradEnd) = _gradientEndpoints(rect, angle);

  canvas.save();
  canvas.clipPath(clipPath);

  switch (stylePreset) {
    case StudioStylePreset.classic:
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(gradStart, gradEnd, [
            start.withValues(alpha: 1.0),
            end.withValues(alpha: 1.0),
          ]),
      );

    case StudioStylePreset.liquidGlass:
      // 1. Translucent tinted frosted glass base so desktop wallpaper subtly shines through.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(gradStart, gradEnd, [
            _glassTint(start, 0.50),
            _glassTint(end, 0.36),
          ]),
      );
      final lightFactor =
          (glassLightIntensity.clamp(0.0, 1.0) / 0.65).clamp(0.0, 1.55);
      ui.Color whiteLight(double baseAlpha) => const ui.Color(0xFFFFFFFF)
          .withValues(alpha: (baseAlpha * lightFactor).clamp(0.0, 1.0));
      // 2. Soft internal vertical milk-glass sheen.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            [
              whiteLight(0.21),
              whiteLight(0.03),
              whiteLight(0.12),
            ],
            const [0.0, 0.54, 1.0],
          ),
      );
      // 3. Directional glass specular sweep following [angle] (radial + linear highlight sheen).
      final specularOrigin = ui.Offset.lerp(rect.center, gradStart, 0.72)!;
      final sweepEnd = ui.Offset.lerp(gradStart, gradEnd, 0.62)!;
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            specularOrigin,
            s * 0.68,
            [
              whiteLight(0.44),
              whiteLight(0.13),
              const ui.Color(0x00FFFFFF),
            ],
            const [0.0, 0.44, 1.0],
          ),
      );
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            gradStart,
            sweepEnd,
            [
              whiteLight(0.26),
              whiteLight(0.06),
              const ui.Color(0x00FFFFFF),
            ],
            const [0.0, 0.48, 1.0],
          ),
      );
      // 4. Subtle inner depth vignette toward the edge opposite the light source.
      final vignetteTint =
          ui.Color.lerp(end, const ui.Color(0xFF0A1020), 0.68)!
              .withValues(alpha: 0.19);
      final vignetteCenter = ui.Offset.lerp(rect.center, gradStart, 0.14)!;
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            vignetteCenter,
            s * 0.80,
            [
              const ui.Color(0x00000000),
              const ui.Color(0x00000000),
              vignetteTint,
            ],
            const [0.0, 0.62, 1.0],
          ),
      );

    case StudioStylePreset.dark:
      // 1. Deep obsidian-charcoal squircle gradient (#23262F -> #111318).
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            const [
              ui.Color(0xFF23262F),
              ui.Color(0xFF191C24),
              ui.Color(0xFF111318),
            ],
            const [0.0, 0.50, 1.0],
          ),
      );
      // 2. Subtle top ambient lift + bottom depth.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [
              ui.Color(0x14FFFFFF),
              ui.Color(0x00FFFFFF),
              ui.Color(0x36000000),
            ],
            const [0.0, 0.40, 1.0],
          ),
      );
      // 3. Soft tinted ambient glow behind the foreground artwork so logos pop.
      final glow = _darkGlowTint(start, end);
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            rect.center,
            s * 0.48,
            [
              glow.withValues(alpha: 0.25),
              glow.withValues(alpha: 0.09),
              glow.withValues(alpha: 0.0),
            ],
            const [0.0, 0.52, 1.0],
          ),
      );

    case StudioStylePreset.skeuo:
      // 1. User's gradient plate base.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(gradStart, gradEnd, [
            start.withValues(alpha: 1.0),
            end.withValues(alpha: 1.0),
          ]),
      );
      // 2. Rich convex top-to-bottom lighting overlay.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [
              ui.Color(0x52FFFFFF),
              ui.Color(0x14FFFFFF),
              ui.Color(0x00000000),
              ui.Color(0x42000000),
            ],
            const [0.0, 0.34, 0.58, 1.0],
          ),
      );
      // 3. Soft tactile upper dome reflection.
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            ui.Offset(rect.center.dx, rect.top + s * 0.08),
            s * 0.64,
            const [
              ui.Color(0x38FFFFFF),
              ui.Color(0x10FFFFFF),
              ui.Color(0x00FFFFFF),
            ],
            const [0.0, 0.46, 1.0],
          ),
      );

    case StudioStylePreset.original:
      break;
  }

  canvas.restore();
}

/// Paints the top-layer optical refraction rim / tactile specular bevel for
/// [stylePreset] above the plate & foreground.
void paintStyledIconRim(
  ui.Canvas canvas,
  ui.Size size, {
  required ui.Color start,
  required ui.Color end,
  double angle = 135,
  double radius = 24.0,
  double glassLightIntensity = 0.65,
  required StudioStylePreset stylePreset,
}) {
  if (!stylePreset.usesPlate || stylePreset == StudioStylePreset.classic) {
    return;
  }

  final s = math.min(size.width, size.height);
  final rect = ui.Rect.fromLTWH(
    (size.width - s) * 0.5,
    (size.height - s) * 0.5,
    s,
    s,
  );
  final outerExp = outerSquircleExponent(radius);
  final clipPath = buildSquirclePath(rect, exponent: outerExp);
  final (gradStart, gradEnd) = _gradientEndpoints(rect, angle);

  canvas.save();
  canvas.clipPath(clipPath);

  switch (stylePreset) {
    case StudioStylePreset.liquidGlass:
      final lightFactor =
          (glassLightIntensity.clamp(0.0, 1.0) / 0.65).clamp(0.0, 1.55);
      // Bright light-facing white refraction rim + subtle tinted opposite rim.
      final inset = math.max(0.8, s * (2.2 / 512.0));
      final innerPath =
          buildSquirclePath(rect.deflate(inset), exponent: outerExp);
      final tintedOpposite =
          ui.Color.lerp(end, const ui.Color(0xFFFFFFFF), 0.55)!
              .withValues(alpha: (0.58 * (0.35 + 0.65 * lightFactor)).clamp(0.0, 1.0));
      final midTint = ui.Color.lerp(start, const ui.Color(0xFFFFFFFF), 0.50)!
          .withValues(alpha: (0.20 * lightFactor).clamp(0.0, 1.0));
      canvas.drawPath(
        innerPath,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, s * (3.8 / 512.0))
          ..shader = ui.Gradient.linear(
            gradStart,
            gradEnd,
            [
              const ui.Color(0xFFFFFFFF)
                  .withValues(alpha: (0.88 * lightFactor).clamp(0.12, 1.0)),
              const ui.Color(0xFFFFFFFF)
                  .withValues(alpha: (0.26 * lightFactor).clamp(0.0, 1.0)),
              midTint,
              tintedOpposite,
            ],
            const [0.0, 0.34, 0.68, 1.0],
          ),
      );
      // Outer subtle glass edge definition for legibility on both light and dark wallpapers.
      final outerPath = buildSquirclePath(
        rect.deflate(math.max(0.4, s * (0.7 / 512.0))),
        exponent: outerExp,
      );
      canvas.drawPath(
        outerPath,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(0.75, s * (1.4 / 512.0))
          ..shader = ui.Gradient.linear(
            gradStart,
            gradEnd,
            [
              const ui.Color(0xFFFFFFFF)
                  .withValues(alpha: (0.42 * lightFactor).clamp(0.08, 0.85)),
              const ui.Color(0xFFFFFFFF)
                  .withValues(alpha: (0.10 * lightFactor).clamp(0.0, 0.40)),
              const ui.Color(0x360C121C),
            ],
            const [0.0, 0.52, 1.0],
          ),
      );

    case StudioStylePreset.dark:
      // Crisp top inner highlight rgba(255,255,255,0.14) + dark bottom border bevel.
      final innerPath = buildSquirclePath(
        rect.deflate(math.max(0.7, s * (1.4 / 512.0))),
        exponent: outerExp,
      );
      canvas.drawPath(
        innerPath,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, s * (2.6 / 512.0))
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [
              ui.Color(0x26FFFFFF),
              ui.Color(0x10FFFFFF),
              ui.Color(0x66000000),
            ],
            const [0.0, 0.42, 1.0],
          ),
      );

    case StudioStylePreset.skeuo:
      // Crisp 1.5px-equivalent top specular edge + subtle inner bottom shadow.
      final topSpecularPath = buildSquirclePath(
        rect.deflate(math.max(0.75, s * (1.6 / 512.0))),
      );
      canvas.drawPath(
        topSpecularPath,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.1, s * (3.0 / 512.0))
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [
              ui.Color(0xB8FFFFFF),
              ui.Color(0x2EFFFFFF),
              ui.Color(0x00FFFFFF),
            ],
            const [0.0, 0.24, 0.48],
          ),
      );
      final bottomShadowPath = buildSquirclePath(
        rect.deflate(math.max(0.9, s * (2.0 / 512.0))),
      );
      canvas.drawPath(
        bottomShadowPath,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, s * (4.2 / 512.0))
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [
              ui.Color(0x00000000),
              ui.Color(0x00000000),
              ui.Color(0x52000000),
            ],
            const [0.0, 0.56, 1.0],
          ),
      );

    case StudioStylePreset.classic:
    case StudioStylePreset.original:
      break;
  }

  canvas.restore();
}

void _drawImageWithShadow(
  ui.Canvas canvas,
  ui.Image image,
  ui.Rect srcRect,
  ui.Rect dstRect, {
  required double canvasSize,
  required bool shadow,
  required StudioStylePreset stylePreset,
  required bool skipPlate,
  double cornerRadius = 0.0,
}) {
  void paintClipped(ui.Paint paint, ui.Rect targetRect) {
    if (cornerRadius > 0.0) {
      canvas.save();
      canvas.clipRRect(
        ui.RRect.fromRectAndRadius(
          targetRect,
          ui.Radius.circular(cornerRadius),
        ),
      );
      canvas.drawImageRect(image, srcRect, targetRect, paint);
      canvas.restore();
    } else {
      canvas.drawImageRect(image, srcRect, targetRect, paint);
    }
  }

  if (shadow) {
    if (stylePreset == StudioStylePreset.skeuo && !skipPlate) {
      // Tactile dual-layer contact shadow + ambient drop shadow.
      final contactOffsetY = canvasSize * 0.012;
      final contactSigma = math.max(1.0, canvasSize * 0.011);
      paintClipped(
        ui.Paint()
          ..filterQuality = ui.FilterQuality.high
          ..colorFilter = const ui.ColorFilter.mode(
            ui.Color(0x5C000000),
            ui.BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: contactSigma,
            sigmaY: contactSigma,
            tileMode: ui.TileMode.decal,
          ),
        dstRect.shift(ui.Offset(0, contactOffsetY)),
      );
      final ambientOffsetY = canvasSize * 0.030;
      final ambientSigma = math.max(1.5, canvasSize * 0.032);
      paintClipped(
        ui.Paint()
          ..filterQuality = ui.FilterQuality.high
          ..colorFilter = const ui.ColorFilter.mode(
            ui.Color(0x47000000),
            ui.BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: ambientSigma,
            sigmaY: ambientSigma,
            tileMode: ui.TileMode.decal,
          ),
        dstRect.shift(ui.Offset(0, ambientOffsetY)),
      );
    } else {
      final (offsetYFrac, sigmaFrac, shadowColor) = switch (
          skipPlate ? StudioStylePreset.original : stylePreset) {
        StudioStylePreset.liquidGlass => (
            0.025,
            0.028,
            const ui.Color(0x57000000),
          ),
        StudioStylePreset.dark => (
            0.020,
            0.024,
            const ui.Color(0x6B000000),
          ),
        StudioStylePreset.original => (
            0.024,
            0.028,
            const ui.Color(0x4D000000),
          ),
        StudioStylePreset.classic || StudioStylePreset.skeuo => (
            0.020,
            0.022,
            const ui.Color(0x47000000),
          ),
      };
      final sigma = math.max(1.0, canvasSize * sigmaFrac);
      paintClipped(
        ui.Paint()
          ..filterQuality = ui.FilterQuality.high
          ..colorFilter = ui.ColorFilter.mode(
            shadowColor,
            ui.BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: ui.TileMode.decal,
          ),
        dstRect.shift(ui.Offset(0, canvasSize * offsetYFrac)),
      );
    }
  }

  paintClipped(
    ui.Paint()
      ..isAntiAlias = true
      ..filterQuality = ui.FilterQuality.high,
    dstRect,
  );
}

/// Renders a complete icon onto [canvas] for any of the 5 [StudioStylePreset]
/// styles. Used directly by [renderStyledIconPng].
void paintStyledIconCanvas(
  ui.Canvas canvas,
  ui.Size size, {
  required ui.Image? foregroundImage,
  void Function(ui.Canvas canvas, ui.Size glyphSize, ui.Color ink)?
      paintFallbackGlyph,
  required ui.Color start,
  required ui.Color end,
  required double angle,
  double glassLightIntensity = 0.65,
  required double scale,
  required double radius,
  required bool fill,
  required bool shadow,
  required StudioStylePreset stylePreset,
  required bool skipPlate,
  bool maskFreeformToSquircle = false,
}) {
  final s = math.min(size.width, size.height);
  final fullRect = ui.Rect.fromLTWH(
    (size.width - s) * 0.5,
    (size.height - s) * 0.5,
    s,
    s,
  );
  final squircle = buildSquirclePath(
    fullRect,
    exponent: outerSquircleExponent(radius),
  );

  if (skipPlate) {
    // Original / anti-double-plate mode: pure foreground silhouette + soft shadow.
    if (maskFreeformToSquircle) {
      canvas.save();
      canvas.clipPath(squircle);
    }
    if (foregroundImage != null) {
      final iw = foregroundImage.width.toDouble();
      final ih = foregroundImage.height.toDouble();
      final fitFraction =
          maskFreeformToSquircle ? 1.0 : (shadow ? 0.88 : 0.96);
      final targetBox = s * fitFraction;
      final fitScale = targetBox / math.max(iw, ih);
      final dw = iw * fitScale;
      final dh = ih * fitScale;
      final liftY = (!maskFreeformToSquircle && shadow) ? -s * 0.012 : 0.0;
      final dstRect = ui.Rect.fromCenter(
        center: fullRect.center.translate(0, liftY),
        width: dw,
        height: dh,
      );
      _drawImageWithShadow(
        canvas,
        foregroundImage,
        ui.Rect.fromLTWH(0, 0, iw, ih),
        dstRect,
        canvasSize: s,
        shadow: shadow && !maskFreeformToSquircle,
        stylePreset: StudioStylePreset.original,
        skipPlate: true,
      );
    } else if (paintFallbackGlyph != null) {
      final glyphSide = s * 0.72;
      canvas.save();
      canvas.translate(
        fullRect.center.dx - glyphSide * 0.5,
        fullRect.center.dy - glyphSide * 0.5,
      );
      paintFallbackGlyph(
        canvas,
        ui.Size(glyphSide, glyphSide),
        glyphInkForStyle(stylePreset, start),
      );
      canvas.restore();
    }
    if (maskFreeformToSquircle) {
      canvas.restore();
    }
    return;
  }

  // Stylized plate mode: Classic / Liquid Glass / Dark / Skeuo.
  paintStyledIconPlate(
    canvas,
    size,
    start: start,
    end: end,
    angle: angle,
    radius: radius,
    glassLightIntensity: glassLightIntensity,
    stylePreset: stylePreset,
  );

  canvas.save();
  canvas.clipPath(squircle);

  final clampedScale = (scale / 100.0).clamp(0.5, 1.2);
  if (foregroundImage != null) {
    final iw = foregroundImage.width.toDouble();
    final ih = foregroundImage.height.toDouble();
    final ui.Rect srcRect;
    final ui.Rect dstRect;
    final double cornerRadius;

    if (fill) {
      final minSide = math.min(iw, ih);
      srcRect = ui.Rect.fromCenter(
        center: ui.Offset(iw * 0.5, ih * 0.5),
        width: minSide,
        height: minSide,
      );
      final side = s * clampedScale;
      dstRect = ui.Rect.fromCenter(
        center: fullRect.center,
        width: side,
        height: side,
      );
      cornerRadius = 0.0;
    } else {
      srcRect = ui.Rect.fromLTWH(0, 0, iw, ih);
      final target = s * clampedScale;
      final fitScale = target / math.max(iw, ih);
      final dw = iw * fitScale;
      final dh = ih * fitScale;
      dstRect = ui.Rect.fromCenter(
        center: fullRect.center,
        width: dw,
        height: dh,
      );
      cornerRadius = 0.0;
    }

    _drawImageWithShadow(
      canvas,
      foregroundImage,
      srcRect,
      dstRect,
      canvasSize: s,
      shadow: shadow,
      stylePreset: stylePreset,
      skipPlate: false,
      cornerRadius: cornerRadius,
    );
  } else if (paintFallbackGlyph != null) {
    final glyphSide = s * clampedScale * 0.70;
    final ink = glyphInkForStyle(stylePreset, start);
    if (shadow) {
      canvas.save();
      canvas.translate(
        fullRect.center.dx - glyphSide * 0.5,
        fullRect.center.dy - glyphSide * 0.5 + s * 0.020,
      );
      paintFallbackGlyph(
        canvas,
        ui.Size(glyphSide, glyphSide),
        const ui.Color(0x45000000),
      );
      canvas.restore();
    }
    canvas.save();
    canvas.translate(
      fullRect.center.dx - glyphSide * 0.5,
      fullRect.center.dy - glyphSide * 0.5,
    );
    paintFallbackGlyph(canvas, ui.Size(glyphSide, glyphSide), ink);
    canvas.restore();
  }

  canvas.restore();

  paintStyledIconRim(
    canvas,
    size,
    start: start,
    end: end,
    angle: angle,
    radius: radius,
    glassLightIntensity: glassLightIntensity,
    stylePreset: stylePreset,
  );
}

/// Pure-Dart unified 32-bit RGBA PNG renderer for all 5 [StudioStylePreset]
/// styles + optional [smartTrim] anti-double-plate / white-border stripping.
/// Produces identical output for both Studio live preview and PNG/ICO export.
Future<Uint8List> renderStyledIconPng({
  required Uint8List? source,
  void Function(ui.Canvas canvas, ui.Size glyphSize, ui.Color ink)?
      paintFallbackGlyph,
  required ui.Color start,
  required ui.Color end,
  double angle = 135,
  double glassLightIntensity = 0.65,
  double scale = 76,
  double radius = 24,
  bool fill = false,
  bool original = false,
  bool shadow = true,
  bool preservePlate = false,
  StudioStylePreset stylePreset = StudioStylePreset.classic,
  bool smartTrim = false,
  int outputSize = styledIconMasterSize,
}) async {
  final effectiveStyle =
      original ? StudioStylePreset.original : stylePreset;
  final side = outputSize.clamp(32, styledIconMasterSize);

  Uint8List? workingBytes = source;
  SmartTrimAnalysis? trimAnalysis;
  var skipPlate = !effectiveStyle.usesPlate;
  var maskFreeformToSquircle = false;

  if (workingBytes != null && workingBytes.isNotEmpty) {
    if (smartTrim) {
      final trimmed = await smartTrimImageBytes(workingBytes);
      workingBytes = trimmed.pngBytes;
      trimAnalysis = trimmed.analysis;
      if (effectiveStyle == StudioStylePreset.classic &&
          trimAnalysis.shouldSkipClassicPlate) {
        // Anti-double-plate: finished rounded/freeform transparent icons skip
        // the extra classic plate unless user explicitly selects another plate style.
        skipPlate = true;
      }
      if (effectiveStyle == StudioStylePreset.original &&
          !trimAnalysis.isTransparentFreeform &&
          !trimAnalysis.whiteBorderStripped) {
        maskFreeformToSquircle = false;
      }
    } else {
      if (effectiveStyle == StudioStylePreset.liquidGlass ||
          effectiveStyle == StudioStylePreset.dark) {
        final trimmed = await smartTrimImageBytes(
          workingBytes,
          stripWhiteBorder: false,
          safetyMarginRatio: 0.0,
        );
        workingBytes = trimmed.pngBytes;
      }
      if (preservePlate && effectiveStyle == StudioStylePreset.classic) {
        final shape = await classifyIcon(workingBytes);
        if (shape == IconShape.roundedPlate) {
          skipPlate = true;
          maskFreeformToSquircle = true;
        }
      } else if (effectiveStyle == StudioStylePreset.original) {
        final shape = await classifyIcon(workingBytes);
        maskFreeformToSquircle =
            shape == IconShape.squarePlate || shape == IconShape.roundedPlate;
      }
    }
  } else {
    // Fallback vector glyph always renders on a plate unless explicitly original.
    skipPlate = !effectiveStyle.usesPlate;
  }

  ui.Codec? codec;
  ui.Image? decoded;
  try {
    if (workingBytes != null && workingBytes.isNotEmpty) {
      codec = await ui.instantiateImageCodec(workingBytes);
      decoded = (await codec.getNextFrame()).image;
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    paintStyledIconCanvas(
      canvas,
      ui.Size(side.toDouble(), side.toDouble()),
      foregroundImage: decoded,
      paintFallbackGlyph: paintFallbackGlyph,
      start: start,
      end: end,
      angle: angle,
      glassLightIntensity: glassLightIntensity,
      scale: scale,
      radius: radius,
      fill: fill,
      shadow: shadow,
      stylePreset: effectiveStyle,
      skipPlate: skipPlate,
      maskFreeformToSquircle: maskFreeformToSquircle,
    );
    final picture = recorder.endRecording();
    try {
      final rendered = await picture.toImage(side, side);
      try {
        final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('无法生成图标 PNG');
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        rendered.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    decoded?.dispose();
    codec?.dispose();
  }
}

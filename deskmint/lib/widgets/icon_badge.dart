import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../services/icon_shape.dart';
import '../services/icon_smart_trim.dart' show smartTrimImageBytes;
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';

Future<Uint8List> renderIcon(
  ShortcutItem item, {
  required bool shadow,
  StudioStylePreset? stylePreset,
  bool? smartTrim,
}) async {
  final artwork = item.artworkBytes;
  final resolvedStyle = stylePreset ?? item.stylePreset;
  final resolvedSmartTrim = smartTrim ?? item.smartTrim;
  final original =
      item.useOriginalArtwork || resolvedStyle == StudioStylePreset.original;
  final glyph = item.glyph;
  final start = item.bgStart, end = item.bgEnd;
  final angle = item.angle, scale = item.scale, radius = item.radius;
  final fill = item.fill;
  final source = artwork ??
      (item.shortcutPath == null
          ? item.previewPng
          : (await item.studioArtwork)?.original);
  if (item.shortcutPath != null && (source == null || source.isEmpty)) {
    throw StateError('无法读取原始图标，请手动选择替换素材。');
  }
  return renderDesign(
    source: source,
    glyph: glyph,
    start: start,
    end: end,
    angle: angle,
    glassLightIntensity: item.glassLightIntensity,
    scale: scale,
    radius: radius,
    fill: fill,
    original: original,
    shadow: shadow,
    preservePlate: false,
    stylePreset: resolvedStyle,
    smartTrim: resolvedSmartTrim,
  );
}

Future<Uint8List> renderDesign({
  required Uint8List? source,
  required IconGlyph glyph,
  required Color start,
  required Color end,
  required double angle,
  double glassLightIntensity = 0.65,
  required double scale,
  required double radius,
  required bool fill,
  required bool original,
  required bool shadow,
  bool preservePlate = false,
  StudioStylePreset stylePreset = StudioStylePreset.classic,
  bool smartTrim = false,
}) async {
  if ((original || stylePreset == StudioStylePreset.classic) && !smartTrim) {
    await ShortcutLibrary.initialize();
    final keepPlate =
        preservePlate && await classifyIcon(source) == IconShape.roundedPlate;
    return renderIconDesign(
      design: IconDesign(
        source: source ?? await _renderGlyph(glyph, start),
        startRgb: start.toARGB32() & 0xffffff,
        endRgb: end.toARGB32() & 0xffffff,
        angle: angle,
        scale: scale,
        radius: radius,
        fill: fill,
        original: (original || keepPlate) && source != null,
        shadow: shadow,
      ),
    );
  }
  return renderStyledIconPng(
    source: source,
    paintFallbackGlyph: (canvas, size, ink) =>
        _GlyphPainter(glyph, ink).paint(canvas, size),
    start: start,
    end: end,
    angle: angle,
    glassLightIntensity: glassLightIntensity,
    scale: scale,
    radius: radius,
    fill: fill,
    original: original,
    shadow: (stylePreset == StudioStylePreset.liquidGlass ||
            stylePreset == StudioStylePreset.dark)
        ? false
        : shadow,
    preservePlate: preservePlate,
    stylePreset: stylePreset,
    smartTrim: smartTrim,
  );
}

Future<Uint8List> _renderGlyph(IconGlyph glyph, Color background) async {
  const size = Size(256, 256);
  final recorder = ui.PictureRecorder();
  final ink = background.computeLuminance() > 0.72
      ? const Color(0xFF18181B)
      : const Color(0xFFFFFFFF);
  _GlyphPainter(glyph, ink).paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(256, 256);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('无法生成图标');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

class ComposedIcon extends StatelessWidget {
  const ComposedIcon({
    super.key,
    required this.png,
    required this.size,
    required this.checkerboard,
  });

  final Uint8List png;
  final double size;
  final bool checkerboard;

  @override
  Widget build(BuildContext context) {
    final image = Image.memory(
      png,
      width: size,
      height: size,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
    );
    return checkerboard
        ? CustomPaint(painter: _Checkerboard(), child: image)
        : image;
  }
}

class IconBadge extends StatelessWidget {
  final ShortcutItem item;
  final double size;
  final bool checkerboard;
  final bool editing;
  final StudioStylePreset? stylePreset;
  final bool? smartTrim;
  final bool shadow;

  const IconBadge({
    super.key,
    required this.item,
    required this.size,
    this.checkerboard = false,
    this.editing = false,
    this.stylePreset,
    this.smartTrim,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final preview = item.artworkBytes ?? item.previewPng;
    final requestedStyle = stylePreset ?? item.stylePreset;
    final resolvedSmartTrim = smartTrim ?? item.smartTrim;
    final effectiveStyle =
        item.useOriginalArtwork ? StudioStylePreset.original : requestedStyle;

    // Already-applied custom icons read from disk into previewPng already
    // include the rendered style plate / Smart Trim result. Render raw
    // previewPng directly unless editing or previewing newly staged artwork,
    // so Library cards never double-wrap a custom icon in a second plate.
    if (!editing &&
        item.status == ShortcutStatus.custom &&
        item.artworkBytes == null &&
        item.previewPng != null &&
        item.previewPng!.isNotEmpty) {
      return _buildAppliedCustomBadge(
        context,
        png: item.previewPng!,
        size: size,
        checkerboard: checkerboard,
      );
    }

    if (resolvedSmartTrim && preview != null && preview.isNotEmpty) {
      return _SmartTrimmedIconBadge(
        item: item,
        sourceBytes: preview,
        size: size,
        checkerboard: checkerboard,
        effectiveStyle: effectiveStyle,
        shadow: shadow,
      );
    }

    return _buildBadgeContent(
      context,
      item: item,
      preview: preview,
      size: size,
      checkerboard: checkerboard,
      effectiveStyle: effectiveStyle,
      smartTrim: resolvedSmartTrim,
      skipPlateBySmartTrim: false,
      shadow: shadow,
    );
  }
}

class _SmartTrimmedIconBadge extends StatefulWidget {
  final ShortcutItem item;
  final Uint8List sourceBytes;
  final double size;
  final bool checkerboard;
  final StudioStylePreset effectiveStyle;
  final bool shadow;

  const _SmartTrimmedIconBadge({
    required this.item,
    required this.sourceBytes,
    required this.size,
    required this.checkerboard,
    required this.effectiveStyle,
    required this.shadow,
  });

  @override
  State<_SmartTrimmedIconBadge> createState() => _SmartTrimmedIconBadgeState();
}

class _SmartTrimmedIconBadgeState extends State<_SmartTrimmedIconBadge> {
  SmartTrimmedArtwork? _trimmed;
  Uint8List? _lastSource;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _SmartTrimmedIconBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sourceBytes, widget.sourceBytes)) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final source = widget.sourceBytes;
    _lastSource = source;
    final seq = ++_seq;
    try {
      final result = await smartTrimImageBytes(source);
      if (!mounted || seq != _seq || !identical(_lastSource, source)) return;
      setState(() => _trimmed = result);
    } catch (_) {
      // Keep raw preview fallback if decoding fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _trimmed;
    final skipPlateBySmartTrim =
        widget.effectiveStyle == StudioStylePreset.classic &&
            trimmed != null &&
            trimmed.analysis.shouldSkipClassicPlate;
    return _buildBadgeContent(
      context,
      item: widget.item,
      preview: trimmed?.pngBytes ?? widget.sourceBytes,
      size: widget.size,
      checkerboard: widget.checkerboard,
      effectiveStyle: widget.effectiveStyle,
      smartTrim: true,
      skipPlateBySmartTrim: skipPlateBySmartTrim,
      shadow: widget.shadow,
    );
  }
}

Widget _buildAppliedCustomBadge(
  BuildContext context, {
  required Uint8List png,
  required double size,
  required bool checkerboard,
}) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  final cachePx = math.max(16, (size * dpr).ceil());
  final img = Image.memory(
    png,
    width: size,
    height: size,
    fit: BoxFit.contain,
    cacheWidth: cachePx,
    gaplessPlayback: true,
    filterQuality: FilterQuality.high,
  );
  return checkerboard ? CustomPaint(painter: _Checkerboard(), child: img) : img;
}

Widget _buildShadowedImage({
  required Uint8List bytes,
  required double width,
  required double height,
  required BoxFit fit,
  required int cacheWidth,
  required double canvasSize,
  required double cornerRadius,
  required double offsetYFrac,
  required double sigmaFrac,
  required Color shadowColor,
  required Widget foreground,
}) {
  final sigma = math.max(0.8, canvasSize * sigmaFrac);
  Widget shadowImg = Image.memory(
    bytes,
    width: width,
    height: height,
    fit: fit,
    cacheWidth: cacheWidth,
    gaplessPlayback: true,
    filterQuality: FilterQuality.high,
    color: shadowColor,
    colorBlendMode: BlendMode.srcIn,
    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
  );
  if (cornerRadius > 0) {
    shadowImg = ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: shadowImg,
    );
  }
  return Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: [
      Transform.translate(
        offset: Offset(0, canvasSize * offsetYFrac),
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: ui.TileMode.decal,
          ),
          child: shadowImg,
        ),
      ),
      foreground,
    ],
  );
}

Widget _buildBadgeContent(
  BuildContext context, {
  required ShortcutItem item,
  required Uint8List? preview,
  required double size,
  required bool checkerboard,
  required StudioStylePreset effectiveStyle,
  required bool smartTrim,
  required bool skipPlateBySmartTrim,
  required bool shadow,
}) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  final cachePx = math.max(16, (size * dpr).ceil());

  if ((!effectiveStyle.usesPlate || skipPlateBySmartTrim) && preview != null) {
    final raw = Image.memory(
      preview,
      width: size,
      height: size,
      fit: BoxFit.contain,
      cacheWidth: cachePx,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
    );
    Widget shaped = smartTrim
        ? raw
        : ClipPath(
            clipper: const _SquircleClipper(),
            child: raw,
          );
    if (shadow && smartTrim) {
      shaped = SizedBox(
        width: size,
        height: size,
        child: _buildShadowedImage(
          bytes: preview,
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: cachePx,
          canvasSize: size,
          cornerRadius: 0.0,
          offsetYFrac: 0.024,
          sigmaFrac: 0.028,
          shadowColor: const Color(0x4D000000),
          foreground: shaped,
        ),
      );
    }
    return checkerboard
        ? CustomPaint(painter: _Checkerboard(), child: shaped)
        : shaped;
  }

  final fgInk = glyphInkForStyle(effectiveStyle, item.bgStart);
  final clampedScale = (item.scale / 100.0).clamp(0.5, 1.2);
  final innerSide = item.fill
      ? size * clampedScale
      : size * clampedScale * (preview != null ? 1.0 : 0.70);
  final innerCorner =
      item.fill ? 0.0 : (item.radius / 100.0).clamp(0.0, 0.5) * innerSide;

  Widget foreground = preview != null
      ? Image.memory(
          preview,
          width: innerSide,
          height: innerSide,
          fit: item.fill ? BoxFit.cover : BoxFit.contain,
          cacheWidth: cachePx,
          gaplessPlayback: true,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => CustomPaint(
            painter: _GlyphPainter(item.glyph, fgInk, shadow: shadow),
          ),
        )
      : CustomPaint(painter: _GlyphPainter(item.glyph, fgInk, shadow: shadow));

  if (innerCorner > 0 && preview != null) {
    foreground = ClipRRect(
      borderRadius: BorderRadius.circular(innerCorner),
      child: foreground,
    );
  }

  if (shadow && preview != null) {
    final (offsetYFrac, sigmaFrac, shadowColor) = switch (effectiveStyle) {
      StudioStylePreset.liquidGlass => (0.025, 0.028, const Color(0x57000000)),
      StudioStylePreset.dark => (0.020, 0.024, const Color(0x6B000000)),
      StudioStylePreset.skeuo => (0.026, 0.028, const Color(0x5C000000)),
      StudioStylePreset.classic ||
      StudioStylePreset.original =>
        (0.020, 0.022, const Color(0x47000000)),
    };
    foreground = _buildShadowedImage(
      bytes: preview,
      width: innerSide,
      height: innerSide,
      fit: item.fill ? BoxFit.cover : BoxFit.contain,
      cacheWidth: cachePx,
      canvasSize: size,
      cornerRadius: innerCorner,
      offsetYFrac: offsetYFrac,
      sigmaFrac: sigmaFrac,
      shadowColor: shadowColor,
      foreground: foreground,
    );
  }

  final badge = SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _StyledPlatePainter(
        start: item.bgStart,
        end: item.bgEnd,
        angle: item.angle,
        radius: item.radius,
        glassLightIntensity: item.glassLightIntensity,
        stylePreset: effectiveStyle,
      ),
      foregroundPainter: _StyledRimPainter(
        start: item.bgStart,
        end: item.bgEnd,
        angle: item.angle,
        radius: item.radius,
        glassLightIntensity: item.glassLightIntensity,
        stylePreset: effectiveStyle,
      ),
      child: ClipPath(
        clipper: _SquircleClipper(radius: item.radius),
        child: Center(
          child: SizedBox(
            width: innerSide,
            height: innerSide,
            child: foreground,
          ),
        ),
      ),
    ),
  );

  if (!checkerboard) return badge;
  return CustomPaint(painter: _Checkerboard(), child: badge);
}

class _SquircleClipper extends CustomClipper<ui.Path> {
  final double radius;
  const _SquircleClipper({this.radius = 24.0});

  @override
  ui.Path getClip(Size size) => buildSquirclePath(
        Offset.zero & size,
        exponent: outerSquircleExponent(radius),
      );

  @override
  bool shouldReclip(covariant _SquircleClipper oldClipper) =>
      oldClipper.radius != radius;
}

class _StyledPlatePainter extends CustomPainter {
  final Color start;
  final Color end;
  final double angle;
  final double radius;
  final double glassLightIntensity;
  final StudioStylePreset stylePreset;

  const _StyledPlatePainter({
    required this.start,
    required this.end,
    required this.angle,
    this.radius = 24.0,
    this.glassLightIntensity = 0.65,
    required this.stylePreset,
  });

  @override
  void paint(Canvas canvas, Size size) {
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
  }

  @override
  bool shouldRepaint(covariant _StyledPlatePainter oldDelegate) =>
      oldDelegate.start != start ||
      oldDelegate.end != end ||
      oldDelegate.angle != angle ||
      oldDelegate.radius != radius ||
      oldDelegate.glassLightIntensity != glassLightIntensity ||
      oldDelegate.stylePreset != stylePreset;
}

class _StyledRimPainter extends CustomPainter {
  final Color start;
  final Color end;
  final double angle;
  final double radius;
  final double glassLightIntensity;
  final StudioStylePreset stylePreset;

  const _StyledRimPainter({
    required this.start,
    required this.end,
    required this.angle,
    this.radius = 24.0,
    this.glassLightIntensity = 0.65,
    required this.stylePreset,
  });

  @override
  void paint(Canvas canvas, Size size) {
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

  @override
  bool shouldRepaint(covariant _StyledRimPainter oldDelegate) =>
      oldDelegate.start != start ||
      oldDelegate.end != end ||
      oldDelegate.angle != angle ||
      oldDelegate.radius != radius ||
      oldDelegate.glassLightIntensity != glassLightIntensity ||
      oldDelegate.stylePreset != stylePreset;
}

class _Checkerboard extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final tile = size.width / 8;
    final paint = Paint();
    for (var row = 0; row < 8; row++) {
      for (var column = 0; column < 8; column++) {
        paint.color = (row + column).isEven
            ? const Color(0xFF999999)
            : const Color(0xFFCCCCCC);
        canvas.drawRect(
          Rect.fromLTWH(column * tile, row * tile, tile, tile),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Checkerboard oldDelegate) => false;
}

class _GlyphPainter extends CustomPainter {
  final IconGlyph glyph;
  final Color color;
  final bool shadow;

  _GlyphPainter(this.glyph, this.color, {this.shadow = false});

  Paint _strokePaint(Size size, Color paintColor) => Paint()
    ..color = paintColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = (size.width * 0.11).clamp(1.4, 28.0)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    if (shadow) {
      canvas.save();
      canvas.translate(0, size.height * 0.03);
      _drawGlyph(canvas, size, _strokePaint(size, const Color(0x45000000)));
      canvas.restore();
    }
    _drawGlyph(canvas, size, _strokePaint(size, color));
  }

  void _drawGlyph(Canvas canvas, Size size, Paint p) {
    final w = size.width;
    final h = size.height;

    switch (glyph) {
      case IconGlyph.code:
        final left = Path()
          ..moveTo(w * 0.36, h * 0.22)
          ..lineTo(w * 0.10, h * 0.50)
          ..lineTo(w * 0.36, h * 0.78);
        final right = Path()
          ..moveTo(w * 0.64, h * 0.22)
          ..lineTo(w * 0.90, h * 0.50)
          ..lineTo(w * 0.64, h * 0.78);
        canvas.drawPath(left, p);
        canvas.drawPath(right, p);
        break;
      case IconGlyph.music:
        canvas.drawLine(
            Offset(w * 0.35, h * 0.74), Offset(w * 0.35, h * 0.20), p);
        canvas.drawLine(
            Offset(w * 0.80, h * 0.66), Offset(w * 0.80, h * 0.12), p);
        canvas.drawLine(
            Offset(w * 0.35, h * 0.20), Offset(w * 0.80, h * 0.12), p);
        canvas.drawCircle(Offset(w * 0.24, h * 0.76), w * 0.12, p);
        canvas.drawCircle(Offset(w * 0.69, h * 0.68), w * 0.12, p);
        break;
      case IconGlyph.terminal:
        final chevron = Path()
          ..moveTo(w * 0.15, h * 0.26)
          ..lineTo(w * 0.44, h * 0.52)
          ..lineTo(w * 0.15, h * 0.78);
        canvas.drawPath(chevron, p);
        canvas.drawLine(
            Offset(w * 0.52, h * 0.78), Offset(w * 0.88, h * 0.78), p);
        break;
      case IconGlyph.doc:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.10, w * 0.64, h * 0.80),
            Radius.circular(w * 0.10),
          ),
          p,
        );
        canvas.drawLine(
            Offset(w * 0.34, h * 0.42), Offset(w * 0.66, h * 0.42), p);
        canvas.drawLine(
            Offset(w * 0.34, h * 0.62), Offset(w * 0.58, h * 0.62), p);
        break;
      case IconGlyph.bolt:
        final bolt = Path()
          ..moveTo(w * 0.58, h * 0.08)
          ..lineTo(w * 0.18, h * 0.56)
          ..lineTo(w * 0.50, h * 0.56)
          ..lineTo(w * 0.42, h * 0.92)
          ..lineTo(w * 0.82, h * 0.44)
          ..lineTo(w * 0.50, h * 0.44)
          ..close();
        canvas.drawPath(bolt, p);
        break;
      case IconGlyph.shield:
        final shield = Path()
          ..moveTo(w * 0.50, h * 0.10)
          ..lineTo(w * 0.84, h * 0.24)
          ..lineTo(w * 0.84, h * 0.52)
          ..quadraticBezierTo(w * 0.84, h * 0.80, w * 0.50, h * 0.92)
          ..quadraticBezierTo(w * 0.16, h * 0.80, w * 0.16, h * 0.52)
          ..lineTo(w * 0.16, h * 0.24)
          ..close();
        canvas.drawPath(shield, p);
        break;
      case IconGlyph.spark:
        final star = Path()
          ..moveTo(w * 0.50, h * 0.08)
          ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.92, h * 0.50)
          ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.50, h * 0.92)
          ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.08, h * 0.50)
          ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.50, h * 0.08);
        canvas.drawPath(star, p);
        break;
      case IconGlyph.camera:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.10, h * 0.26, w * 0.80, h * 0.56),
            Radius.circular(w * 0.12),
          ),
          p,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.54), w * 0.16, p);
        break;
      case IconGlyph.folder:
        final f = Path()
          ..moveTo(w * 0.10, h * 0.24)
          ..lineTo(w * 0.40, h * 0.24)
          ..lineTo(w * 0.50, h * 0.36)
          ..lineTo(w * 0.90, h * 0.36)
          ..lineTo(w * 0.90, h * 0.80)
          ..lineTo(w * 0.10, h * 0.80)
          ..close();
        canvas.drawPath(f, p);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.shadow != shadow;
}

import 'package:flutter/widgets.dart';

import 'lucide_icons.g.dart';

export 'lucide_icons.g.dart' show LucideIconId, lucideCodePointFor;

/// Unified Lucide 0.468.0 (ISC) renderer using the bundled Lucide font glyph
/// pipeline for Skia/DirectWrite gamma-corrected outlines, plus optional
/// dual-tone vector fill tint on active navigation tabs.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    required this.color,
    this.size = 18,
    this.strokeWidth = 1.9,
    this.tintAlpha = 0,
  });

  final LucideIconId icon;
  final Color color;
  final double size;
  final double strokeWidth;
  final double tintAlpha;

  @override
  Widget build(BuildContext context) {
    final glyph = Text.rich(
      TextSpan(
        text: String.fromCharCode(lucideCodePointFor(icon)),
        style: TextStyle(
          inherit: false,
          fontFamily: 'Lucide',
          fontSize: size,
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    );

    final tint = tintAlpha > 0 ? lucideVectorFor(icon).tint : null;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: tint == null
              ? glyph
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(size),
                      painter: _AppIconTintPainter(
                        tint: tint,
                        color: color,
                        tintAlpha: tintAlpha,
                      ),
                    ),
                    glyph,
                  ],
                ),
        ),
      ),
    );
  }
}

class _AppIconTintPainter extends CustomPainter {
  const _AppIconTintPainter({
    required this.tint,
    required this.color,
    required this.tintAlpha,
  });

  final Path tint;
  final Color color;
  final double tintAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final tintPaint = Paint()
      ..color = color.withValues(alpha: color.a * tintAlpha)
      ..style = PaintingStyle.fill;
    canvas.drawPath(tint, tintPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AppIconTintPainter oldDelegate) =>
      oldDelegate.tint != tint ||
      oldDelegate.color != color ||
      oldDelegate.tintAlpha != tintAlpha;
}

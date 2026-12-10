import 'package:flutter/widgets.dart';

import '../theme/ypm_theme.dart';
import 'material_panel.dart';

enum ThemePreviewKind {
  modeSystem,
  modeLight,
  modeDark,
  pureBlackStandard,
  pureBlackTrue,
  barFloating,
  barDocked,
  animSlide,
  animFade,
  glassNone,
  glassStandard,
  glassUltra,
}

class ThemeHeroPreview extends StatelessWidget {
  const ThemeHeroPreview({
    super.key,
    required this.theme,
    required this.rounded,
    required this.liquidGlass,
  });

  final YpmTheme theme;
  final bool rounded;
  final LiquidGlassLevel liquidGlass;

  @override
  Widget build(BuildContext context) {
    return MaterialPanel(
      shape: theme.groupedCardShape(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Center(
        child: SizedBox(
          width: 216,
          height: 186,
          child: CustomPaint(
            painter: _HeroPreviewPainter(
              theme: theme,
              rounded: rounded,
              liquidGlass: liquidGlass,
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroPreviewPainter extends CustomPainter {
  const _HeroPreviewPainter({
    required this.theme,
    required this.rounded,
    required this.liquidGlass,
  });

  final YpmTheme theme;
  final bool rounded;
  final LiquidGlassLevel liquidGlass;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Offset.zero & size;
    final outerRRect = RRect.fromRectAndRadius(outer, const Radius.circular(20));

    // Device / app frame background
    canvas.save();
    canvas.clipRRect(outerRRect);
    canvas.drawRect(outer, Paint()..color = theme.ground);

    final accent = theme.accentColor;
    final cardColor = theme.surface;
    final raisedColor = theme.raised;
    final dark = theme.dark;

    // Top mini header: title bar + grouped pill [o o] + single circle [o]
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(16, 14, 52, 8), const Radius.circular(4)),
      Paint()..color = theme.ink.withValues(alpha: 0.78),
    );
    final pillW = 24.0;
    final singleX = size.width - 18.0;
    final groupLeft = singleX - 5.5 - 4.0 - pillW;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(groupLeft, 12.5, pillW, 11), const Radius.circular(5.5)),
      Paint()..color = raisedColor,
    );
    canvas.drawCircle(
      Offset(groupLeft + 6.5, 18),
      2.0,
      Paint()..color = theme.muted.withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(groupLeft + 17.5, 18),
      2.0,
      Paint()..color = theme.muted.withValues(alpha: 0.75),
    );
    canvas.drawCircle(
      Offset(singleX, 18),
      5.5,
      Paint()..color = raisedColor,
    );
    canvas.drawCircle(
      Offset(singleX, 18),
      2.0,
      Paint()..color = theme.muted.withValues(alpha: 0.75),
    );

    // Featured top card with curved accent highlight & action circle
    final heroCard = RRect.fromRectAndRadius(
      Rect.fromLTWH(14, 32, size.width - 28, 60),
      const Radius.circular(14),
    );
    canvas.drawRRect(heroCard, Paint()..color = cardColor);
    canvas.save();
    canvas.clipRRect(heroCard);
    canvas.drawCircle(
      Offset(size.width - 24, 62),
      44,
      Paint()..color = accent.withValues(alpha: dark ? 0.16 : 0.12),
    );
    canvas.restore();

    // Mini app icon inside hero card
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(24, 44, 24, 24), const Radius.circular(7)),
      Paint()..color = raisedColor,
    );
    canvas.drawCircle(
      const Offset(36, 56),
      6,
      Paint()..color = accent.withValues(alpha: 0.85),
    );
    // Hero title + subtitle bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(56, 47, 62, 6), const Radius.circular(3)),
      Paint()..color = theme.ink.withValues(alpha: 0.78),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(56, 58, 38, 4), const Radius.circular(2)),
      Paint()..color = theme.faint.withValues(alpha: 0.65),
    );
    // Accent round button on right
    canvas.drawCircle(
      Offset(size.width - 34, 62),
      12,
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width - 34, 62), width: 8, height: 8),
        const Radius.circular(2),
      ),
      Paint()..color = theme.accentInk,
    );

    // 2x2 colorful shortcut grid extending behind the bottom bar so glass
    // refraction/transparency is immediately clear
    final tileColors = [
      accent,
      const Color(0xFF8B5CF6),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
    ];
    final tileW = (size.width - 36) / 2;
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 2; col++) {
        final idx = row * 2 + col;
        final x = 14 + col * (tileW + 8);
        final y = 100 + row * 40.0;
        final tileR = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, tileW, 34),
          const Radius.circular(11),
        );
        canvas.drawRRect(tileR, Paint()..color = cardColor);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 8, y + 8, 18, 18), const Radius.circular(5.5)),
          Paint()..color = tileColors[idx].withValues(alpha: 0.9),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 31, y + 12, 34, 4.5), const Radius.circular(2)),
          Paint()..color = theme.ink.withValues(alpha: 0.72),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 31, y + 20, 22, 3), const Radius.circular(1.5)),
          Paint()..color = theme.faint.withValues(alpha: 0.55),
        );
      }
    }

    // Bottom navigation bar preview (floating vs docked x none/standard/ultra)
    final barRect = rounded
        ? Rect.fromLTWH(20, size.height - 34, size.width - 40, 26)
        : Rect.fromLTWH(0, size.height - 28, size.width, 28);
    final barRRect = rounded
        ? RRect.fromRectAndRadius(barRect, const Radius.circular(13))
        : RRect.fromRectAndRadius(barRect, Radius.zero);

    if (rounded && liquidGlass != LiquidGlassLevel.none) {
      canvas.drawRRect(
        barRRect.shift(const Offset(0, 2)),
        Paint()
          ..color = Color(dark ? 0x55000000 : 0x22000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }

    final barBg = switch (liquidGlass) {
      LiquidGlassLevel.none => (dark ? raisedColor : theme.sidebarBg),
      LiquidGlassLevel.standard => (dark ? cardColor : const Color(0xFFFFFFFF))
          .withValues(alpha: 0.74),
      LiquidGlassLevel.ultra => (dark
              ? const Color(0xFF1A1D24)
              : const Color(0xFFF8FAFC))
          .withValues(alpha: 0.48),
    };
    canvas.drawRRect(barRRect, Paint()..color = barBg);

    if (liquidGlass != LiquidGlassLevel.none) {
      canvas.save();
      canvas.clipRRect(barRRect);
      final topSheen = Rect.fromLTWH(
          barRect.left, barRect.top, barRect.width, barRect.height * 0.45);
      canvas.drawRect(
        topSheen,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFFFFFFFF).withValues(
                  alpha: liquidGlass == LiquidGlassLevel.ultra
                      ? (dark ? 0.24 : 0.65)
                      : (dark ? 0.10 : 0.35)),
              const Color(0x00FFFFFF),
            ],
          ).createShader(topSheen),
      );
      canvas.restore();
    }

    // Bar border / Fresnel specular rim
    if (rounded) {
      canvas.drawRRect(
        barRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = liquidGlass == LiquidGlassLevel.ultra ? 1.15 : 0.9
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: liquidGlass == LiquidGlassLevel.ultra
                ? [
                    const Color(0xFFFFFFFF)
                        .withValues(alpha: dark ? 0.45 : 0.88),
                    const Color(0xFFFFFFFF)
                        .withValues(alpha: dark ? 0.12 : 0.35),
                    const Color(0xFFFFFFFF)
                        .withValues(alpha: dark ? 0.28 : 0.65),
                  ]
                : [theme.lineStrong, theme.line, theme.lineStrong],
          ).createShader(barRect),
      );
    } else {
      canvas.drawLine(
        Offset(0, barRect.top + 0.5),
        Offset(size.width, barRect.top + 0.5),
        Paint()
          ..strokeWidth = 1.0
          ..color = liquidGlass == LiquidGlassLevel.ultra
              ? const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.32 : 0.72)
              : theme.lineStrong,
      );
    }

    // 4 nav items inside bar (first selected with liquid lens pill)
    final itemW = barRect.width / 4;
    final lensRect = Rect.fromLTWH(
        barRect.left + 3, barRect.top + 3, itemW - 4, barRect.height - 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(lensRect, Radius.circular(lensRect.height / 2)),
      Paint()
        ..color = liquidGlass == LiquidGlassLevel.ultra
            ? accent.withValues(alpha: 0.22)
            : theme.ink.withValues(alpha: 0.10),
    );
    for (var i = 0; i < 4; i++) {
      final cx = barRect.left + (i + 0.5) * itemW;
      final cy = barRect.center.dy;
      canvas.drawCircle(
        Offset(cx, cy),
        4.2,
        Paint()..color = i == 0 ? accent : theme.faint,
      );
    }

    canvas.restore();

    // Subtle bezel border around mini window
    canvas.drawRRect(
      outerRRect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = theme.lineStrong,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroPreviewPainter oldDelegate) =>
      oldDelegate.theme.palette != theme.palette ||
      oldDelegate.theme.accent != theme.accent ||
      oldDelegate.theme.accentStyle != theme.accentStyle ||
      oldDelegate.theme.pureBlack != theme.pureBlack ||
      oldDelegate.rounded != rounded ||
      oldDelegate.liquidGlass != liquidGlass;
}

class ThemeOptionPreview extends StatelessWidget {
  const ThemeOptionPreview({
    super.key,
    required this.kind,
    required this.theme,
  });

  final ThemePreviewKind kind;
  final YpmTheme theme;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 50,
      height: 32,
      child: CustomPaint(
        painter: _OptionPreviewPainter(kind: kind, theme: theme),
      ),
    );
  }
}

class _OptionPreviewPainter extends CustomPainter {
  const _OptionPreviewPainter({required this.kind, required this.theme});

  final ThemePreviewKind kind;
  final YpmTheme theme;

  void _drawMiniCards(
    Canvas canvas,
    Size size, {
    required Color bg,
    required Color card,
    required Color accent,
    required Color ink,
  }) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    // Two mini metric bars + pill + cards
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(5, 5, 18, 8), const Radius.circular(2.5)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(27, 5, 18, 8), const Radius.circular(2.5)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(5, 15.5, 40, 6), const Radius.circular(3)),
      Paint()..color = card,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(7, 17, 14, 3), const Radius.circular(1.5)),
      Paint()..color = accent,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(25, 17, 12, 3), const Radius.circular(1.5)),
      Paint()..color = ink.withValues(alpha: 0.35),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = RRect.fromRectAndRadius(rect, const Radius.circular(7));
    final accent = theme.accentColor;
    final dark = theme.dark;

    canvas.save();
    canvas.clipRRect(outer);

    switch (kind) {
      case ThemePreviewKind.modeSystem:
        // Top-left light triangle, bottom-right dark triangle
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFF141518),
          card: const Color(0xFF282A30),
          accent: accent,
          ink: const Color(0xFFF2F2FA),
        );
        canvas.save();
        final lightTri = Path()
          ..moveTo(0, 0)
          ..lineTo(size.width * 0.72, 0)
          ..lineTo(size.width * 0.28, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.clipPath(lightTri);
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFFF4F7FB),
          card: const Color(0xFFFFFFFF),
          accent: const Color(0xFF2563EB),
          ink: const Color(0xFF111114),
        );
        canvas.restore();
      case ThemePreviewKind.modeLight:
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFFF4F7FB),
          card: const Color(0xFFFFFFFF),
          accent: accent,
          ink: const Color(0xFF111114),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(5, 24, 40, 4), const Radius.circular(2)),
          Paint()..color = const Color(0xFFE2E8F0),
        );
      case ThemePreviewKind.modeDark:
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFF16171A),
          card: const Color(0xFF28292E),
          accent: accent,
          ink: const Color(0xFFF2F2FA),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(5, 24, 40, 4), const Radius.circular(2)),
          Paint()..color = const Color(0xFF33343B),
        );
      case ThemePreviewKind.pureBlackStandard:
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFF1E1F24),
          card: const Color(0xFF31333B),
          accent: accent,
          ink: const Color(0xFFF2F2FA),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(5, 24, 40, 4), const Radius.circular(2)),
          Paint()..color = const Color(0xFF3A3C45),
        );
      case ThemePreviewKind.pureBlackTrue:
        _drawMiniCards(
          canvas,
          size,
          bg: const Color(0xFF000000),
          card: const Color(0xFF17171B),
          accent: accent,
          ink: const Color(0xFFF2F2FA),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(5, 24, 40, 4), const Radius.circular(2)),
          Paint()..color = const Color(0xFF1E1E24),
        );
      case ThemePreviewKind.barFloating:
        _drawMiniCards(
          canvas,
          size,
          bg: dark ? const Color(0xFF18191D) : const Color(0xFFEFF3F8),
          card: dark ? const Color(0xFF282A30) : const Color(0xFFFFFFFF),
          accent: accent,
          ink: theme.ink,
        );
        final pill = RRect.fromRectAndRadius(
          const Rect.fromLTWH(7, 21.5, 36, 7.5),
          const Radius.circular(3.75),
        );
        canvas.drawRRect(
          pill,
          Paint()
            ..color =
                dark ? const Color(0xFF363842) : const Color(0xFFFFFFFF),
        );
        canvas.drawRRect(
          pill,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7
            ..color =
                const Color(0xFFFFFFFF).withValues(alpha: dark ? 0.25 : 0.8),
        );
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(
            Offset(13 + i * 8.0, 25.25),
            1.6,
            Paint()..color = i == 0 ? accent : theme.faint,
          );
        }
      case ThemePreviewKind.barDocked:
        _drawMiniCards(
          canvas,
          size,
          bg: dark ? const Color(0xFF18191D) : const Color(0xFFEFF3F8),
          card: dark ? const Color(0xFF282A30) : const Color(0xFFFFFFFF),
          accent: accent,
          ink: theme.ink,
        );
        canvas.drawRect(
          const Rect.fromLTWH(0, 23, 50, 9),
          Paint()
            ..color =
                dark ? const Color(0xFF2A2C34) : const Color(0xFFFFFFFF),
        );
        canvas.drawLine(
          const Offset(0, 23),
          const Offset(50, 23),
          Paint()
            ..strokeWidth = 0.75
            ..color = theme.lineStrong,
        );
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(
            Offset(10 + i * 10.0, 27.5),
            1.6,
            Paint()..color = i == 0 ? accent : theme.faint,
          );
        }
      case ThemePreviewKind.animSlide:
        canvas.drawRect(
          rect,
          Paint()
            ..color = dark ? const Color(0xFF17181C) : const Color(0xFFEEF2F7),
        );
        // Outgoing left card + incoming sliding right card
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(3, 5, 19, 22), const Radius.circular(4)),
          Paint()
            ..color = (dark ? const Color(0xFF262830) : const Color(0xFFDDE4EE))
                .withValues(alpha: 0.75),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(25, 5, 22, 22), const Radius.circular(4)),
          Paint()
            ..color = dark ? const Color(0xFF323540) : const Color(0xFFFFFFFF),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(28, 9, 14, 4), const Radius.circular(2)),
          Paint()..color = accent,
        );
      case ThemePreviewKind.animFade:
        canvas.drawRect(
          rect,
          Paint()
            ..color = dark ? const Color(0xFF17181C) : const Color(0xFFEEF2F7),
        );
        // Layered overlapping translucent ghost + foreground card
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(7, 4, 28, 17), const Radius.circular(4)),
          Paint()
            ..color = (dark ? const Color(0xFF30333D) : const Color(0xFFCBD5E1))
                .withValues(alpha: 0.55),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(13, 9, 30, 19), const Radius.circular(4)),
          Paint()
            ..color = (dark ? const Color(0xFF282A32) : const Color(0xFFFFFFFF))
                .withValues(alpha: 0.88),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(17, 13, 18, 4), const Radius.circular(2)),
          Paint()..color = accent,
        );
      case ThemePreviewKind.glassNone:
      case ThemePreviewKind.glassStandard:
      case ThemePreviewKind.glassUltra:
        canvas.drawRect(
          rect,
          Paint()
            ..color = dark ? const Color(0xFF16171B) : const Color(0xFFEDF2F8),
        );
        // Colorful background strips that bleed behind bottom pill
        final stripColors = [
          accent,
          const Color(0xFF8B5CF6),
          const Color(0xFF10B981),
        ];
        for (var i = 0; i < 3; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(5 + i * 14.0, 5, 11.5, 22),
              const Radius.circular(3.5),
            ),
            Paint()
              ..color = stripColors[i].withValues(
                  alpha: kind == ThemePreviewKind.glassUltra ? 0.92 : 0.72),
          );
        }
        final pillRect = const Rect.fromLTWH(5, 18, 40, 10);
        final pillRRect =
            RRect.fromRectAndRadius(pillRect, const Radius.circular(5));
        final pillColor = switch (kind) {
          ThemePreviewKind.glassNone =>
            dark ? const Color(0xFF2C2E35) : const Color(0xFFFDFEFF),
          ThemePreviewKind.glassStandard =>
            (dark ? const Color(0xFF262830) : const Color(0xFFFFFFFF))
                .withValues(alpha: 0.74),
          ThemePreviewKind.glassUltra =>
            (dark ? const Color(0xFF1D2028) : const Color(0xFFFFFFFF))
                .withValues(alpha: 0.42),
          _ => const Color(0xFF2C2E35),
        };
        canvas.drawRRect(pillRRect, Paint()..color = pillColor);
        if (kind == ThemePreviewKind.glassUltra) {
          // Refractive inner accent lens + bright top-left specular rim
          canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(7, 20, 14, 6), const Radius.circular(3)),
            Paint()..color = accent.withValues(alpha: 0.35),
          );
          canvas.drawRRect(
            pillRRect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0
              ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFFFFFFFF).withValues(alpha: 0.85),
                  const Color(0xFFFFFFFF).withValues(alpha: 0.15),
                  const Color(0xFFFFFFFF).withValues(alpha: 0.55),
                ],
              ).createShader(pillRect),
          );
        } else if (kind == ThemePreviewKind.glassStandard) {
          canvas.drawRRect(
            pillRRect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.7
              ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.25),
          );
        }
    }

    canvas.restore();

    // Subtle crisp frame outline
    canvas.drawRRect(
      outer.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..color = theme.lineStrong,
    );
  }

  @override
  bool shouldRepaint(covariant _OptionPreviewPainter oldDelegate) =>
      oldDelegate.kind != kind ||
      oldDelegate.theme.palette != theme.palette ||
      oldDelegate.theme.accent != theme.accent ||
      oldDelegate.theme.accentStyle != theme.accentStyle ||
      oldDelegate.theme.pureBlack != theme.pureBlack;
}

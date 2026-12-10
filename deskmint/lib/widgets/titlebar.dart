import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';
import '../theme/ypm_theme.dart';
import 'liquid_glass.dart';

/// Windows 11 极简无边框自绘标题栏（46×32 按钮，关闭悬停 #C42B1C）
class YpmTitleBar extends StatefulWidget {
  const YpmTitleBar({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  State<YpmTitleBar> createState() => _YpmTitleBarState();
}

enum _CaptionGlyph { minimize, maximize, restore, close }

class _YpmTitleBarState extends State<YpmTitleBar> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((value) {
      if (mounted && _maximized != value) setState(() => _maximized = value);
    });
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);

    return Container(
      height: 36,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.line, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'DeskMint',
                    style: theme.text(
                        size: 12, weight: FontWeight.w600, color: theme.muted),
                  ),
                ),
              ),
            ),
          ),
          _CaptionButton(
            glyph: _CaptionGlyph.minimize,
            label: '最小化',
            onTap: () => windowManager.minimize(),
          ),
          _CaptionButton(
            glyph: _maximized ? _CaptionGlyph.restore : _CaptionGlyph.maximize,
            label: _maximized ? '还原窗口' : '最大化',
            onTap: () async {
              if (await windowManager.isMaximized()) {
                await windowManager.unmaximize();
              } else {
                await windowManager.maximize();
              }
            },
          ),
          _CaptionButton(
            glyph: _CaptionGlyph.close,
            label: '关闭',
            onTap: widget.onClose,
          ),
        ],
      ),
    );
  }
}

class _CaptionButton extends StatefulWidget {
  final String label;
  final _CaptionGlyph glyph;
  final VoidCallback onTap;

  const _CaptionButton({
    required this.label,
    required this.onTap,
    required this.glyph,
  });

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final isClose = widget.glyph == _CaptionGlyph.close;
    final bg = _hovered
        ? (isClose ? const Color(0xFFC42B1C) : theme.hover)
        : const Color(0x00000000);
    final fg = _hovered
        ? (isClose ? const Color(0xFFFFFFFF) : theme.ink)
        : theme.muted;

    final button = Semantics(
        button: true,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 46,
              height: 36,
              color: bg,
              alignment: Alignment.center,
              child: CustomPaint(
                size: const Size.square(12),
                painter: _CaptionPainter(
                  widget.glyph,
                  fg,
                  MediaQuery.devicePixelRatioOf(context),
                ),
              ),
            ),
          ),
        ));
    return wrapGlassTooltip(context, theme, widget.label, button);
  }
}

class _CaptionPainter extends CustomPainter {
  const _CaptionPainter(this.glyph, this.color, this.dpr);
  final _CaptionGlyph glyph;
  final Color color;
  final double dpr;

  double _snap(double v) => ((v * dpr).round() + 0.5) / dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeW = (1.1 * dpr).round().clamp(1, 3) / dpr;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case _CaptionGlyph.minimize:
        final y = _snap(6);
        canvas.drawLine(Offset(_snap(1.5), y), Offset(_snap(10.5), y), paint);
      case _CaptionGlyph.maximize:
        final l = _snap(1.75);
        final t = _snap(1.75);
        final r = _snap(10.25);
        final b = _snap(10.25);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(l, t, r, b),
            const Radius.circular(1.3),
          ),
          paint,
        );
      case _CaptionGlyph.restore:
        final x0 = _snap(3.75);
        final y0 = _snap(3.5);
        final y1 = _snap(1.5);
        final x1 = _snap(10.5);
        final y2 = _snap(8.25);
        final x2 = _snap(8.5);
        canvas.drawPath(
          Path()
            ..moveTo(x0, y0)
            ..lineTo(x0, _snap(2.5))
            ..arcToPoint(Offset(_snap(4.75), y1),
                radius: const Radius.circular(1))
            ..lineTo(_snap(9.5), y1)
            ..arcToPoint(Offset(x1, _snap(2.5)),
                radius: const Radius.circular(1))
            ..lineTo(x1, _snap(7.25))
            ..arcToPoint(Offset(_snap(9.5), y2),
                radius: const Radius.circular(1))
            ..lineTo(x2, y2),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(_snap(1.5), y0, x2, _snap(10.5)),
            const Radius.circular(1.1),
          ),
          paint,
        );
      case _CaptionGlyph.close:
        canvas.drawLine(
            Offset(_snap(2), _snap(2)), Offset(_snap(10), _snap(10)), paint);
        canvas.drawLine(
            Offset(_snap(10), _snap(2)), Offset(_snap(2), _snap(10)), paint);
    }
  }

  @override
  bool shouldRepaint(_CaptionPainter oldDelegate) =>
      glyph != oldDelegate.glyph ||
      color != oldDelegate.color ||
      dpr != oldDelegate.dpr;
}

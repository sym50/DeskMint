import '../theme/ypm_theme.dart';
import 'package:flutter/widgets.dart';

/// 1. 果冻胶囊开关（40×22，零 Material，按压微拉伸 + 弹簧滑动）
class FluidToggle extends StatefulWidget {
  final bool value;
  final VoidCallback? onTap;
  final String label;

  const FluidToggle({
    super.key,
    required this.value,
    required this.onTap,
    required this.label,
  });

  @override
  State<FluidToggle> createState() => _FluidToggleState();
}

class _FluidToggleState extends State<FluidToggle> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final knobW = _pressed ? 20.0 : (widget.value ? 17.0 : 16.0);
    final theme = YpmThemeScope.of(context);
    return Semantics(
      label: widget.label,
      toggled: widget.value,
      enabled: widget.onTap != null,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor:
            widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          excludeFromSemantics: true,
          onTap: widget.onTap,
          onTapDown: widget.onTap == null
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: 40,
            height: 22,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: widget.value ? theme.accentColor : theme.raised,
              borderRadius: BorderRadius.circular(99),
              boxShadow: widget.value
                  ? [
                      BoxShadow(
                          color: theme.accentColor.withValues(alpha: 0.30),
                          blurRadius: 12)
                    ]
                  : null,
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              alignment:
                  widget.value ? Alignment.centerRight : Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                width: knobW,
                height: 16,
                decoration: BoxDecoration(
                  color: widget.value ? theme.accentInk : theme.muted,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 4,
                        offset: Offset(0, 1))
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 2. 超椭圆/圆形勾选框（告别纯正方形，PathMetrics 一笔划出圆头对勾）
class SquircleCheckbox extends StatefulWidget {
  final bool checked;
  final bool circular;
  final Color activeColor;
  final Color checkColor;
  final Color borderColor;

  const SquircleCheckbox({
    super.key,
    required this.checked,
    this.circular = false,
    this.activeColor = const Color(0xFF8FE3C0),
    this.checkColor = const Color(0xFF09090B),
    this.borderColor = const Color(0x38FFFFFF),
  });

  @override
  State<SquircleCheckbox> createState() => _SquircleCheckboxState();
}

class _SquircleCheckboxState extends State<SquircleCheckbox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: widget.checked ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant SquircleCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checked != widget.checked) {
      if (widget.checked) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.circular ? 99.0 : 6.5;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_ctrl.value);
        final scale =
            t < 0.5 ? (1.0 - 0.06 * t * 2) : (0.94 + 0.06 * (t - 0.5) * 2);
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Color.lerp(const Color(0x00000000), widget.activeColor, t),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: Color.lerp(widget.borderColor, widget.activeColor, t)!,
                width: 1.5,
              ),
              boxShadow: t > 0.5
                  ? [
                      BoxShadow(
                          color: widget.activeColor.withValues(alpha: 0.28 * t),
                          blurRadius: 8)
                    ]
                  : null,
            ),
            child: t > 0.05
                ? CustomPaint(
                    painter: _AnimatedCheckPainter(
                        progress: t, color: widget.checkColor),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _AnimatedCheckPainter extends CustomPainter {
  final double progress;
  final Color color;
  _AnimatedCheckPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.24, size.height * 0.53)
      ..lineTo(size.width * 0.43, size.height * 0.72)
      ..lineTo(size.width * 0.78, size.height * 0.31);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final extract =
        metrics.first.extractPath(0, metrics.first.length * progress);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(extract, paint);
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckPainter old) =>
      old.progress != progress || old.color != color;
}

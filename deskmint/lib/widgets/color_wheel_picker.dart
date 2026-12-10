import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/ypm_theme.dart';
import 'icon_dialogs.dart';
import 'tap.dart';

/// Opens DeskMint's clean solid `调色板` HSV color wheel + saturation/value
/// square dialog and returns the confirmed opaque [Color], or `null` if
/// cancelled.
Future<Color?> showColorWheelPicker(
  BuildContext context, {
  required Color initialColor,
}) =>
    iconDialog<Color>(
      context,
      '调色板',
      (route, _) => ColorWheelPicker(
        initialColor: initialColor,
        onCancel: () => Navigator.pop(route),
        onConfirm: (color) => Navigator.pop(route, color),
      ),
    );

/// 100% original MIT HSV Color Wheel (360° hue ring + inscribed saturation ×
/// value square) with live auto-contrasting hex pill & inline hex editing.
class ColorWheelPicker extends StatefulWidget {
  const ColorWheelPicker({
    super.key,
    required this.initialColor,
    required this.onCancel,
    required this.onConfirm,
  });

  final Color initialColor;
  final VoidCallback onCancel;
  final ValueChanged<Color> onConfirm;

  @override
  State<ColorWheelPicker> createState() => _ColorWheelPickerState();
}

class _ColorWheelPickerState extends State<ColorWheelPicker> {
  static const double _wheelDiameter = 236.0;
  static const double _ringThickness = 22.0;
  static const double _svSquareSize = 118.0;

  late HSVColor _hsv;
  late TextEditingController _hexController;
  late FocusNode _hexFocus;

  bool _draggingHue = false;
  bool _editingHex = false;

  @override
  void initState() {
    super.initState();
    final opaque = Color(widget.initialColor.toARGB32() | 0xFF000000);
    _hsv = HSVColor.fromColor(opaque);
    _hexController = TextEditingController(text: formatHexRgb(opaque));
    _hexFocus = FocusNode()..addListener(_handleHexFocusChanged);
  }

  @override
  void dispose() {
    _hexFocus
      ..removeListener(_handleHexFocusChanged)
      ..dispose();
    _hexController.dispose();
    super.dispose();
  }

  Color get _currentColor => Color(_hsv.toColor().toARGB32() | 0xFF000000);

  void _syncHexText() {
    final formatted = formatHexRgb(_currentColor);
    if (_hexController.text != formatted) {
      _hexController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  void _handleHexFocusChanged() {
    if (!_hexFocus.hasFocus && _editingHex) {
      _commitHexInput();
    }
  }

  void _beginHexEdit() {
    if (_editingHex) return;
    final formatted = formatHexRgb(_currentColor);
    _hexController.value = TextEditingValue(
      text: formatted,
      selection: TextSelection(baseOffset: 0, extentOffset: formatted.length),
    );
    setState(() => _editingHex = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingHex) {
        _hexFocus.requestFocus();
      }
    });
  }

  void _onHexChanged(String value) {
    final parsed = parseHexRgb(value);
    if (parsed == null) return;
    final next = HSVColor.fromColor(Color(parsed.toARGB32() | 0xFF000000));
    setState(() => _hsv = next);
  }

  void _commitHexInput() {
    final parsed = parseHexRgb(_hexController.text);
    setState(() {
      if (parsed != null) {
        _hsv = HSVColor.fromColor(Color(parsed.toARGB32() | 0xFF000000));
      }
      _editingHex = false;
    });
    _syncHexText();
  }

  bool _isNearHueRing(Offset local) {
    const half = _wheelDiameter / 2;
    const innerRadius = half - _ringThickness;
    final dist = (local - const Offset(half, half)).distance;
    return dist >= innerRadius - 12.0 && dist <= half + 14.0;
  }

  void _updateHueFromOffset(Offset local) {
    const half = _wheelDiameter / 2;
    final dx = local.dx - half;
    final dy = local.dy - half;
    if (dx == 0 && dy == 0) return;
    var deg = math.atan2(dy, dx) * 180.0 / math.pi;
    if (deg < 0) deg += 360.0;
    if (_editingHex) {
      _hexFocus.unfocus();
      _editingHex = false;
    }
    setState(() {
      _hsv = _hsv.withHue(deg % 360.0);
    });
    _syncHexText();
  }

  void _updateSvFromOffset(Offset local) {
    final s = (local.dx / _svSquareSize).clamp(0.0, 1.0);
    final v = (1.0 - local.dy / _svSquareSize).clamp(0.0, 1.0);
    if (_editingHex) {
      _hexFocus.unfocus();
      _editingHex = false;
    }
    setState(() {
      _hsv = _hsv.withSaturation(s).withValue(v);
    });
    _syncHexText();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final liveColor = _currentColor;
    final pillInk = contrastInkFor(liveColor);
    final hexString = formatHexRgb(liveColor);

    final hexStyle = theme
        .buttonLabel(color: pillInk, emphasized: true)
        .copyWith(
          fontSize: 13.5,
          letterSpacing: 0.9,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Center(
            child: SizedBox.square(
              dimension: _wheelDiameter,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // Outer 360° Hue Ring
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTapDown: (details) {
                        if (_isNearHueRing(details.localPosition)) {
                          _updateHueFromOffset(details.localPosition);
                        }
                      },
                      onPanStart: (details) {
                        if (_isNearHueRing(details.localPosition)) {
                          _draggingHue = true;
                          _updateHueFromOffset(details.localPosition);
                        } else {
                          _draggingHue = false;
                        }
                      },
                      onPanUpdate: (details) {
                        if (_draggingHue) {
                          _updateHueFromOffset(details.localPosition);
                        }
                      },
                      onPanEnd: (_) => _draggingHue = false,
                      onPanCancel: () => _draggingHue = false,
                      child: SizedBox.square(
                        dimension: _wheelDiameter,
                        child: CustomPaint(
                          painter: _HueRingPainter(
                            hue: _hsv.hue,
                            thickness: _ringThickness,
                            dark: theme.dark,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Inner Inscribed Saturation × Value Square
                  SizedBox.square(
                    dimension: _svSquareSize,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (details) =>
                            _updateSvFromOffset(details.localPosition),
                        onPanStart: (details) =>
                            _updateSvFromOffset(details.localPosition),
                        onPanUpdate: (details) =>
                            _updateSvFromOffset(details.localPosition),
                        child: CustomPaint(
                          painter: _SvSquarePainter(
                            hsv: _hsv,
                            borderColor: theme.lineStrong,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Live Hex Pill (tap to type/paste a hex code)
          Center(
            child: Semantics(
              label: '十六进制色值 $hexString',
              button: !_editingHex,
              child: MouseRegion(
                cursor: _editingHex
                    ? SystemMouseCursors.text
                    : SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _editingHex ? null : _beginHexEdit,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOutCubic,
                    height: 36,
                    constraints: const BoxConstraints(minWidth: 118),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: ShapeDecoration(
                      color: liveColor,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: pillInk.withValues(alpha: 0.22),
                          width: 1,
                        ),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: _editingHex
                        ? SizedBox(
                            width: 86,
                            child: EditableText(
                              controller: _hexController,
                              focusNode: _hexFocus,
                              style: hexStyle,
                              cursorColor: pillInk,
                              backgroundCursorColor:
                                  pillInk.withValues(alpha: 0.25),
                              selectionColor: pillInk.withValues(alpha: 0.26),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              autocorrect: false,
                              enableSuggestions: false,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[#0-9a-fA-FxX]'),
                                ),
                                LengthLimitingTextInputFormatter(8),
                              ],
                              onChanged: _onHexChanged,
                              onSubmitted: (_) => _commitHexInput(),
                            ),
                          )
                        : Text(hexString, style: hexStyle),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Bottom-right Action Row
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              iconAction(theme, '取消', widget.onCancel),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: '确定',
                child: Tap(
                  radius: 99,
                  keepContrast: true,
                  normalBg: theme.accentSoft,
                  hoverBg: theme.accentColor
                      .withValues(alpha: theme.dark ? 0.28 : 0.20),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  onTap: () {
                    if (_editingHex) {
                      _commitHexInput();
                    }
                    widget.onConfirm(_currentColor);
                  },
                  child: Text(
                    '确定',
                    style: theme.buttonLabel(
                      color: theme.accentColor,
                      emphasized: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HueRingPainter extends CustomPainter {
  const _HueRingPainter({
    required this.hue,
    required this.thickness,
    required this.dark,
  });

  final double hue;
  final double thickness;
  final bool dark;

  static const List<Color> _hueStops = <Color>[
    Color(0xFFFF0000),
    Color(0xFFFFFF00),
    Color(0xFF00FF00),
    Color(0xFF00FFFF),
    Color(0xFF0000FF),
    Color(0xFFFF00FF),
    Color(0xFFFF0000),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2;
    final midRadius = outerRadius - thickness / 2;
    final innerRadius = outerRadius - thickness;

    final ringRect = Rect.fromCircle(center: center, radius: midRadius);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..isAntiAlias = true
      ..shader = const SweepGradient(colors: _hueStops).createShader(ringRect);

    canvas.drawCircle(center, midRadius, ringPaint);

    // Subtle crisp edge hairlines so light hues stay legible on light themes.
    final hairlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..isAntiAlias = true
      ..color = Color(dark ? 0x24FFFFFF : 0x1A000000);
    canvas.drawCircle(center, outerRadius - 0.4, hairlinePaint);
    canvas.drawCircle(center, innerRadius + 0.4, hairlinePaint);

    // Double-ring circular thumb positioned cleanly along the ring centerline.
    final radians = hue * math.pi / 180.0;
    final thumbCenter = Offset(
      center.dx + midRadius * math.cos(radians),
      center.dy + midRadius * math.sin(radians),
    );
    final pureHueColor = HSVColor.fromAHSV(1.0, hue, 1.0, 1.0).toColor();
    _drawDoubleRingThumb(
      canvas,
      center: thumbCenter,
      fillColor: pureHueColor,
      radius: 10.0,
    );
  }

  @override
  bool shouldRepaint(_HueRingPainter oldDelegate) =>
      oldDelegate.hue != hue ||
      oldDelegate.thickness != thickness ||
      oldDelegate.dark != dark;
}

class _SvSquarePainter extends CustomPainter {
  const _SvSquarePainter({
    required this.hsv,
    required this.borderColor,
  });

  final HSVColor hsv;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    final pureHue = HSVColor.fromAHSV(1.0, hsv.hue, 1.0, 1.0).toColor();

    canvas.save();
    canvas.clipRRect(rrect);

    // Horizontal saturation gradient: white (S=0) -> pure hue (S=1).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [const Color(0xFFFFFFFF), pureHue],
        ).createShader(rect),
    );

    // Vertical value gradient: transparent (V=1) -> pure black (V=0).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xFF000000)],
        ).createShader(rect),
    );

    canvas.restore();

    // Subtle hairline border around the SV square.
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..isAntiAlias = true
        ..color = borderColor,
    );

    // Double-ring thumb at (saturation, 1 - value), unclipped for clean edges.
    final thumbCenter = Offset(
      hsv.saturation.clamp(0.0, 1.0) * size.width,
      (1.0 - hsv.value.clamp(0.0, 1.0)) * size.height,
    );
    _drawDoubleRingThumb(
      canvas,
      center: thumbCenter,
      fillColor: Color(hsv.toColor().toARGB32() | 0xFF000000),
      radius: 8.5,
    );
  }

  @override
  bool shouldRepaint(_SvSquarePainter oldDelegate) =>
      oldDelegate.hsv != hsv || oldDelegate.borderColor != borderColor;
}

void _drawDoubleRingThumb(
  Canvas canvas, {
  required Offset center,
  required Color fillColor,
  required double radius,
}) {
  // Subtle drop shadow for depth over bright areas.
  canvas.drawCircle(
    center.translate(0, 1),
    radius + 1.4,
    Paint()
      ..color = const Color(0x40000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.6),
  );

  // Inner solid color fill.
  canvas.drawCircle(
    center,
    radius - 1.2,
    Paint()
      ..color = fillColor
      ..isAntiAlias = true,
  );

  // Crisp white outer ring.
  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = const Color(0xFFFFFFFF)
      ..isAntiAlias = true,
  );

  // Dark hairline around outer rim so thumb stays legible on pure white.
  canvas.drawCircle(
    center,
    radius + 1.2,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0x5A000000)
      ..isAntiAlias = true,
  );
}

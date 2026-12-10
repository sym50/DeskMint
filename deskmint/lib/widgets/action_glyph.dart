import 'package:flutter/widgets.dart';

import 'app_icon.dart';

enum ActionGlyphKind { back, forward }

class ActionGlyph extends StatelessWidget {
  const ActionGlyph(
    this.kind, {
    super.key,
    required this.color,
    this.size = 18,
  });

  final ActionGlyphKind kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => AppIcon(
        kind == ActionGlyphKind.back
            ? LucideIconId.arrowLeft
            : LucideIconId.arrowRight,
        color: color,
        size: size,
      );
}

import 'package:flutter/widgets.dart';

import 'app_icon.dart';

enum RailIconKind { library, importPack, guard, settings, moon, sun }

class AnimatedRailIcon extends StatelessWidget {
  const AnimatedRailIcon({
    super.key,
    required this.kind,
    required this.color,
    required this.filled,
    this.size = 20,
  });

  final RailIconKind kind;
  final Color color;
  final bool filled;
  final double size;

  LucideIconId get _iconId => switch (kind) {
        RailIconKind.library => LucideIconId.layoutGrid,
        RailIconKind.importPack => LucideIconId.package,
        RailIconKind.guard => LucideIconId.shieldCheck,
        RailIconKind.settings => LucideIconId.settings,
        RailIconKind.moon => LucideIconId.moon,
        RailIconKind.sun => LucideIconId.sun,
      };

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: filled ? 1.0 : 0.0),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        builder: (context, selected, _) => AppIcon(
          _iconId,
          color: color,
          size: size,
          strokeWidth: 1.85 + 0.2 * selected,
          tintAlpha: 0.22 * selected,
        ),
      );
}

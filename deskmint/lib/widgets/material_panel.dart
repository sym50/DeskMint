import 'package:flutter/widgets.dart';

import '../theme/ypm_theme.dart';

class MaterialPanel extends StatelessWidget {
  const MaterialPanel({
    super.key,
    required this.child,
    required this.shape,
    this.padding,
    this.height,
  });

  final Widget child;
  final ShapeBorder shape;
  final EdgeInsetsGeometry? padding;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return Container(
      height: height,
      padding: padding,
      decoration: ShapeDecoration(
          color: theme.surface.withValues(alpha: theme.panelOpacity),
          shape: shape),
      child: child,
    );
  }
}

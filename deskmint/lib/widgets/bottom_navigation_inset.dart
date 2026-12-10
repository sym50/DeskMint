import 'package:flutter/widgets.dart';

class BottomNavigationInset extends InheritedWidget {
  const BottomNavigationInset({
    super.key,
    required this.height,
    required super.child,
  });

  final double height;

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BottomNavigationInset>()
          ?.height ??
      0;

  @override
  bool updateShouldNotify(BottomNavigationInset oldWidget) =>
      height != oldWidget.height;
}

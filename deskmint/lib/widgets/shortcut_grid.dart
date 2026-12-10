import 'package:flutter/widgets.dart';

/// Shared responsive layout for shortcut cards. SliverGrid builds only cards
/// near the viewport even when the Windows scan returns hundreds of entries.
class ShortcutGrid extends StatelessWidget {
  final int count;
  final int minimumColumns;
  final IndexedWidgetBuilder itemBuilder;

  const ShortcutGrid({
    super.key,
    required this.count,
    this.minimumColumns = 1,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final tileHeight = (54 + textScaler.scale(18)).clamp(70.0, 90.0);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: (constraints.crossAxisExtent / 210).floor().clamp(
                  minimumColumns,
                  4,
                ),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: tileHeight,
          ),
          itemCount: count,
          itemBuilder: itemBuilder,
        );
      },
    );
  }
}

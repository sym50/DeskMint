import 'package:deskmint/widgets/shortcut_grid.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('library keeps two columns in a 360px window', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
          child: SizedBox(width: 360, height: 240, child: _LibraryGrid())),
    ));
    final first = tester.getTopLeft(find.text('Item 0'));
    final second = tester.getTopLeft(find.text('Item 1'));
    final third = tester.getTopLeft(find.text('Item 2'));
    expect(second.dy, first.dy);
    expect(second.dx, greaterThan(first.dx));
    expect(third.dx, first.dx);
    expect(third.dy, greaterThan(first.dy));
  });

  testWidgets('large shortcut grids only build nearby cards', (tester) async {
    final built = <int>{};
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: CustomScrollView(
          slivers: [
            ShortcutGrid(
              count: 1000,
              itemBuilder: (context, index) {
                built.add(index);
                return Text('Shortcut $index');
              },
            ),
          ],
        ),
      ),
    );
    expect(find.text('Shortcut 0'), findsOneWidget);
    expect(built.length, lessThan(100));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(built.any((index) => index > 40), isTrue);
    expect(built.length, lessThan(250));
  });
}

class _LibraryGrid extends StatelessWidget {
  const _LibraryGrid();

  @override
  Widget build(BuildContext context) => CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          sliver: ShortcutGrid(
            minimumColumns: 2,
            count: 4,
            itemBuilder: (_, index) => Text('Item $index'),
          ),
        ),
      ]);
}

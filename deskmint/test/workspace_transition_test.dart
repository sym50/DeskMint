import 'package:deskmint/widgets/workspace_transition.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('reversing a page switch preserves both positions', (tester) async {
    Widget view(String page, {bool reducedMotion = false}) => Directionality(
          textDirection: TextDirection.ltr,
          child: WorkspaceTransition(
            page: page,
            direction: page == 'library' ? -1 : 1,
            reducedMotion: reducedMotion,
            child: Text(page),
          ),
        );

    await tester.pumpWidget(view('library'));
    await tester.pumpWidget(view('editor'));
    await tester.pump(const Duration(milliseconds: 80));
    final library = tester.getTopLeft(find.text('library'));
    final editor = tester.getTopLeft(find.text('editor'));
    await tester.pumpWidget(view('library'));
    expect(tester.getTopLeft(find.text('library')).dx, closeTo(library.dx, .01));
    expect(tester.getTopLeft(find.text('editor')).dx, closeTo(editor.dx, .01));
    await tester.pumpAndSettle();
    expect(find.text('editor'), findsNothing);
    expect(find.text('library'), findsOneWidget);

    await tester.pumpWidget(view('editor', reducedMotion: true));
    expect(find.text('library'), findsNothing);
    expect(find.text('editor'), findsOneWidget);
  });
}

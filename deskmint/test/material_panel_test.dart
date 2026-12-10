import 'package:deskmint/theme/ypm_theme.dart';
import 'package:deskmint/widgets/material_panel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('panels render with a solid theme surface', (tester) async {
    const theme = YpmTheme();
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: YpmThemeScope(
        theme: theme,
        child: Center(
          child: MaterialPanel(
            shape: StadiumBorder(),
            child: Text('设置'),
          ),
        ),
      ),
    ));
    final panel = tester.widget<Container>(find.descendant(
      of: find.byType(MaterialPanel),
      matching: find.byType(Container),
    ));
    expect((panel.decoration as ShapeDecoration).color, theme.surface);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}

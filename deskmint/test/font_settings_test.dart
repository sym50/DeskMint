import 'dart:io';
import 'dart:typed_data';

import 'package:deskmint/models/shortcut_item.dart';
import 'package:deskmint/pages/library_page.dart';
import 'package:deskmint/pages/other_pages.dart';
import 'package:deskmint/shell.dart';
import 'package:deskmint/theme/ypm_theme.dart';
import 'package:deskmint/widgets/floating_dock.dart';
import 'package:deskmint/widgets/icon_dialogs.dart';
import 'package:deskmint/widgets/tap.dart';
import 'package:deskmint/widgets/titlebar.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('font settings show the selected name without a sample panel',
      (tester) async {
    final controller = AppController()..customFontFamily = 'Segoe UI';
    addTearDown(controller.dispose);
    await tester.pumpWidget(YpmThemeScope(
      theme: controller.theme,
      child: WidgetsApp(
        color: const Color(0xFF202020),
        builder: (_, __) => ThemeSettingsPage(controller: controller),
      ),
    ));
    await tester.scrollUntilVisible(find.text('当前：Segoe UI'), 200,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
    expect(find.text('当前：Segoe UI'), findsOneWidget);
    expect(find.textContaining('AaBbCc'), findsNothing);
    expect(find.text('选择字体…'), findsOneWidget);
    expect(find.text('宋体'), findsNothing);
    expect(find.text('应用字体'), findsNothing);
    expect(find.byType(EditableText), findsNothing);
  });

  test('CJK font fallbacks place localized/English aliases before YaHei UI',
      () {
    for (final (family, expectedAlias) in const <(String, String)>[
      ('KaiTi', '楷体'),
      ('楷体', 'KaiTi'),
      ('SimSun', '宋体'),
      ('宋体', 'SimSun'),
      ('FangSong', '仿宋'),
      ('DengXian', '等线'),
      ('Microsoft YaHei', '微软雅黑'),
      ('STKaiti', '华文楷体'),
    ]) {
      final fallback = YpmTheme.fontFallbackFor(family);
      final aliasIndex = fallback.indexOf(expectedAlias);
      final yaHeiIndex = fallback.indexOf('Microsoft YaHei UI');
      expect(aliasIndex, greaterThanOrEqualTo(0),
          reason: '$family must include alias $expectedAlias');
      expect(yaHeiIndex, greaterThan(aliasIndex),
          reason:
              '$expectedAlias must precede Microsoft YaHei UI for $family');
      expect(YpmTheme.areSameFontFamily(family, expectedAlias), isTrue);
    }

    expect(YpmTheme.fontSearchMatches('楷体', 'kaiti'), isTrue);
    expect(YpmTheme.fontSearchMatches('阿里巴巴普惠体', 'alibaba'), isTrue);
  });

  test(
      'single-weight calligraphic CJK fonts avoid faux-bold smear and boost small optical size',
      () {
    const kaitiTheme = YpmTheme(fontFamily: 'KaiTi');
    final kaitiBtn = kaitiTheme.buttonLabel(emphasized: true);
    expect(kaitiBtn.fontFamily, 'KaiTi');
    expect(kaitiBtn.fontWeight, FontWeight.w500);
    expect(kaitiBtn.fontSize, 14.0);
    expect(kaitiTheme.cardTitle().fontWeight, FontWeight.w500);
    expect(kaitiTheme.sectionTitle().fontWeight, FontWeight.w500);
    // Display titles (>= 18px) retain bold emphasis.
    expect(kaitiTheme.pageTitle().fontWeight, FontWeight.w700);

    const simsunTheme = YpmTheme(fontFamily: 'SimSun');
    expect(simsunTheme.buttonLabel(emphasized: true).fontWeight,
        FontWeight.w500);
    expect(simsunTheme.buttonLabel(emphasized: true).fontSize, 13.5);

    // Multi-weight fonts retain exact true Bold weights and original sizes.
    const yaheiTheme = YpmTheme(fontFamily: 'Microsoft YaHei');
    expect(yaheiTheme.buttonLabel(emphasized: true).fontWeight,
        FontWeight.w600);
    expect(yaheiTheme.buttonLabel(emphasized: true).fontSize, 12.5);
    expect(yaheiTheme.cardTitle().fontWeight, FontWeight.w600);

    const dengTheme = YpmTheme(fontFamily: 'DengXian');
    expect(dengTheme.buttonLabel(emphasized: true).fontWeight, FontWeight.w600);
    expect(dengTheme.buttonLabel(emphasized: true).fontSize, 12.5);
  });

  testWidgets(
      'custom fontFamily propagates to LocationFilter, LibraryPage, FloatingDock, BottomNavigation, TitleBar, and iconDialog',
      (tester) async {
    final controller = AppController()
      ..customFontFamily = 'KaiTi'
      ..shortcutLoading = false
      ..batchMode = true
      ..shortcuts.add(
        ShortcutItem(
          id: 'desktop:demo',
          name: '演示应用',
          folder: '桌面',
          status: ShortcutStatus.systemDefault,
          glyph: IconGlyph.spark,
          bgStart: const Color(0xFF2563EB),
          bgEnd: const Color(0xFF1D4ED8),
        ),
      );
    addTearDown(controller.dispose);

    // 1. LocationFilter + LibraryPage + FloatingDock + YpmTitleBar
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final theme = controller.theme;
          return YpmThemeScope(
            theme: theme,
            child: WidgetsApp(
              color: theme.accentColor,
              pageRouteBuilder:
                  <T>(RouteSettings settings, WidgetBuilder builder) =>
                      PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, _, __) => builder(context),
              ),
              home: Column(
                children: [
                  YpmTitleBar(onClose: () {}),
                  Expanded(
                    child: Stack(
                      children: [
                        LibraryPage(controller: controller),
                        Positioned(
                          left: 20,
                          right: 20,
                          bottom: 12,
                          child: FloatingDock(controller: controller),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    await tester.pump();

    for (final loc in shortcutLocations) {
      final tabText = tester.widget<Text>(
        find.descendant(
          of: find.byType(LocationFilter),
          matching: find.text(loc),
        ),
      );
      expect(tabText.style?.fontFamily, 'KaiTi',
          reason: 'LocationFilter "$loc" must use KaiTi');
      expect(tabText.style?.fontFamilyFallback?.first, '楷体');
      expect(tabText.style?.fontWeight, FontWeight.w500);
    }

    final cardTitle = tester.widget<Text>(find.text('演示应用'));
    expect(cardTitle.style?.fontFamily, 'KaiTi');
    expect(cardTitle.style?.fontWeight, FontWeight.w500);

    final titleBarText = tester.widget<Text>(find.text('DeskMint'));
    expect(titleBarText.style?.fontFamily, 'KaiTi');

    final dockAction = tester.widget<Text>(find.text('批量应用'));
    expect(dockAction.style?.fontFamily, 'KaiTi');

    // Live switch font and verify LocationFilter updates immediately.
    controller.setFontFamily('DengXian', persist: false);
    await tester.pump();
    for (final loc in shortcutLocations) {
      final tabText = tester.widget<Text>(
        find.descendant(
          of: find.byType(LocationFilter),
          matching: find.text(loc),
        ),
      );
      expect(tabText.style?.fontFamily, 'DengXian');
      expect(tabText.style?.fontFamilyFallback?.first, '等线');
    }

    // 2. Narrow DeskMintShell renders _BottomNavigation with custom fontFamily
    tester.view.physicalSize = const Size(520, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    controller.batchMode = false;
    controller.setFontFamily('SimSun', persist: false);
    await tester.pumpWidget(
      YpmThemeScope(
        theme: controller.theme,
        child: WidgetsApp(
          color: controller.theme.accentColor,
          pageRouteBuilder:
              <T>(RouteSettings settings, WidgetBuilder builder) =>
                  PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
          home: DeskMintShell(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final navLabel = tester.widget<Text>(find.text('设置'));
    expect(navLabel.style?.fontFamily, 'SimSun');
    expect(navLabel.style?.fontFamilyFallback?.first, '宋体');

    // 3. iconDialog propagates custom fontFamily to title & action buttons
    final navContext = tester.element(find.byType(DeskMintShell));
    final future = iconDialog<void>(
      navContext,
      '字体弹窗测试',
      (route, theme) =>
          iconAction(theme, '确定关闭', () => Navigator.pop(route)),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('字体弹窗测试')).style?.fontFamily,
        'SimSun');
    expect(
        tester.widget<Text>(find.text('确定关闭')).style?.fontFamily, 'SimSun');
    await tester.tap(find.text('确定关闭'));
    await tester.pumpAndSettle();
    await future;
  });

  test('loadFontFile loads local font bytes, sanitizes family name, and bumps fontRevision',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tempDir = Directory.systemTemp.createTempSync('deskmint-font-file-');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final fontFile = File('${tempDir.path}${Platform.pathSeparator}楷书 测试.ttf');
    // Minimal non-empty bytes (FontLoader accepts bytes in unit test binding).
    fontFile.writeAsBytesSync(Uint8List.fromList(<int>[0, 1, 0, 0, 0, 0]));

    final controller = AppController();
    addTearDown(controller.dispose);
    final initialRev = controller.fontRevision;

    final loaded = await controller.loadFontFile(fontFile.path, persist: false);
    expect(loaded, isTrue);
    expect(controller.customFontFilePath, fontFile.path);
    expect(controller.customFontFamily, startsWith('DeskMintFont_'));
    expect(RegExp(r'^DeskMintFont_[A-Za-z0-9_-]+$').hasMatch(controller.customFontFamily), isTrue);
    expect(controller.fontRevision, greaterThan(initialRev));
    expect(YpmTheme.isSingleWeightCjkFont(controller.customFontFamily), isTrue);

    final oldScope = YpmThemeScope(
      theme: YpmTheme(fontFamily: controller.customFontFamily, fontRevision: 0),
      child: const SizedBox.shrink(),
    );
    final newScope = YpmThemeScope(
      theme: controller.theme,
      child: const SizedBox.shrink(),
    );
    expect(newScope.updateShouldNotify(oldScope), isTrue);
  });
}

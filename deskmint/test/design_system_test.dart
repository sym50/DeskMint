import 'package:deskmint/models/background_settings.dart';
import 'package:deskmint/models/shortcut_item.dart';
import 'package:deskmint/pages/guard_page.dart';
import 'package:deskmint/pages/icon_pack_page.dart';
import 'package:deskmint/pages/library_page.dart';
import 'package:deskmint/pages/other_pages.dart';
import 'package:deskmint/pages/studio_page.dart';
import 'package:deskmint/shell.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:deskmint/theme/ypm_theme.dart';
import 'package:deskmint/widgets/app_icon.dart';
import 'package:deskmint/widgets/bottom_navigation_inset.dart';
import 'package:deskmint/widgets/color_wheel_picker.dart';
import 'package:deskmint/widgets/custom_background.dart';
import 'package:deskmint/widgets/floating_dock.dart';
import 'package:deskmint/widgets/icon_dialogs.dart';
import 'package:deskmint/widgets/liquid_glass.dart';
import 'package:deskmint/widgets/tool_glyph.dart';
import 'package:deskmint/widgets/workspace_transition.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('all vendored Lucide icons build and paint cleanly',
      (tester) async {
    for (final id in LucideIconId.values) {
      expect(lucideCodePointFor(id), isNonZero);
    }
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Wrap(
        children: [
          for (final id in LucideIconId.values)
            AppIcon(id, color: const Color(0xFFFFFFFF), size: 20, tintAlpha: 0.2),
        ],
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.byType(AppIcon), findsNWidgets(LucideIconId.values.length));
  });

  testWidgets('all core pages render cleanly in a 460px narrow window at 1.2x scale',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = AppController()
      ..roundedRail = true
      ..followSystemTextScale = false
      ..themeTextScale = 1.2
      ..shortcutLoading = false;
    controller.shortcuts.addAll([
      ShortcutItem(
        id: 'desk:1',
        name: 'Visual Studio Code',
        folder: '桌面',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.code,
        bgStart: const Color(0xFF2563EB),
        bgEnd: const Color(0xFF1D4ED8),
      ),
      ShortcutItem(
        id: 'desk:2',
        name: 'YesPlayMusic',
        folder: '桌面',
        status: ShortcutStatus.custom,
        glyph: IconGlyph.music,
        bgStart: const Color(0xFF059669),
        bgEnd: const Color(0xFF047857),
      ),
    ]);
    addTearDown(controller.dispose);

    Widget wrap(Widget child) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) => YpmThemeScope(
            theme: controller.theme,
            child: WidgetsApp(
              color: controller.theme.accentColor,
              builder: (context, inner) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(controller.effectiveTextScale),
                ),
                child: DefaultTextStyle(
                  style: controller.theme.body(),
                  textHeightBehavior: YpmTheme.textHeightBehavior,
                  child: inner!,
                ),
              ),
              pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, _, __) => builder(context),
              ),
              home: child,
            ),
          ),
        );

    final semantics = tester.ensureSemantics();

    await tester.pumpWidget(wrap(DeskMintShell(controller: controller)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    // Test DeskMintShell across all LiquidGlassLevel x roundedRail modes.
    for (final rounded in [true, false]) {
      for (final glass in LiquidGlassLevel.values) {
        controller
          ..roundedRail = rounded
          ..setLiquidGlass(glass);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull);
      }
    }
    controller
      ..roundedRail = true
      ..setLiquidGlass(LiquidGlassLevel.ultra);
    await tester.pump(const Duration(milliseconds: 120));

    // Verify LocationFilter and bottom navigation tap morphing work cleanly.
    await tester.tap(find.text('开始菜单'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.folderFilter, '开始菜单');
    await tester.tap(find.text('桌面'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.folderFilter, '桌面');
    await tester.tap(find.text('设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(controller.activePage, NavPage.settings);
    await tester.tap(find.text('图标库').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(controller.activePage, NavPage.library);
    expect(tester.takeException(), isNull);

    // Toggling in-place header search at 460px must not overflow or shift rows.
    await tester.tap(find.bySemanticsLabel('搜索应用'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(controller.librarySearchRequest, 1);
    expect(tester.takeException(), isNull);
    expect(find.text('搜索应用…'), findsOneWidget);
    final closeFinder = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == '关闭搜索',
    );
    expect(closeFinder, findsOneWidget);
    await tester.tap(closeFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.text('搜索应用…'), findsNothing);
    expect(find.text('图标库'), findsWidgets);
    semantics.dispose();

    for (final page in [
      LibraryPage(controller: controller),
      IconPackPage(controller: controller),
      GuardPage(controller: controller),
      SettingsPage(controller: controller),
      ThemeSettingsPage(controller: controller),
    ]) {
      await tester.pumpWidget(wrap(page));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    // Scroll through ThemeSettingsPage to render every option preview & section.
    await tester.pumpWidget(wrap(ThemeSettingsPage(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));
    final themeScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('主题色彩'), 250,
        scrollable: themeScrollable);
    expect(find.text('主题色彩'), findsOneWidget);
    expect(find.textContaining('主题'), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '配色风格',
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('液态玻璃'), 250,
        scrollable: themeScrollable);
    expect(find.text('液态玻璃'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('背景模糊'), 250,
        scrollable: themeScrollable);
    expect(find.text('背景模糊'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('导入主题'), 250,
        scrollable: themeScrollable);
    expect(find.text('导入主题'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Verify GuardPage groups all toggles above the non-toggle status row.
    await tester.pumpWidget(wrap(GuardPage(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));
    final guardScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('应用后刷新 Windows 图标'), 200,
        scrollable: guardScrollable);
    expect(
      tester.getTopLeft(find.text('应用后刷新 Windows 图标')).dy,
      greaterThan(tester.getTopLeft(find.text('自动清理失效快捷方式')).dy),
    );

    // Verify SettingsPage places the toggle row at the bottom of 系统操作.
    await tester.pumpWidget(wrap(SettingsPage(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));
    final settingsScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('缺少时创建开始菜单快捷方式'), 200,
        scrollable: settingsScrollable);
    expect(
      tester.getTopLeft(find.text('缺少时创建开始菜单快捷方式')).dy,
      greaterThan(tester.getTopLeft(find.text('以管理员身份启动')).dy),
    );

    controller.openStandaloneStudio();
    await tester.pumpWidget(wrap(StudioPage(controller: controller)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass button hover tooltip appears cleanly below button',
      (tester) async {
    const theme = YpmTheme(palette: PrismPalette.obsidianDark);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: YpmThemeScope(
          theme: theme,
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) => Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 40, right: 24),
                    child: LiquidGlassCircleButton(
                      label: '更多操作',
                      icon: ToolGlyphKind.moreVertical,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final buttonFinder = find.byType(LiquidGlassCircleButton);
    final buttonRect = tester.getRect(buttonFinder);
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(buttonRect.center);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final tooltipText = find.text('更多操作');
    expect(tooltipText, findsOneWidget);
    final tooltipRect = tester.getRect(tooltipText);
    expect(tooltipRect.top, greaterThanOrEqualTo(buttonRect.bottom + 6));
  });

  testWidgets(
      'LiquidGlassSurface squircle rim follows exact shape path at wide and square sizes',
      (tester) async {
    for (final palette in [
      PrismPalette.obsidianDark,
      PrismPalette.daylightCrystal,
    ]) {
      for (final level in [LiquidGlassLevel.standard, LiquidGlassLevel.ultra]) {
        final theme = YpmTheme(palette: palette, liquidGlass: level);
        for (final size in [const Size(540, 160), const Size(260, 260)]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: YpmThemeScope(
                  theme: theme,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: LiquidGlassSurface(
                      level: level,
                      shape: theme.squircle(26, borderColor: theme.lineStrong),
                      floating: true,
                      reducedMotion: true,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);

          final rimPaintFinder = find.descendant(
            of: find.byType(LiquidGlassSurface),
            matching: find.byWidgetPredicate(
              (w) => w is CustomPaint && w.foregroundPainter != null,
            ),
          );
          expect(rimPaintFinder, findsOneWidget);
          final rimPainter =
              tester.widget<CustomPaint>(rimPaintFinder).foregroundPainter!;
          final rimSize = tester.getSize(rimPaintFinder);
          expect(rimSize, size);

          // Exact squircle(26) path includes (16, 16) (which a minHalf
          // circle/stadium oval fallback at 540x160 or 260x260 would exclude)
          // and excludes the outer corner (2, 2).
          void paintRim(Canvas canvas) => rimPainter.paint(canvas, rimSize);
          final expectedRim = paints
            ..path(
              style: PaintingStyle.stroke,
              includes: const [Offset(16, 16)],
              excludes: const [Offset(2, 2)],
            );
          if (level == LiquidGlassLevel.ultra) {
            expectedRim.path(
              style: PaintingStyle.stroke,
              includes: const [Offset(16, 16)],
              excludes: const [Offset(2, 2)],
            );
          }
          expect(paintRim, expectedRim);
          expect(paintRim, isNot(paints..rrect()));
        }
      }
    }
  });

  testWidgets('iconDialog renders cleanly across glass levels and themes',
      (tester) async {
    for (final palette in [
      PrismPalette.obsidianDark,
      PrismPalette.daylightCrystal,
    ]) {
      for (final level in LiquidGlassLevel.values) {
        final theme = YpmTheme(palette: palette, liquidGlass: level);
        BuildContext? hostContext;
        await tester.pumpWidget(
          YpmThemeScope(
            theme: theme,
            child: WidgetsApp(
              color: theme.accentColor,
              pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
                settings: settings,
                pageBuilder: (context, _, __) => builder(context),
              ),
              home: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );

        final dialogFuture = iconDialog<bool>(
          hostContext!,
          '一键恢复',
          (route, t) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('恢复到最近一次保存的图标。', style: t.body()),
              const SizedBox(height: 12),
              iconAction(t, '取消', () => Navigator.pop(route, false)),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('一键恢复'), findsOneWidget);
        expect(find.byType(LiquidGlassSurface), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
        expect(await dialogFuture, false);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
      'LiquidGlassSurface flat mode omits BoxShadow unless shadowWhenFlat is true',
      (tester) async {
    const theme = YpmTheme(
      palette: PrismPalette.daylightCrystal,
      liquidGlass: LiquidGlassLevel.none,
    );

    Widget buildSurface({required bool shadowWhenFlat}) => Directionality(
          textDirection: TextDirection.ltr,
          child: YpmThemeScope(
            theme: theme,
            child: Center(
              child: SizedBox(
                width: 180,
                height: 44,
                child: LiquidGlassSurface(
                  level: LiquidGlassLevel.none,
                  shape: StadiumBorder(side: BorderSide(color: theme.lineStrong)),
                  floating: true,
                  reducedMotion: true,
                  shadowWhenFlat: shadowWhenFlat,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildSurface(shadowWhenFlat: false));
    expect(tester.takeException(), isNull);
    final flatDecoration = tester
        .widget<DecoratedBox>(find.descendant(
          of: find.byType(LiquidGlassSurface),
          matching: find.byType(DecoratedBox),
        ))
        .decoration as ShapeDecoration;
    expect(flatDecoration.shadows, isNull);

    await tester.pumpWidget(buildSurface(shadowWhenFlat: true));
    expect(tester.takeException(), isNull);
    final modalDecoration = tester
        .widget<DecoratedBox>(find.descendant(
          of: find.byType(LiquidGlassSurface),
          matching: find.byType(DecoratedBox),
        ))
        .decoration as ShapeDecoration;
    expect(modalDecoration.shadows, isNotNull);
    expect(modalDecoration.shadows, isNotEmpty);
  });

  testWidgets('CustomBackgroundPage renders all key sections cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = AppController()..shortcutLoading = false;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => YpmThemeScope(
          theme: controller.theme,
          child: WidgetsApp(
            color: controller.theme.accentColor,
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: CustomBackgroundPage(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull);

    final mainScrollable = find.byType(Scrollable).first;
    final horizontalScrollable = find.byType(Scrollable).at(1);

    expect(find.text('个性背景'), findsOneWidget);
    expect(find.text('图库'), findsOneWidget);
    expect(find.text('独立保存个性设置'), findsOneWidget);

    for (final presetLabel in const ['顶部', '清晰', '柔和', '模糊', '淡出']) {
      final presetFinder = find.descendant(
        of: horizontalScrollable,
        matching: find.text(presetLabel),
      );
      await tester.scrollUntilVisible(
        presetFinder,
        120,
        scrollable: horizontalScrollable,
      );
      expect(presetFinder, findsOneWidget);
    }

    await tester.tap(find.descendant(
      of: horizontalScrollable,
      matching: find.text('模糊'),
    ));
    await tester.pump(const Duration(milliseconds: 120));
    expect(controller.backgroundEffect, BackgroundEffectPreset.blur);

    for (final sectionLabel in const ['画面调节', '不透明度', '应用范围', '自适应底色']) {
      await tester.scrollUntilVisible(
        find.text(sectionLabel),
        220,
        scrollable: mainScrollable,
      );
      expect(find.text(sectionLabel), findsOneWidget);
    }

    expect(tester.takeException(), isNull);
  });

  test(
      'liquidGlassShapeSpecForBorder maps DeskMint shapes cleanly and skips docked borders',
      () {
    final circle = liquidGlassShapeSpecForBorder(const CircleBorder());
    expect(circle, isNotNull);
    expect(circle!.isFullRound, isTrue);
    expect(circle.isSquircle, isFalse);
    expect(circle.normalizedRadiusForSize(const Size(44, 44)), 1.0);

    final oval = liquidGlassShapeSpecForBorder(const OvalBorder());
    expect(oval, isNotNull);
    expect(oval!.isFullRound, isTrue);

    final stadium = liquidGlassShapeSpecForBorder(const StadiumBorder());
    expect(stadium, isNotNull);
    expect(stadium!.isFullRound, isTrue);
    expect(stadium.normalizedRadiusForSize(const Size(200, 44)), 1.0);

    final squircle = liquidGlassShapeSpecForBorder(
      const RoundedSuperellipseBorder(
        borderRadius: BorderRadius.all(Radius.circular(26)),
      ),
    );
    expect(squircle, isNotNull);
    expect(squircle!.isFullRound, isFalse);
    expect(squircle.isSquircle, isTrue);
    expect(squircle.cornerRadius, 26.0);
    expect(
      squircle.normalizedRadiusForSize(const Size(540, 160)),
      closeTo(26.0 / 80.0, 1e-6),
    );

    final continuous = liquidGlassShapeSpecForBorder(
      ContinuousRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
    );
    expect(continuous, isNotNull);
    expect(continuous!.isSquircle, isTrue);
    expect(continuous.cornerRadius, 20.0);

    final rounded = liquidGlassShapeSpecForBorder(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
    expect(rounded, isNotNull);
    expect(rounded!.isFullRound, isFalse);
    expect(rounded.isSquircle, isFalse);
    expect(rounded.cornerRadius, 14.0);

    expect(
      liquidGlassShapeSpecForBorder(
        const Border(top: BorderSide(color: Color(0x20FFFFFF))),
      ),
      isNull,
    );
  });

  test('liquidGlassOpticalParamsForSurface balances readability and refraction',
      () {
    final standardDark = liquidGlassOpticalParamsForSurface(
      level: LiquidGlassLevel.standard,
      dark: true,
      reducedMotion: false,
      tintColor: const Color(0xAA252628),
    );
    expect(standardDark.preBlurSigma, inInclusiveRange(8.0, 11.0));
    expect(standardDark.refractStrength, inInclusiveRange(0.08, 0.14));
    expect(standardDark.dispersionPx, 0.0);
    expect(standardDark.shaderBlurPx, greaterThan(0.0));

    final ultraDark = liquidGlassOpticalParamsForSurface(
      level: LiquidGlassLevel.ultra,
      dark: true,
      reducedMotion: false,
      tintColor: const Color(0x80161820),
      highlight: 0.25,
    );
    expect(ultraDark.preBlurSigma, inInclusiveRange(4.5, 7.5));
    expect(ultraDark.refractStrength, inInclusiveRange(0.18, 0.26));
    expect(ultraDark.dispersionPx, inInclusiveRange(1.2, 2.0));
    expect(ultraDark.shaderBlurPx, inInclusiveRange(1.0, 2.2));
  });

  testWidgets(
      'LiquidGlassSurface renders cleanly across none/standard/ultra and dark/light themes',
      (tester) async {
    for (final palette in [
      PrismPalette.obsidianDark,
      PrismPalette.daylightCrystal,
    ]) {
      for (final level in LiquidGlassLevel.values) {
        final theme = YpmTheme(palette: palette, liquidGlass: level);
        final shapes = <(ShapeBorder, bool)>[
          (StadiumBorder(side: BorderSide(color: theme.lineStrong)), true),
          (CircleBorder(side: BorderSide(color: theme.lineStrong)), true),
          (theme.squircle(26, borderColor: theme.lineStrong), true),
          (
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.lineStrong),
            ),
            true,
          ),
          (Border(top: BorderSide(color: theme.line)), false),
        ];

        for (final (shape, floating) in shapes) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: YpmThemeScope(
                theme: theme,
                child: Center(
                  child: SizedBox(
                    width: floating && shape is CircleBorder ? 44 : 200,
                    height: 44,
                    child: LiquidGlassSurface(
                      level: level,
                      shape: shape,
                      floating: floating,
                      reducedMotion: false,
                      child: Center(
                        child: Text('DeskMint', style: theme.body()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('DeskMint'), findsOneWidget);

          final expectGlassClip = level != LiquidGlassLevel.none;
          expect(
            find.descendant(
              of: find.byType(LiquidGlassSurface),
              matching: find.byType(ClipPath),
            ),
            expectGlassClip ? findsOneWidget : findsNothing,
          );
        }
      }
    }
  });

  testWidgets(
      'WorkspaceTransition(avoidOpacityLayer: true) slides without Opacity widgets',
      (tester) async {
    Widget buildView(
      String page, {
      double direction = 1,
      bool fadeOnly = false,
      bool reducedMotion = false,
    }) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              height: 300,
              child: WorkspaceTransition(
                page: page,
                direction: direction,
                reducedMotion: reducedMotion,
                fadeOnly: fadeOnly,
                avoidOpacityLayer: true,
                child: SizedBox.expand(child: Text(page)),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildView('library'));
    expect(find.text('library'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WorkspaceTransition),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );

    // Switch library -> iconPack and advance to mid-transition (t = 0.5 of 220ms).
    await tester.pumpWidget(buildView('iconPack', direction: 1));
    await tester.pump(const Duration(milliseconds: 110));

    expect(find.text('library'), findsOneWidget);
    expect(find.text('iconPack'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WorkspaceTransition),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );

    final outgoingLeft = tester.getTopLeft(find.text('library')).dx;
    final incomingLeft = tester.getTopLeft(find.text('iconPack')).dx;
    expect(outgoingLeft, lessThan(0));
    expect(incomingLeft, greaterThan(0));
    expect(incomingLeft - outgoingLeft, closeTo(400.0, 0.01));

    // Reversing mid-transition preserves both page positions with zero Opacity widgets.
    await tester.pumpWidget(buildView('library', direction: -1));
    expect(tester.getTopLeft(find.text('library')).dx,
        closeTo(outgoingLeft, 0.01));
    expect(tester.getTopLeft(find.text('iconPack')).dx,
        closeTo(incomingLeft, 0.01));
    expect(
      find.descendant(
        of: find.byType(WorkspaceTransition),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );

    await tester.pumpAndSettle();
    expect(find.text('iconPack'), findsNothing);
    expect(find.text('library'), findsOneWidget);
    expect(tester.getTopLeft(find.text('library')).dx, closeTo(0.0, 0.01));

    // Even with fadeOnly: true, avoidOpacityLayer never inserts Opacity widgets.
    await tester.pumpWidget(buildView('iconPack', fadeOnly: true));
    await tester.pump(const Duration(milliseconds: 110));
    expect(find.text('iconPack'), findsOneWidget);
    expect(find.text('library'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(WorkspaceTransition),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'glass tooltip avoids FadeTransition ancestor over LiquidGlassSurface',
      (tester) async {
    const theme = YpmTheme(
      palette: PrismPalette.obsidianDark,
      liquidGlass: LiquidGlassLevel.ultra,
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: YpmThemeScope(
          theme: theme,
          child: Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) => Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 40, right: 24),
                    child: LiquidGlassCircleButton(
                      label: '更多操作',
                      icon: ToolGlyphKind.moreVertical,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final buttonRect = tester.getRect(find.byType(LiquidGlassCircleButton));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(buttonRect.center);
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 80));

    final tooltipText = find.text('更多操作');
    expect(tooltipText, findsOneWidget);
    final tooltipGlass = find.ancestor(
      of: tooltipText,
      matching: find.byType(LiquidGlassSurface),
    );
    expect(tooltipGlass, findsOneWidget);
    expect(
      find.ancestor(of: tooltipGlass, matching: find.byType(FadeTransition)),
      findsNothing,
    );
    expect(
      find.descendant(of: tooltipGlass, matching: find.byType(FadeTransition)),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'backup space dialog stays bounded with pinned actions and zero overflow',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const theme = YpmTheme(
      palette: PrismPalette.obsidianDark,
      liquidGlass: LiquidGlassLevel.ultra,
    );
    final rows = [
      for (var i = 0; i < 18; i++)
        BackupInventoryRow(
          id: i == 0 ? 'snap-1796791853' : 'snap-${1796791853 + i * 60}-$i',
          bytes: 1126.4 + i * 256.0,
          count: i + 1,
          protection: i % 3 == 0 ? '存在不完整快照，暂不清理' : null,
        ),
    ];
    final selected = <String>{};

    BuildContext? hostContext;
    await tester.pumpWidget(
      YpmThemeScope(
        theme: theme,
        child: WidgetsApp(
          color: theme.accentColor,
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, __) => builder(context),
          ),
          home: Builder(
            builder: (context) {
              hostContext = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    final dialogFuture = iconDialog<bool>(
      hostContext!,
      '备份空间',
      (route, t) => StatefulBuilder(
        builder: (_, update) => buildBackupSpaceDialogBody(
          route: route,
          theme: t,
          rows: rows,
          selected: selected,
          update: update,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('共 18 份备份'), findsOneWidget);
    expect(find.textContaining('存在不完整快照，暂不清理'), findsWidgets);

    // Pinned bottom actions remain strictly inside the 460x751 window.
    final closeRect = tester.getRect(find.text('关闭'));
    final cleanRect = tester.getRect(find.text('清理所选'));
    expect(closeRect.bottom, lessThanOrEqualTo(751));
    expect(cleanRect.bottom, lessThanOrEqualTo(751));
    expect(cleanRect.right, lessThanOrEqualTo(460));

    // Selecting a non-protected row updates the summary count.
    await tester.tap(find.text('2 项'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已选 1 项'), findsOneWidget);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(await dialogFuture, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'showColorWheelPicker renders wheel, live hex pill, and returns chosen color',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final palette in [
      PrismPalette.obsidianDark,
      PrismPalette.daylightCrystal,
    ]) {
      final theme = YpmTheme(palette: palette);
      BuildContext? hostContext;
      await tester.pumpWidget(
        YpmThemeScope(
          theme: theme,
          child: WidgetsApp(
            color: theme.accentColor,
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: Builder(
              builder: (context) {
                hostContext = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );

      const initial = Color(0xFF00897B);
      final confirmFuture = showColorWheelPicker(
        hostContext!,
        initialColor: initial,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ColorWheelPicker), findsOneWidget);
      expect(find.text('调色板'), findsOneWidget);
      expect(find.text('#00897B'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('确定'), findsOneWidget);

      // Tap the live hex pill and type a new hex color.
      await tester.tap(find.text('#00897B'));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), '#FF5722');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('#FF5722'), findsOneWidget);

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();
      expect(await confirmFuture, const Color(0xFFFF5722));
      expect(tester.takeException(), isNull);

      // Verify cancel returns null.
      final cancelFuture = showColorWheelPicker(
        hostContext!,
        initialColor: initial,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(await cancelFuture, isNull);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'ThemeSettingsPage tri-tone swatches support preset, custom swatch, and reset',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = AppController()..shortcutLoading = false;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => YpmThemeScope(
          theme: controller.theme,
          child: WidgetsApp(
            color: controller.theme.accentColor,
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: ThemeSettingsPage(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('主题色彩'), 220,
        scrollable: scrollable);
    await tester.pump();

    expect(find.text('鲜明主题'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '壁纸取色',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '添加自定义颜色',
      ),
      findsOneWidget,
    );

    // Select a curated preset swatch.
    final emeraldSwatch = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == YpmAccent.emerald.label,
    );
    await tester.scrollUntilVisible(emeraldSwatch, 120, scrollable: scrollable);
    await tester.tap(emeraldSwatch);
    await tester.pump();
    expect(controller.accent, YpmAccent.emerald);
    expect(controller.customAccentArgb, isNull);

    // Add a custom swatch and verify right-click removes it.
    controller.selectCustomAccent(const Color(0xFF00897B),
        saveToSwatches: true);
    await tester.pump();
    final customSwatch = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == '#00897B',
    );
    await tester.scrollUntilVisible(customSwatch, 120, scrollable: scrollable);
    expect(customSwatch, findsOneWidget);
    await tester.tap(customSwatch, buttons: kSecondaryMouseButton);
    await tester.pump();
    expect(controller.customAccentSwatches, isEmpty);

    // Reset button restores default sky vibrant accent.
    final resetButton = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == '重置主题色彩',
    );
    await tester.ensureVisible(resetButton);
    await tester.pumpAndSettle();
    await tester.tap(resetButton);
    await tester.pump();
    expect(controller.accent, YpmAccent.sky);
    expect(controller.accentStyle, AccentStyle.vibrant);
    expect(controller.customAccentArgb, isNull);
    expect(controller.useDynamicWallpaperAccent, isFalse);
    expect(tester.takeException(), isNull);
  });

  test('curatedAccents exposes 7 core presets including vivid 大正红', () {
    expect(YpmTheme.curatedAccents, const <YpmAccent>[
      YpmAccent.obsidian,
      YpmAccent.sky,
      YpmAccent.emerald,
      YpmAccent.red,
      YpmAccent.violet,
      YpmAccent.amber,
      YpmAccent.slate,
    ]);
    expect(YpmAccent.red.label, '大正红');

    const lightRedTheme = YpmTheme(
      palette: PrismPalette.daylightCrystal,
      accent: YpmAccent.red,
    );
    const darkRedTheme = YpmTheme(
      palette: PrismPalette.obsidianDark,
      accent: YpmAccent.red,
    );
    expect(lightRedTheme.accentColor, const Color(0xFFDC1C28));
    expect(darkRedTheme.accentColor, const Color(0xFFEE2737));
    expect(lightRedTheme.accentInk, const Color(0xFFFFFFFF));
    expect(darkRedTheme.accentInk, const Color(0xFFFFFFFF));

    for (final dark in [false, true]) {
      final triTone = accentTriToneForPreset(YpmAccent.red, dark: dark);
      expect(contrastInkFor(triTone.primary), const Color(0xFFFFFFFF));
      final hsl = HSLColor.fromColor(triTone.primary);
      expect(hsl.saturation, greaterThan(0.75));
      expect(hsl.lightness, lessThan(0.56));
    }
  });

  testWidgets(
      'DeskMintShell in batchMode keeps Positioned.fill(bottom: 0) behind FloatingDock',
      (tester) async {
    tester.view.physicalSize = const Size(460, 751);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = AppController()
      ..roundedRail = true
      ..shortcutLoading = false;
    for (var i = 0; i < 12; i++) {
      controller.shortcuts.add(
        ShortcutItem(
          id: 'desk:$i',
          name: 'App $i',
          folder: '桌面',
          status: ShortcutStatus.systemDefault,
          glyph: IconGlyph.code,
          bgStart: const Color(0xFF2563EB),
          bgEnd: const Color(0xFF1D4ED8),
        ),
      );
    }
    controller.enterBatchMode();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => YpmThemeScope(
          theme: controller.theme,
          child: WidgetsApp(
            color: controller.theme.accentColor,
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: DeskMintShell(controller: controller),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(controller.batchMode, isTrue);
    expect(controller.showDock, isTrue);

    final insetFinder = find.byType(BottomNavigationInset);
    expect(insetFinder, findsOneWidget);
    final insetWidget = tester.widget<BottomNavigationInset>(insetFinder);
    expect(insetWidget.height, greaterThan(78.0));

    final positionedFinder = find.ancestor(
      of: insetFinder,
      matching: find.byType(Positioned),
    );
    expect(positionedFinder, findsWidgets);
    final viewportPositioned =
        tester.widget<Positioned>(positionedFinder.first);
    expect(viewportPositioned.bottom, 0.0);

    // Library scroll view extends cleanly behind FloatingDock (not hard-clipped above it).
    final dockRect = tester.getRect(find.byType(FloatingDock));
    final scrollRect = tester.getRect(find.byType(Scrollable).first);
    expect(scrollRect.bottom, greaterThan(dockRect.top));
  });
}

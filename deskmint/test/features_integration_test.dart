import 'dart:typed_data';

import 'package:deskmint/models/shortcut_item.dart';
import 'package:deskmint/pages/guard_page.dart';
import 'package:deskmint/pages/studio_page.dart';
import 'package:deskmint/services/icon_smart_trim.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:deskmint/theme/ypm_theme.dart';
import 'package:deskmint/widgets/icon_badge.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapTestApp(
  AppController controller,
  Widget Function() buildHome, {
  double textScale = 1.0,
}) {
  return AnimatedBuilder(
    animation: controller,
    builder: (context, _) => YpmThemeScope(
      theme: controller.theme,
      child: WidgetsApp(
        color: controller.theme.accentColor,
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: DefaultTextStyle(
            style: controller.theme.body(),
            textHeightBehavior: YpmTheme.textHeightBehavior,
            child: ColoredBox(
              color: controller.theme.ground,
              child: inner!,
            ),
          ),
        ),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, __) => builder(context),
        ),
        home: AnimatedBuilder(
          animation: controller,
          builder: (context, _) => buildHome(),
        ),
      ),
    ),
  );
}

Future<Uint8List> _makeWhiteBorderPng() async {
  const size = 48;
  final rgba = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final off = (y * size + x) * 4;
      final inside = x >= 12 && x < 36 && y >= 12 && y < 36;
      rgba[off] = inside ? 37 : 255;
      rgba[off + 1] = inside ? 99 : 255;
      rgba[off + 2] = inside ? 235 : 255;
      rgba[off + 3] = 255;
    }
  }
  return encodeRgbaToPng(rgba, size, size);
}

void main() {
  tearDown(clearSmartTrimCache);

  group('ShortcutItem stylePreset + smartTrim undo/redo & sync', () {
    test('setStylePreset, toggleSmartTrim, useOriginalArtwork sync, undo/redo',
        () {
      final controller = AppController();
      addTearDown(controller.dispose);
      controller.openStandaloneStudio();
      final item = controller.selected!;

      expect(controller.sourceTab, 'iTunes');
      expect(item.stylePreset, StudioStylePreset.classic);
      expect(item.useOriginalArtwork, isFalse);
      expect(item.smartTrim, isFalse);

      // Switching to Liquid Glass keeps useOriginalArtwork false.
      controller.setStylePreset(StudioStylePreset.liquidGlass);
      expect(item.stylePreset, StudioStylePreset.liquidGlass);
      expect(item.useOriginalArtwork, isFalse);
      expect(controller.undoStack, hasLength(1));

      // Enabling Smart Trim records an undo snapshot.
      controller.toggleSmartTrim();
      expect(item.smartTrim, isTrue);
      expect(controller.undoStack, hasLength(2));

      // Switching to Original automatically sets useOriginalArtwork = true.
      controller.setStylePreset(StudioStylePreset.original);
      expect(item.stylePreset, StudioStylePreset.original);
      expect(item.useOriginalArtwork, isTrue);
      expect(item.smartTrim, isTrue);

      // Switching back to Dark automatically clears useOriginalArtwork.
      controller.setStylePreset(StudioStylePreset.dark);
      expect(item.stylePreset, StudioStylePreset.dark);
      expect(item.useOriginalArtwork, isFalse);

      // Undo chain unwinds Dark -> Original -> LiquidGlass(smartTrim=true) -> LiquidGlass(smartTrim=false) -> Classic.
      controller.undo();
      expect(item.stylePreset, StudioStylePreset.original);
      expect(item.useOriginalArtwork, isTrue);
      expect(item.smartTrim, isTrue);

      controller.undo();
      expect(item.stylePreset, StudioStylePreset.liquidGlass);
      expect(item.useOriginalArtwork, isFalse);
      expect(item.smartTrim, isTrue);

      controller.undo();
      expect(item.stylePreset, StudioStylePreset.liquidGlass);
      expect(item.smartTrim, isFalse);

      controller.undo();
      expect(item.stylePreset, StudioStylePreset.classic);
      expect(item.useOriginalArtwork, isFalse);
      expect(item.smartTrim, isFalse);

      // Redo restores step-by-step cleanly.
      controller.redo();
      expect(item.stylePreset, StudioStylePreset.liquidGlass);
      expect(item.smartTrim, isFalse);

      controller.redo();
      expect(item.smartTrim, isTrue);

      controller.redo();
      expect(item.stylePreset, StudioStylePreset.original);
      expect(item.useOriginalArtwork, isTrue);

      // setOriginalArtwork keeps stylePreset in sync both ways.
      controller.setOriginalArtwork(false);
      expect(item.useOriginalArtwork, isFalse);
      expect(item.stylePreset, StudioStylePreset.classic);

      controller.setOriginalArtwork(true);
      expect(item.useOriginalArtwork, isTrue);
      expect(item.stylePreset, StudioStylePreset.original);

      // previewItunesArtwork keeps stylePreset == original and useOriginalArtwork == true.
      controller.setStylePreset(StudioStylePreset.skeuo);
      controller.previewItunesArtwork(item.id, Uint8List.fromList([1, 2, 3]));
      expect(item.useOriginalArtwork, isTrue);
      expect(item.stylePreset, StudioStylePreset.original);

      // Legacy source tab name normalizes to 'iTunes'.
      controller.setSourceTab('在线图标');
      expect(controller.sourceTab, 'iTunes');
    });

    test('snapshotState/restoreState preserves preset & legacy snapshots', () {
      final item = ShortcutItem(
        id: 'test:1',
        name: 'Sample',
        folder: '桌面',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.spark,
        bgStart: const Color(0xFF111827),
        bgEnd: const Color(0xFF1F2937),
        stylePreset: StudioStylePreset.skeuo,
        smartTrim: true,
      );
      final snap = item.snapshotState();
      expect(snap['stylePreset'], StudioStylePreset.skeuo);
      expect(snap['smartTrim'], isTrue);
      expect(snap['useOriginalArtwork'], isFalse);

      final clone = ShortcutItem(
        id: 'test:2',
        name: 'Clone',
        folder: '桌面',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.doc,
        bgStart: const Color(0xFF000000),
        bgEnd: const Color(0xFF000000),
      )..restoreState(snap);
      expect(clone.stylePreset, StudioStylePreset.skeuo);
      expect(clone.smartTrim, isTrue);
      expect(clone.useOriginalArtwork, isFalse);

      // Legacy snapshot without stylePreset/smartTrim falls back safely.
      final legacySnap = Map<String, dynamic>.from(snap)
        ..remove('stylePreset')
        ..remove('smartTrim')
        ..['useOriginalArtwork'] = true;
      clone.restoreState(legacySnap);
      expect(clone.useOriginalArtwork, isTrue);
      expect(clone.stylePreset, StudioStylePreset.original);
      expect(clone.smartTrim, isFalse);
    });
  });

  group('.url shortcut path support in AppController', () {
    test('accepts .url alongside .lnk across exclusion, selection, and sync',
        () async {
      expect(isSupportedShortcutPath(r'C:\Desktop\App.lnk'), isTrue);
      expect(isSupportedShortcutPath(r'C:\Desktop\Game.URL'), isTrue);
      expect(isSupportedShortcutPath(r'C:\Desktop\Steam.url'), isTrue);
      expect(isSupportedShortcutPath(r'C:\Desktop\readme.txt'), isFalse);
      expect(isInternetShortcutPath(r'C:\Desktop\Steam.URL'), isTrue);
      expect(isInternetShortcutPath(r'C:\Desktop\App.lnk'), isFalse);

      final controller = AppController()..shortcutLoading = false;
      addTearDown(controller.dispose);

      const urlPath = r'C:\Users\Demo\Desktop\Cyberpunk 2077.url';
      const startUrlPath =
          r'C:\Users\Demo\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Cyberpunk 2077.url';
      final desktopGame = ShortcutItem(
        id: '桌面:${urlPath.toLowerCase()}',
        name: 'Cyberpunk 2077',
        folder: '桌面',
        shortcutPath: urlPath,
        launchIdentity: 'url:steam://rungameid/1091500',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.spark,
        bgStart: const Color(0xFF1E293B),
        bgEnd: const Color(0xFF0F172A),
      );
      final startMenuGame = ShortcutItem(
        id: '开始菜单:${startUrlPath.toLowerCase()}',
        name: 'Cyberpunk 2077',
        folder: '开始菜单',
        shortcutPath: startUrlPath,
        launchIdentity: 'url:steam://rungameid/1091500',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.spark,
        bgStart: const Color(0xFF1E293B),
        bgEnd: const Color(0xFF0F172A),
      );
      controller.shortcuts.addAll([desktopGame, startMenuGame]);

      expect(desktopGame.isInternetShortcut, isTrue);

      // Exclusion matches case-insensitively and across slash variants.
      expect(controller.isExcluded(urlPath), isFalse);
      controller.toggleExcluded(urlPath);
      expect(controller.isExcluded(urlPath), isTrue);
      expect(
        controller.isExcluded('c:/users/demo/desktop/cyberpunk 2077.URL'),
        isTrue,
      );
      controller.toggleExcluded('c:/users/demo/desktop/cyberpunk 2077.URL');
      expect(controller.isExcluded(urlPath), isFalse);

      // Filtering, editor selection, and batch selection work cleanly on .url.
      controller.setFolderFilter('桌面');
      controller.setSearch('Cyberpunk');
      expect(controller.filteredShortcuts, [desktopGame]);

      controller.openEditor(desktopGame.id);
      expect(controller.selected, same(desktopGame));
      controller.closeEditor();

      controller.enterBatchMode();
      controller.toggleBatchItem(desktopGame.id);
      expect(controller.batchSelectedIds, contains(desktopGame.id));

      // Existing Start Menu .url peer syncs via launchIdentity, while missing
      // Start Menu auto-creation stays disabled for .url shortcuts.
      controller.toggleCreateMissingStartMenu();
      expect(controller.canCreateStartMenu(desktopGame), isFalse);
      expect(controller.startMenuPeers(desktopGame).toList(), [startMenuGame]);
      expect(controller.canSyncStartMenu(desktopGame), isTrue);

      final report = await controller.writeIconRequests(
        [IconWrite(shortcut: urlPath, png: Uint8List(0))],
        sync: true,
        confirm: (rows) async {
          expect(rows.map((r) => (r.location, r.action, r.path)), [
            ('桌面', '更新', urlPath),
            ('开始菜单', '更新', startUrlPath),
          ]);
          return false;
        },
      );
      expect(report, isNull);
    });
  });

  group('StudioPage widget integration (light & dark themes)', () {
    testWidgets(
        'renders iTunes tab, 4 style presets (without Original/Smart Trim) & Edge PWA hint cleanly',
        (tester) async {
      final whiteBorderPng = (await tester.runAsync(_makeWhiteBorderPng))!;

      for (final (palette, size, scale) in [
        (PrismPalette.obsidianDark, const Size(980, 660), 1.0),
        (PrismPalette.daylightCrystal, const Size(460, 751), 1.2),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final controller = AppController()
          ..setPalette(palette)
          ..shortcutLoading = false;
        controller.standaloneIcon.artworkBytes = whiteBorderPng;
        controller.openStandaloneStudio();

        await tester.pumpWidget(
          _wrapTestApp(
            controller,
            () => StudioPage(controller: controller),
            textScale: scale,
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull);

        expect(find.text('iTunes'), findsOneWidget);
        expect(find.text('本地图片'), findsOneWidget);
        expect(find.text('提取 EXE'), findsOneWidget);
        expect(find.text('开源图标库'), findsNothing);
        expect(find.text('极简应用库'), findsNothing);
        expect(find.text('Steam 游戏'), findsNothing);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('风格预设'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('风格预设'), findsOneWidget);
        for (final preset in const [
          StudioStylePreset.classic,
          StudioStylePreset.liquidGlass,
        ]) {
          expect(find.text(preset.label), findsOneWidget);
        }
        expect(find.text('拟物高光'), findsNothing);
        expect(find.text('原图'), findsNothing);
        expect(find.text('智能去白边 / 防双底板'), findsNothing);
        expect(
          AppController.presets.map((p) => p.name).toList(),
          ['纯白', '柔白', '暗黑', '纯黑'],
        );

        // Switching to Liquid Glass swaps Classic color panel for refraction angle & glass tint controls.
        await tester.tap(find.text('液态玻璃'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          controller.selected!.stylePreset,
          StudioStylePreset.liquidGlass,
        );
        expect(controller.selected!.useOriginalArtwork, isFalse);
        expect(find.text('底板配色'), findsNothing);
        expect(find.textContaining('iOS 26'), findsNothing);
        expect(find.text('光线折射角度'), findsOneWidget);
        expect(find.text('光照强度'), findsOneWidget);
        expect(find.text('玻璃色调'), findsOneWidget);
        expect(find.text('左上光'), findsNothing);
        expect(find.text('右上光'), findsNothing);

        controller.updateSelected(glassLightIntensity: 0.9, recordUndo: true);
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.selected!.glassLightIntensity, closeTo(0.9, 1e-6));

        controller.undo();
        await tester.pump(const Duration(milliseconds: 100));
        expect(controller.selected!.glassLightIntensity, closeTo(0.65, 1e-6));
        expect(tester.takeException(), isNull);

        controller.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    test('Edge Web App virtual paths are recognized cleanly', () {
      const pwaPath = 'edge-pwa://www.youtube.com-54E21B02_pd8mbgmqs65xy!App';
      expect(isEdgeWebAppPath(pwaPath), isTrue);
      expect(isSupportedShortcutPath(pwaPath), isTrue);
      final item = ShortcutItem(
        id: '开始菜单:${pwaPath.toLowerCase()}',
        name: 'YouTube',
        folder: '开始菜单',
        shortcutPath: pwaPath,
        launchIdentity: 'aumid:www.youtube.com-54e21b02_pd8mbgmqs65xy!app',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.doc,
        bgStart: const Color(0xFF34343E),
        bgEnd: const Color(0xFF23232C),
      );
      expect(item.isEdgeWebApp, isTrue);
      expect(item.isInternetShortcut, isFalse);
    });

    testWidgets('IconBadge resolves Smart Trim smoothly without exceptions',
        (tester) async {
      final png = (await tester.runAsync(_makeWhiteBorderPng))!;
      final item = ShortcutItem(
        id: 'badge:1',
        name: 'Badge',
        folder: '桌面',
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.spark,
        bgStart: const Color(0xFF2563EB),
        bgEnd: const Color(0xFF1D4ED8),
        stylePreset: StudioStylePreset.liquidGlass,
        smartTrim: true,
      )..artworkBytes = png;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconBadge(
              item: item,
              size: 48,
              editing: true,
              checkerboard: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'IconBadge(editing: false) renders applied custom previewPng directly '
        'without a second plate or re-running Smart Trim', (tester) async {
      clearSmartTrimCache();
      final appliedPng = (await tester.runAsync(_makeWhiteBorderPng))!;
      final customItem = ShortcutItem(
        id: 'badge:applied-custom',
        name: 'Applied Custom',
        folder: '桌面',
        status: ShortcutStatus.custom,
        glyph: IconGlyph.spark,
        bgStart: const Color(0xFF2563EB),
        bgEnd: const Color(0xFF1D4ED8),
        stylePreset: StudioStylePreset.liquidGlass,
        smartTrim: true,
        previewPng: appliedPng,
      );
      expect(customItem.artworkBytes, isNull);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconBadge(
              item: customItem,
              size: 48,
              editing: false,
              stylePreset: StudioStylePreset.liquidGlass,
              smartTrim: true,
              shadow: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      // Must render raw previewPng directly: no plate CustomPaint, no squircle
      // ClipPath, and no Smart Trim pass invoked on the already-applied icon.
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, hasLength(1));
      final provider = images.single.image is ResizeImage
          ? (images.single.image as ResizeImage).imageProvider
          : images.single.image;
      expect(provider, isA<MemoryImage>());
      expect(
        identical((provider as MemoryImage).bytes, appliedPng),
        isTrue,
      );
      expect(find.byType(ClipPath), findsNothing);
      expect(find.byType(CustomPaint), findsNothing);
      expect(smartTrimCacheLength, 0);

      // Studio / editing preview continues rendering the selected style plate
      // + Smart Trim live.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconBadge(
              item: customItem,
              size: 48,
              editing: true,
              stylePreset: StudioStylePreset.liquidGlass,
              smartTrim: true,
              shadow: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(ClipPath), findsOneWidget);
      expect(find.byType(CustomPaint), findsOneWidget);
      expect(find.byType(ImageFiltered), findsOneWidget);

      // Turning shadow off removes the blurred foreground shadow layer cleanly.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconBadge(
              item: customItem,
              size: 48,
              editing: true,
              stylePreset: StudioStylePreset.liquidGlass,
              smartTrim: true,
              shadow: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(ClipPath), findsOneWidget);
      expect(find.byType(ImageFiltered), findsNothing);

      // Staged artworkBytes != null also renders live style plate even when
      // editing is false.
      customItem.artworkBytes = appliedPng;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IconBadge(
              item: customItem,
              size: 48,
              editing: false,
              stylePreset: StudioStylePreset.liquidGlass,
              smartTrim: true,
              shadow: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byType(ClipPath), findsOneWidget);
    });
  });

  group('GuardPage widget integration (inspection logs & desktop layouts)', () {
    testWidgets(
        'renders empty and populated sections cleanly in dark & light themes',
        (tester) async {
      final sampleHistory = GuardHistoryDto(
        lastCheckedAt: 1733745600,
        lastCheckedCount: 14,
        entries: const [
          GuardLogEntryDto(
            timestamp: 1733745600,
            manual: true,
            checked: 14,
            restored: 2,
            skipped: 0,
            failed: 0,
            details: ['已补回 Steam.url', '已补回 VSCode.lnk'],
          ),
          GuardLogEntryDto(
            timestamp: 1733745480,
            manual: false,
            checked: 14,
            restored: 0,
            skipped: 0,
            failed: 0,
            details: [],
          ),
          GuardLogEntryDto(
            timestamp: 1733745300,
            manual: false,
            checked: 14,
            restored: 0,
            skipped: 0,
            failed: 1,
            details: ['PublicApp.lnk 需要管理员权限'],
          ),
        ],
      );
      final sampleLayouts = List<DesktopLayoutSummary>.generate(
        5,
        (i) => DesktopLayoutSummary(
          id: 'layout_$i',
          name: '双屏工作区 ${i + 1}',
          resolution: '2560x1440 + 1920x1080',
          savedAt: '2026-12-09 18:0$i:00',
          itemCount: 18 + i,
        ),
      );

      for (final (palette, size, scale) in [
        (PrismPalette.obsidianDark, const Size(980, 660), 1.0),
        (PrismPalette.daylightCrystal, const Size(460, 751), 1.2),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final controller = AppController()..setPalette(palette);
        await tester.pumpWidget(
          _wrapTestApp(
            controller,
            () => GuardPage(
              controller: controller,
              loadOverlayStatus: () async => const OverlayStatus(
                arrow: false,
                shield: false,
                externalArrow: false,
                externalShield: false,
              ),
              loadGuardHistory: () async => sampleHistory,
              loadDesktopLayouts: () async => sampleLayouts,
            ),
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('巡检日志'),
          200,
          scrollable: scrollable,
        );
        expect(find.text('巡检日志'), findsOneWidget);
        expect(find.text('立即巡检'), findsOneWidget);
        expect(find.text('清空记录'), findsOneWidget);
        expect(find.text('手动'), findsOneWidget);
        expect(find.text('自动'), findsWidgets);
        expect(find.text('补回 2'), findsOneWidget);
        expect(find.text('失败 1'), findsOneWidget);
        expect(find.textContaining('已补回 Steam.url'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('桌面图标布局'),
          240,
          scrollable: scrollable,
        );
        expect(find.text('桌面图标布局'), findsOneWidget);
        expect(find.text('保存当前布局'), findsOneWidget);
        expect(find.text('双屏工作区 1'), findsOneWidget);
        expect(
          find.text('2560x1440 + 1920x1080 · 18 个图标 · 2026-12-09 18:00:00'),
          findsOneWidget,
        );
        expect(find.text('恢复'), findsWidgets);
        expect(find.text('删除'), findsWidgets);
        expect(tester.takeException(), isNull);

        controller.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    testWidgets(
        'interactive GuardPage flows: manual check, clear, save/restore/autoArrange/delete layout',
        (tester) async {
      tester.view.physicalSize = const Size(980, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final controller = AppController();
      addTearDown(controller.dispose);

      var history = const GuardHistoryDto(
        lastCheckedAt: null,
        lastCheckedCount: 0,
        entries: [],
      );
      final layouts = <DesktopLayoutSummary>[];
      var nextRestoreAutoArrange = false;

      await tester.pumpWidget(
        _wrapTestApp(
          controller,
          () => GuardPage(
            controller: controller,
            loadOverlayStatus: () async => const OverlayStatus(
              arrow: false,
              shield: false,
              externalArrow: false,
              externalShield: false,
            ),
            loadGuardHistory: () async => history,
            runManualGuardAction: () async {
              history = const GuardHistoryDto(
                lastCheckedAt: 1733745900,
                lastCheckedCount: 8,
                entries: [
                  GuardLogEntryDto(
                    timestamp: 1733745900,
                    manual: true,
                    checked: 8,
                    restored: 0,
                    skipped: 0,
                    failed: 0,
                    details: [],
                  ),
                ],
              );
              controller.notifyGuardHistoryChanged();
            },
            clearGuardHistoryAction: () async {
              history = const GuardHistoryDto(
                lastCheckedAt: null,
                lastCheckedCount: 0,
                entries: [],
              );
            },
            loadDesktopLayouts: () async => List.of(layouts),
            captureDesktopLayoutAction: (name) async {
              final created = DesktopLayoutSummary(
                id: 'layout_saved_1',
                name: name,
                resolution: '1920x1080',
                savedAt: '2026-12-09 19:00:00',
                itemCount: 12,
              );
              layouts.insert(0, created);
              return created;
            },
            restoreDesktopLayoutAction: (_) async => DesktopLayoutRestoreReport(
              restored: nextRestoreAutoArrange ? 0 : 11,
              matched: 11,
              total: 12,
              autoArrangeEnabled: nextRestoreAutoArrange,
            ),
            deleteDesktopLayoutAction: (id) async {
              layouts.removeWhere((e) => e.id == id);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('巡检日志'),
        200,
        scrollable: scrollable,
      );
      expect(find.text('上次巡检：尚未巡检'), findsOneWidget);
      expect(
        find.text('开启自动恢复或点击「立即巡检」后，巡检结果会记录在这里'),
        findsOneWidget,
      );

      // Run manual guard -> log appears immediately.
      await tester.tap(find.text('立即巡检'));
      await tester.pumpAndSettle();
      expect(find.text('手动'), findsOneWidget);
      expect(find.text('全部正常 · 检查 8 项'), findsOneWidget);

      // Clear log -> returns to empty state.
      await tester.tap(find.text('清空记录'));
      await tester.pumpAndSettle();
      expect(find.text('上次巡检：尚未巡检'), findsOneWidget);
      expect(controller.toastMessage, '已清空巡检记录');

      // Save desktop layout via dialog.
      await tester.scrollUntilVisible(
        find.text('保存当前布局'),
        200,
        scrollable: scrollable,
      );
      await tester.tap(find.text('保存当前布局'));
      await tester.pumpAndSettle();
      expect(find.text('保存桌面布局'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(layouts, hasLength(1));
      expect(
        controller.toastMessage,
        '已保存布局「${layouts.single.name}」（12 个图标）',
      );
      expect(find.text(layouts.single.name), findsOneWidget);

      // Restore layout normally -> shows restored count toast.
      await tester.tap(find.text('恢复'));
      await tester.pumpAndSettle();
      expect(controller.toastMessage, '已恢复 11/12 个桌面图标位置');

      // Restore layout when Windows auto-arrange is enabled -> shows warning dialog.
      nextRestoreAutoArrange = true;
      await tester.tap(find.text('恢复'));
      await tester.pumpAndSettle();
      expect(find.text('无法恢复桌面图标位置'), findsOneWidget);
      expect(find.textContaining('自动排列图标'), findsOneWidget);
      await tester.tap(find.text('知道了'));
      await tester.pumpAndSettle();

      // Delete layout -> confirm dialog -> removed from list.
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除桌面布局'), findsOneWidget);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(layouts, isEmpty);
      expect(find.text('删除'), findsNothing);

      // Flush showToast 2s timer cleanly before teardown.
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    });
  });
}

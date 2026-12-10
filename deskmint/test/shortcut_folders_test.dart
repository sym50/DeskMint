import 'dart:io';
import 'dart:typed_data';

import 'package:deskmint/models/shortcut_item.dart';
import 'package:deskmint/services/config_service.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:deskmint/theme/ypm_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing results ignore the saved location and search filters', () {
    final controller = AppController();
    addTearDown(controller.dispose);
    final item = ShortcutItem(
      id: 'missing',
      name: 'Missing App',
      folder: '开始菜单',
      shortcutPath: 'Missing App.lnk',
      status: ShortcutStatus.systemDefault,
      glyph: IconGlyph.doc,
      bgStart: const Color(0xFF000000),
      bgEnd: const Color(0xFF000000),
    );
    controller.shortcuts.add(item);
    controller.setFolderFilter('桌面');
    controller.setSearch('a different app');
    controller.missingTargets.add('missing app.lnk');

    controller.toggleMissingFilter();
    expect(controller.filteredShortcuts, [item]);

    controller.toggleMissingFilter();
    expect(controller.filteredShortcuts, isEmpty);
    expect(controller.folderFilter, '桌面');
    expect(controller.searchQuery, 'a different app');
  });

  test('confirmation lists the exact linked writes and skips before writing',
      () async {
    final controller = AppController();
    addTearDown(controller.dispose);
    ShortcutItem link(String name, String location, String identity) =>
        ShortcutItem(
            id: name,
            name: name,
            folder: location,
            shortcutPath: '$name.lnk',
            launchIdentity: identity,
            status: ShortcutStatus.systemDefault,
            glyph: IconGlyph.doc,
            bgStart: const Color(0xFF000000),
            bgEnd: const Color(0xFF000000));
    controller.shortcuts.addAll([
      link('Desktop', '桌面', 'app.exe'),
      link('Pinned', '任务栏', 'app.exe'),
      link('Unrelated', '开始菜单', 'other.exe'),
    ]);
    final report = await controller.writeIconRequests(
      [IconWrite(shortcut: 'Desktop.lnk', png: Uint8List(0))],
      sync: true,
      confirm: (rows) async {
        expect(rows.map((row) => (row.location, row.action, row.name)), [
          ('桌面', '更新', 'Desktop'),
          ('开始菜单', '未匹配', 'Desktop'),
        ]);
        return false;
      },
    );
    expect(report, isNull);
  });

  test('desktop sync writes only matching Start menu shortcuts', () {
    final controller = AppController();
    addTearDown(controller.dispose);
    ShortcutItem shortcut(String path, String folder, String identity) =>
        ShortcutItem(
            id: path,
            name: 'Same display name',
            folder: folder,
            shortcutPath: path,
            launchIdentity: identity,
            status: ShortcutStatus.systemDefault,
            glyph: IconGlyph.doc,
            bgStart: const Color(0xFF111111),
            bgEnd: const Color(0xFF222222));
    final desktop = shortcut('desktop.lnk', '桌面', 'app.exe\n');
    final start = shortcut('start.lnk', '开始菜单', 'app.exe\n');
    controller.shortcuts.addAll([
      desktop,
      start,
      shortcut('other-profile.lnk', '开始菜单', 'app.exe\n--profile 2'),
      shortcut('pinned.lnk', '任务栏', 'app.exe\n'),
      shortcut('pinned-other.lnk', '任务栏', 'app.exe\n--profile 2'),
    ]);
    final png = Uint8List.fromList([1]);
    final requests = [IconWrite(shortcut: desktop.shortcutPath!, png: png)];
    controller.addStartMenuWrites(requests);
    expect(requests.map((r) => r.shortcut), ['desktop.lnk', 'start.lnk']);
    expect(requests.last.png, same(png));
    expect(controller.canCreateStartMenu(desktop), isFalse);
    controller.toggleCreateMissingStartMenu();
    expect(controller.canCreateStartMenu(desktop), isTrue);
    expect(controller.canCreateStartMenu(start), isFalse);
    const packaged = 'app:openai.codex_2p2nqsd0c76g0!app\n';
    final storeApp = shortcut('ChatGPT.lnk', '桌面', packaged);
    expect(controller.canCreateStartMenu(storeApp), isFalse);
    expect(controller.canSyncStartMenu(storeApp), isFalse);
    controller.addStartMenuWrites(requests);
    expect(requests, hasLength(2));
  });

  test('custom folders survive an actual config save and reload', () {
    final temporary = Directory.systemTemp.createTempSync('deskmint-folders-');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final folder = Directory.fromUri(temporary.uri.resolve('测试文件夹/'))
      ..createSync();
    final config = File.fromUri(temporary.uri.resolve('config.json'));

    final controller = AppController();
    addTearDown(controller.dispose);
    controller.restoreShortcutFolders([
      folder.path,
      '${folder.path}${Platform.pathSeparator}',
      'relative',
    ]);
    expect(controller.shortcutFolders, hasLength(1));
    DeskMintConfigService.saveNow(controller, destination: config);

    final restored = AppController();
    addTearDown(restored.dispose);
    DeskMintConfigService.loadInto(restored, source: config);
    expect(restored.shortcutFolders, controller.shortcutFolders);
    expect(restored.shortcuts.single.name, '测试文件夹');
    expect(restored.editingId, isNull);
  });

  test('the icon pack workflow returns to the library', () {
    final controller = AppController();
    addTearDown(controller.dispose);
    controller.openStandaloneStudio();
    controller.setPage(NavPage.iconPack);
    expect(controller.editingId, isNull);
    expect(controller.activePage, NavPage.iconPack);
    controller.setPage(NavPage.library);
    expect(controller.activePage, NavPage.library);
  });

  test('custom font selection updates theme and survives config save/reload',
      () {
    final temporary = Directory.systemTemp.createTempSync('deskmint-font-');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final config = File.fromUri(temporary.uri.resolve('config.json'));

    final controller = AppController();
    addTearDown(controller.dispose);
    expect(controller.theme.text().fontFamily, 'Microsoft YaHei UI');
    expect(controller.theme.text().fontFamilyFallback!.first,
        'Microsoft YaHei UI');
    expect(controller.theme.pageTitle().fontFamily, 'Microsoft YaHei UI');

    controller.customFontFamily = 'Segoe UI';
    controller.customFontFilePath = r'C:\Windows\Fonts\segoeui.ttf';
    expect(controller.theme.text().fontFamily, 'Segoe UI');

    DeskMintConfigService.saveNow(controller, destination: config);
    final restored = AppController();
    addTearDown(restored.dispose);
    DeskMintConfigService.loadInto(restored, source: config);
    expect(restored.customFontFamily, 'Segoe UI');
    expect(restored.customFontFilePath, r'C:\Windows\Fonts\segoeui.ttf');
    expect(
        restored.theme.text().fontFamilyFallback!.first, 'Microsoft YaHei UI');
  });

  test('auto-clean broken shortcuts option defaults off and persists cleanly',
      () {
    final temporary = Directory.systemTemp.createTempSync('deskmint-clean-');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final config = File.fromUri(temporary.uri.resolve('config.json'));

    final controller = AppController();
    addTearDown(controller.dispose);
    expect(controller.autoCleanBrokenShortcuts, isFalse);

    controller.autoCleanBrokenShortcuts = true;
    DeskMintConfigService.saveNow(controller, destination: config);

    final restored = AppController();
    addTearDown(restored.dispose);
    DeskMintConfigService.loadInto(restored, source: config);
    expect(restored.autoCleanBrokenShortcuts, isTrue);
  });

  test('liquid glass, sidebarBlur, and accentStyle persist via config', () {
    final temporary = Directory.systemTemp.createTempSync('deskmint-glass-');
    addTearDown(() => temporary.deleteSync(recursive: true));
    final config = File.fromUri(temporary.uri.resolve('config.json'));

    final controller = AppController()
      ..setLiquidGlass(LiquidGlassLevel.standard)
      ..toggleSidebarBlur()
      ..setAccentStyle(AccentStyle.expressive);
    addTearDown(controller.dispose);
    DeskMintConfigService.saveNow(controller, destination: config);

    final restored = AppController();
    addTearDown(restored.dispose);
    DeskMintConfigService.loadInto(restored, source: config);
    expect(restored.liquidGlass, LiquidGlassLevel.standard);
    expect(restored.sidebarBlur, isFalse);
    expect(restored.accentStyle, AccentStyle.expressive);
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:deskmint/src/rust/frb_generated.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:deskmint/src/rust/shortcut_scan.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final isolated = Platform.environment['DESKMINT_TEST_ISOLATION'];

  test('native icon write, snapshot restore, and folder icon in isolation',
      () async {
    expect(Platform.environment['LOCALAPPDATA'], isolated);
    final fixture = await Directory.systemTemp.createTemp('deskmint-write-');
    addTearDown(() async {
      final folder = Directory.fromUri(fixture.uri.resolve('Folder/'));
      if (await folder.exists()) {
        await Process.run('powershell.exe', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'[IO.File]::SetAttributes($env:DESKMINT_TEST_FOLDER, [IO.FileAttributes]::Directory)',
        ], environment: {
          'DESKMINT_TEST_FOLDER': folder.path
        });
        for (final name in ['desktop.ini', '.deskmint_folder.ico']) {
          final file = File.fromUri(folder.uri.resolve(name));
          if (await file.exists()) {
            await Process.run('attrib.exe', ['-R', '-H', '-S', file.path]);
          }
        }
      }
      await fixture.delete(recursive: true);
    });
    final link = File.fromUri(fixture.uri.resolve('Demo.lnk'));
    final ps = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'''
      $ErrorActionPreference = 'Stop'
      $shell = New-Object -ComObject WScript.Shell
      $link = $shell.CreateShortcut($env:DESKMINT_TEST_LINK)
      $link.TargetPath = $env:ComSpec
      $link.IconLocation = "$env:WINDIR\System32\shell32.dll,3"
      $link.Save()
      ''',
    ], environment: {
      'DESKMINT_TEST_LINK': link.path
    });
    expect(ps.exitCode, 0, reason: '${ps.stderr}');
    Future<String> iconLocation() async {
      final result = await Process.run('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        r'''
        $shell = New-Object -ComObject WScript.Shell
        $shell.CreateShortcut($env:DESKMINT_TEST_LINK).IconLocation
        ''',
      ], environment: {
        'DESKMINT_TEST_LINK': link.path
      });
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return (result.stdout as String).trim().toLowerCase();
    }

    final original = await iconLocation();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFF44AA88), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(32, 32);
    final pngData = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    final png = Uint8List.view(
        pngData.buffer, pngData.offsetInBytes, pngData.lengthInBytes);
    image.dispose();
    picture.dispose();

    final dll =
        File('rust/target/x86_64-pc-windows-msvc/release/deskmint_native.dll');
    await RustLib.init(
        externalLibrary: ExternalLibrary.open(dll.absolute.path));
    final before = await readStudioArtwork(path: link.path);
    expect(before.original, isNotEmpty);
    expect(before.current, before.original);
    final report = await applyIconPlan(
        request: ApplyPlanRequest(
            icons: [IconWrite(shortcut: link.path, png: png)],
            copies: [],
            syncStartMenu: false,
            refreshTaskbar: false,
            confirmed: true));
    expect(report.errors, isEmpty);
    expect(report.succeeded, 1);
    expect(await iconLocation(), contains('deskmint\\icons\\demo.ico,0'));
    final after = await readStudioArtwork(path: link.path);
    expect(after.original, before.original);
    expect(after.current, isNot(before.current));
    final snapshot = (await iconSnapshots()).single;
    expect(snapshot.count, 1);
    final restored = await recoverIcons(
        action: 'snapshot', value: snapshot.id, excluded: []);
    expect(restored.errors, isEmpty);
    expect(await iconLocation(), original);

    final defaultLink = File.fromUri(fixture.uri.resolve('Default.lnk'));
    final createDefault = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'''
      $ErrorActionPreference = 'Stop'
      $shell = New-Object -ComObject WScript.Shell
      $link = $shell.CreateShortcut($env:DESKMINT_TEST_LINK)
      $link.TargetPath = $env:ComSpec
      $link.Save()
      ''',
    ], environment: {
      'DESKMINT_TEST_LINK': defaultLink.path
    });
    expect(createDefault.exitCode, 0, reason: '${createDefault.stderr}');
    expect(
        (await applyIconPlan(
                request: ApplyPlanRequest(
                    icons: [IconWrite(shortcut: defaultLink.path, png: png)],
                    copies: [],
                    syncStartMenu: false,
                    refreshTaskbar: false,
                    confirmed: true)))
            .succeeded,
        1);
    // Simulate packaged-app snapshots, which can lack a filesystem target.
    final snapshots = Directory('$isolated/DeskMint/snapshots');
    for (final file in snapshots.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('manifest.json')) continue;
      final manifest = jsonDecode(await file.readAsString()) as Map;
      for (final entry in manifest['entries'] as List) {
        if (entry['lnk_path'] != defaultLink.path) continue;
        entry['target_path'] = '';
        await file.writeAsString(jsonEncode(manifest));
      }
    }
    final restoredDefault = await recoverIcons(
        action: 'one', value: defaultLink.path, excluded: []);
    expect(restoredDefault.errors, isEmpty);
    expect(restoredDefault.succeeded, 1);
    final defaultIcon = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      r'''
      $shell = New-Object -ComObject WScript.Shell
      $shell.CreateShortcut($env:DESKMINT_TEST_LINK).IconLocation
      ''',
    ], environment: {
      'DESKMINT_TEST_LINK': defaultLink.path
    });
    expect(defaultIcon.exitCode, 0);
    expect((defaultIcon.stdout as String).trim(), ',0');

    final removed = File.fromUri(fixture.uri.resolve('Removed.url'));
    final target = File.fromUri(fixture.uri.resolve('Removed.exe'));
    await target.writeAsBytes([0]);
    await removed.writeAsString('[InternetShortcut]\r\nURL=${target.path}\r\n');
    final capture = await recoverIcons(
        action: 'save_current',
        value: jsonEncode([removed.path]),
        excluded: []);
    expect(capture.succeeded, 1);
    await removed.delete();
    await target.delete();
    final restoreRemoved =
        await recoverIcons(action: 'reapply', value: '', excluded: []);
    expect(restoreRemoved.skipped, 1);
    expect(await removed.exists(), isFalse);
    final residue = await recoverIcons(
        action: 'residue_preview', value: '[]', excluded: []);
    expect(residue.succeeded, 1);
    final cleaned =
        await recoverIcons(action: 'residue_clean', value: '[]', excluded: []);
    expect(cleaned.succeeded, 1);
    expect(
        (await recoverIcons(
                action: 'residue_preview', value: '[]', excluded: []))
            .succeeded,
        0);

    final folder =
        await Directory.fromUri(fixture.uri.resolve('Folder/')).create();
    await writeFolderIcon(path: folder.path, png: png);
    final ini = File.fromUri(folder.uri.resolve('desktop.ini'));
    expect(await ini.exists(), isTrue);
    final folderIcon = File.fromUri(folder.uri.resolve('.deskmint_folder.ico'));
    expect(await folderIcon.exists(), isTrue);
    await writeFolderIcon(path: folder.path, png: png);
    final unrelated =
        await Directory.fromUri(fixture.uri.resolve('Existing/')).create();
    final otherIni = File.fromUri(unrelated.uri.resolve('desktop.ini'));
    await otherIni.writeAsString('existing setup', encoding: utf8);
    await expectLater(
        writeFolderIcon(path: unrelated.path, png: png), throwsA(anything));
    expect(await otherIni.readAsString(), 'existing setup');
  },
      skip: !Platform.isWindows || isolated == null,
      timeout: const Timeout(Duration(minutes: 2)));
}

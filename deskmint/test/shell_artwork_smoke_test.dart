import 'dart:io';

import 'package:deskmint/src/rust/frb_generated.dart';
import 'package:deskmint/src/rust/shortcut_scan.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final shortcut = Platform.environment['DESKMINT_SHELL_SMOKE_LINK'];
  test('reads the default shell artwork without changing the shortcut',
      () async {
    final file = File(shortcut!);
    final before = await file.readAsBytes();
    final dll =
        File('rust/target/x86_64-pc-windows-msvc/release/deskmint_native.dll');
    await RustLib.init(
        externalLibrary: ExternalLibrary.open(dll.absolute.path));
    final artwork = await readStudioArtwork(path: shortcut);
    expect(artwork.current, isNotEmpty);
    expect(artwork.original, isNotEmpty);
    final matches = (await scanShortcuts(folders: [file.parent.path]))
        .where((item) => item.lnkPath.toLowerCase() == shortcut.toLowerCase());
    expect(matches.any((item) => item.previewPng.isNotEmpty), isTrue);
    final expectedIdentity = Platform.environment['DESKMINT_SHELL_SMOKE_ID'];
    if (expectedIdentity != null) {
      expect(matches.map((item) => item.launchIdentity?.split('\n').first),
          contains(expectedIdentity));
    }
    expect(await file.readAsBytes(), before);
  }, skip: !Platform.isWindows || shortcut == null);
}

import 'dart:convert';
import 'dart:io';

import 'package:deskmint/services/skeuo_pack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matches package IDs and known names without guessing ambiguous names',
      () async {
    final root = await Directory.systemTemp.createTemp('deskmint-pack-');
    addTearDown(() => root.delete(recursive: true));
    final drawable =
        await Directory.fromUri(root.uri.resolve('drawable/')).create();
    for (final id in [
      'com.openai.chatgpt',
      'com.tencent.mobileqq',
      'com.tencent.qqmusic',
      'one.app',
      'two.app'
    ]) {
      await File.fromUri(drawable.uri.resolve('$id.png')).create();
    }
    await File.fromUri(root.uri.resolve('catalog.json'))
        .writeAsString(jsonEncode({
      'apps': {
        for (final id in ['one.app', 'two.app'])
          id: {
            'primary': id,
            'name': 'Shared',
            'packages': [id]
          },
      },
    }));
    final pack = await SkeuoPack.load(root.path);
    expect(pack.match('com.openai.chatgpt')?.id, 'com.openai.chatgpt');
    expect(pack.match('ChatGPT')?.id, 'com.openai.chatgpt');
    expect(pack.match('QQ 音乐')?.id, 'com.tencent.qqmusic');
    expect(pack.match('Shared'), isNull);
    expect(pack.match('Unrelated'), isNull);
    expect(pack.search('Shared').map((icon) => icon.id),
        unorderedEquals(['one.app', 'two.app']));
  });
}

import 'dart:convert';
import 'dart:io';

class SkeuoIcon {
  const SkeuoIcon(this.id, this.name, this.file);
  final String id;
  final String name;
  final File file;
}

class SkeuoPack {
  SkeuoPack._(this.icons, this._names);
  final Map<String, SkeuoIcon> icons;
  final Map<String, Set<SkeuoIcon>> _names;

  static String _normalize(String value) => value
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'\.(exe|lnk)$'), '')
      .replaceAll(RegExp(r'[\s_-]+'), '');

  static Future<SkeuoPack> load(String path) async {
    final root = Directory(path);
    final nested = Directory.fromUri(root.uri.resolve('drawable/'));
    final hasNested = await nested.exists();
    final drawable = hasNested ? nested : root;
    final files = <String, SkeuoIcon>{};
    await for (final entry in drawable.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!name.toLowerCase().endsWith('.png')) continue;
      final id = name.substring(0, name.length - 4);
      files[id.toLowerCase()] = SkeuoIcon(id, id, entry);
    }
    if (files.isEmpty) throw const FormatException('文件夹里没有 PNG 图标');

    final names = <String, Set<SkeuoIcon>>{};
    void add(String name, SkeuoIcon icon) {
      final key = _normalize(name);
      if (key.isNotEmpty) names.putIfAbsent(key, () => {}).add(icon);
    }

    final catalog = File.fromUri(
        (hasNested ? root.uri : root.parent.uri).resolve('catalog.json'));
    if (await catalog.exists() && await catalog.length() <= 16 * 1024 * 1024) {
      try {
        final data = jsonDecode(await catalog.readAsString());
        final apps = data is Map ? data['apps'] : null;
        if (apps is Map) {
          for (final entry in apps.entries) {
            if (entry.value is! Map) continue;
            final app = entry.value as Map;
            final primary = app['primary'];
            if (primary is! String) continue;
            final id = primary.toLowerCase();
            final file = files[id];
            if (file == null) continue;
            final label = app['name'];
            if (file.name == file.id && label is String && label.isNotEmpty) {
              files[id] = SkeuoIcon(file.id, label, file.file);
            }
            final icon = files[id]!;
            if (label is String) add(label, icon);
            for (final key in ['aliases', 'packages']) {
              final values = app[key];
              if (values is List) {
                for (final value in values.whereType<String>()) {
                  add(value, icon);
                }
              }
            }
          }
        }
      } on FormatException {
        // An invalid catalog still allows exact filenames and built-in aliases.
      }
    }
    const aliases = {
      'ChatGPT': 'com.openai.chatgpt',
      'Chrome': 'com.android.chrome',
      'Google Chrome': 'com.android.chrome',
      'Microsoft Edge': 'com.microsoft.emmx',
      'Firefox': 'org.mozilla.firefox',
      '微信': 'com.tencent.mm',
      'WeChat': 'com.tencent.mm',
      '企业微信': 'com.tencent.wework',
      'QQ': 'com.tencent.mobileqq',
      'QQ音乐': 'com.tencent.qqmusic',
      '网易云音乐': 'com.netease.cloudmusic',
      '哔哩哔哩': 'tv.danmaku.bili',
      'Spotify': 'com.spotify.music',
      'Telegram': 'org.telegram.messenger',
    };
    for (final entry in aliases.entries) {
      final icon = files[entry.value];
      if (icon != null) names[_normalize(entry.key)] = {icon};
    }
    return SkeuoPack._(files, names);
  }

  SkeuoIcon? match(String shortcutName) {
    final key = _normalize(shortcutName);
    final exactPackage = icons[shortcutName.trim().toLowerCase()];
    if (exactPackage != null) return exactPackage;
    final hits = _names[key];
    return hits?.length == 1 ? hits!.single : null;
  }

  Iterable<SkeuoIcon> search(String query) {
    final key = _normalize(query);
    if (key.isEmpty) return const [];
    return {
      for (final icon in icons.values)
        if (_normalize(icon.id).contains(key)) icon,
      for (final entry in _names.entries)
        if (entry.key.contains(key)) ...entry.value,
    }.take(60);
  }
}

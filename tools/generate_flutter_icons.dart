// Generates exact Flutter Path builders from vendored Lucide 0.468.0 (ISC) SVGs.
// Run with: dart tools/generate_flutter_icons.dart
// Source/license: assets/lucide (ISC).

import 'dart:io';

void main() {
  final scriptFile = File.fromUri(Platform.script);
  final root = scriptFile.parent.parent;
  final svgDir = Directory('${root.path}${Platform.pathSeparator}assets${Platform.pathSeparator}lucide');
  final cssFile = File('${svgDir.path}${Platform.pathSeparator}lucide.css');
  final outFile = File(
    '${root.path}${Platform.pathSeparator}deskmint${Platform.pathSeparator}lib${Platform.pathSeparator}widgets${Platform.pathSeparator}lucide_icons.g.dart',
  );

  final codePoints = _parseCssCodePoints(cssFile.readAsStringSync());

  final svgFiles = svgDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.svg'))
      .toList()
    ..sort((a, b) => _baseName(a.path).compareTo(_baseName(b.path)));

  final buf = StringBuffer()
    ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND.')
    ..writeln('// Generated from vendored Lucide 0.468.0 (ISC) SVGs & CSS in assets/lucide.')
    ..writeln('// Regenerate with: dart tools/generate_flutter_icons.dart')
    ..writeln()
    ..writeln("import 'dart:ui';")
    ..writeln()
    ..writeln('enum LucideIconId {');

  for (final file in svgFiles) {
    buf.writeln('  ${_camelCase(_baseName(file.path))},');
  }
  buf
    ..writeln('}')
    ..writeln()
    ..writeln('int lucideCodePointFor(LucideIconId id) => switch (id) {');

  for (final file in svgFiles) {
    final name = _baseName(file.path);
    final variant = _camelCase(name);
    final cp = codePoints[name];
    if (cp == null) {
      throw StateError('Missing codepoint for "$name" in ${cssFile.path}');
    }
    buf.writeln('      LucideIconId.$variant => 0x${cp.toRadixString(16)},');
  }

  buf
    ..writeln('    };')
    ..writeln()
    ..writeln('class LucideVectorData {')
    ..writeln('  const LucideVectorData({')
    ..writeln('    required this.stroke,')
    ..writeln('    this.fill,')
    ..writeln('    this.tint,')
    ..writeln('  });')
    ..writeln()
    ..writeln('  final Path stroke;')
    ..writeln('  final Path? fill;')
    ..writeln('  final Path? tint;')
    ..writeln('}')
    ..writeln()
    ..writeln('final Map<LucideIconId, LucideVectorData> _cache =')
    ..writeln('    <LucideIconId, LucideVectorData>{};')
    ..writeln()
    ..writeln('LucideVectorData lucideVectorFor(LucideIconId id) =>')
    ..writeln('    _cache.putIfAbsent(id, () => _buildVector(id));')
    ..writeln()
    ..writeln('LucideVectorData _buildVector(LucideIconId id) => switch (id) {');

  for (final file in svgFiles) {
    final name = _baseName(file.path);
    final variant = _camelCase(name);
    final content = file.readAsStringSync();
    final parsed = _parseSvg(content, name);
    final fnName = '_build${variant[0].toUpperCase()}${variant.substring(1)}';
    buf.writeln('      LucideIconId.$variant => $fnName(),');
    _builders[variant] = parsed;
  }

  buf
    ..writeln('    };')
    ..writeln();

  for (final entry in _builders.entries) {
    final variant = entry.key;
    final icon = entry.value;
    final fnName = '_build${variant[0].toUpperCase()}${variant.substring(1)}';
    buf
      ..writeln('LucideVectorData $fnName() {')
      ..writeln('  final stroke = Path();');
    for (final line in icon.strokeOps) {
      buf.writeln('  $line');
    }
    if (icon.fillOps.isNotEmpty) {
      buf.writeln('  final fill = Path();');
      for (final line in icon.fillOps) {
        buf.writeln('  $line');
      }
    }
    if (icon.tintOps.isNotEmpty) {
      buf.writeln('  final tint = Path()..fillType = PathFillType.evenOdd;');
      for (final line in icon.tintOps) {
        buf.writeln('  $line');
      }
    }
    buf.write('  return LucideVectorData(stroke: stroke');
    if (icon.fillOps.isNotEmpty) buf.write(', fill: fill');
    if (icon.tintOps.isNotEmpty) buf.write(', tint: tint');
    buf
      ..writeln(');')
      ..writeln('}')
      ..writeln();
  }

  outFile.writeAsStringSync(buf.toString());
  stdout.writeln('Generated ${svgFiles.length} Lucide icons -> ${outFile.path}');
}

final Map<String, _IconOps> _builders = <String, _IconOps>{};

class _IconOps {
  final List<String> strokeOps = <String>[];
  final List<String> fillOps = <String>[];
  final List<String> tintOps = <String>[];
}

String _baseName(String path) {
  final sep = path.lastIndexOf(RegExp(r'[\\/]'));
  final file = sep >= 0 ? path.substring(sep + 1) : path;
  return file.endsWith('.svg') ? file.substring(0, file.length - 4) : file;
}

String _camelCase(String kebab) {
  final parts = kebab.split('-');
  final out = StringBuffer(parts.first);
  for (var i = 1; i < parts.length; i++) {
    final p = parts[i];
    if (p.isEmpty) continue;
    out.write(p[0].toUpperCase() + p.substring(1));
  }
  return out.toString();
}

Map<String, int> _parseCssCodePoints(String css) {
  final map = <String, int>{};
  final re = RegExp(r'\.icon-([a-z0-9-]+):before\s*\{\s*content:\s*"\\([0-9a-fA-F]+)"');
  for (final m in re.allMatches(css)) {
    map[m.group(1)!] = int.parse(m.group(2)!, radix: 16);
  }
  return map;
}

String _fmt(double v) {
  final rounded = (v * 10000).round() / 10000.0;
  if (rounded == 0) return '0';
  final s = rounded.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

_IconOps _parseSvg(String svg, String name) {
  final ops = _IconOps();
  final tagRe = RegExp(r'<(path|circle|rect|line|polyline|polygon)\b([^>]*)/?>');
  final attrRe = RegExp(r'([a-zA-Z0-9_-]+)="([^"]*)"');

  for (final m in tagRe.allMatches(svg)) {
    final tag = m.group(1)!;
    final rawAttrs = m.group(2)!;
    final attrs = <String, String>{};
    for (final am in attrRe.allMatches(rawAttrs)) {
      attrs[am.group(1)!] = am.group(2)!;
    }
    final isFilled = attrs['fill'] == 'currentColor';
    final target = isFilled ? ops.fillOps : ops.strokeOps;
    final targetVar = isFilled ? 'fill' : 'stroke';

    switch (tag) {
      case 'path':
        final d = attrs['d']!;
        final pathOps = _compilePath(d, name);
        for (final op in pathOps.commands) {
          target.add('$targetVar.$op;');
        }
        if (!isFilled && pathOps.isClosed) {
          for (final op in pathOps.commands) {
            ops.tintOps.add('tint.$op;');
          }
        }
      case 'circle':
        final cx = double.parse(attrs['cx']!);
        final cy = double.parse(attrs['cy']!);
        final r = double.parse(attrs['r']!);
        final rect =
            'Rect.fromCircle(center: const Offset(${_fmt(cx)}, ${_fmt(cy)}), radius: ${_fmt(r)})';
        target.add('$targetVar.addOval($rect);');
        if (!isFilled && r >= 2.0) {
          ops.tintOps.add('tint.addOval($rect);');
        }
      case 'rect':
        final x = double.parse(attrs['x'] ?? '0');
        final y = double.parse(attrs['y'] ?? '0');
        final w = double.parse(attrs['width']!);
        final h = double.parse(attrs['height']!);
        final rx = double.parse(attrs['rx'] ?? attrs['ry'] ?? '0');
        final ry = double.parse(attrs['ry'] ?? attrs['rx'] ?? '0');
        if (rx > 0 || ry > 0) {
          final expr =
              'RRect.fromRectXY(const Rect.fromLTWH(${_fmt(x)}, ${_fmt(y)}, ${_fmt(w)}, ${_fmt(h)}), ${_fmt(rx)}, ${_fmt(ry)})';
          target.add('$targetVar.addRRect($expr);');
          if (!isFilled) ops.tintOps.add('tint.addRRect($expr);');
        } else {
          final expr =
              'const Rect.fromLTWH(${_fmt(x)}, ${_fmt(y)}, ${_fmt(w)}, ${_fmt(h)})';
          target.add('$targetVar.addRect($expr);');
          if (!isFilled) ops.tintOps.add('tint.addRect($expr);');
        }
      case 'line':
        final x1 = double.parse(attrs['x1']!);
        final y1 = double.parse(attrs['y1']!);
        final x2 = double.parse(attrs['x2']!);
        final y2 = double.parse(attrs['y2']!);
        target
          ..add('$targetVar.moveTo(${_fmt(x1)}, ${_fmt(y1)});')
          ..add('$targetVar.lineTo(${_fmt(x2)}, ${_fmt(y2)});');
      case 'polyline':
      case 'polygon':
        final nums = RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?')
            .allMatches(attrs['points']!)
            .map((e) => double.parse(e.group(0)!))
            .toList();
        if (nums.length >= 2) {
          target.add('$targetVar.moveTo(${_fmt(nums[0])}, ${_fmt(nums[1])});');
          for (var i = 2; i + 1 < nums.length; i += 2) {
            target.add(
                '$targetVar.lineTo(${_fmt(nums[i])}, ${_fmt(nums[i + 1])});');
          }
          if (tag == 'polygon') {
            target.add('$targetVar.close();');
            if (!isFilled) {
              ops.tintOps.add('tint.moveTo(${_fmt(nums[0])}, ${_fmt(nums[1])});');
              for (var i = 2; i + 1 < nums.length; i += 2) {
                ops.tintOps.add(
                    'tint.lineTo(${_fmt(nums[i])}, ${_fmt(nums[i + 1])});');
              }
              ops.tintOps.add('tint.close();');
            }
          }
        }
    }
  }
  return ops;
}

class _CompiledPath {
  _CompiledPath(this.commands, this.isClosed);
  final List<String> commands;
  final bool isClosed;
}

_CompiledPath _compilePath(String d, String iconName) {
  final cmds = <String>[];
  var closed = false;
  var i = 0;
  final len = d.length;

  void skipSep() {
    while (i < len &&
        (d[i] == ' ' ||
            d[i] == ',' ||
            d[i] == '\t' ||
            d[i] == '\r' ||
            d[i] == '\n')) {
      i++;
    }
  }

  bool hasNumber() {
    skipSep();
    if (i >= len) return false;
    final c = d.codeUnitAt(i);
    return (c >= 48 && c <= 57) || c == 43 || c == 45 || c == 46;
  }

  double readNum() {
    skipSep();
    final start = i;
    if (i < len && (d[i] == '+' || d[i] == '-')) i++;
    var seenDot = false;
    while (i < len) {
      final c = d.codeUnitAt(i);
      if (c >= 48 && c <= 57) {
        i++;
      } else if (c == 46 && !seenDot) {
        seenDot = true;
        i++;
      } else {
        break;
      }
    }
    if (i < len && (d[i] == 'e' || d[i] == 'E')) {
      i++;
      if (i < len && (d[i] == '+' || d[i] == '-')) i++;
      while (i < len && d.codeUnitAt(i) >= 48 && d.codeUnitAt(i) <= 57) {
        i++;
      }
    }
    if (i == start) {
      throw FormatException('Expected number at $i in $iconName: $d');
    }
    return double.parse(d.substring(start, i));
  }

  bool readFlag() {
    skipSep();
    if (i >= len || (d[i] != '0' && d[i] != '1')) {
      throw FormatException('Expected arc flag at $i in $iconName: $d');
    }
    final bit = d[i] == '1';
    i++;
    return bit;
  }

  double cx = 0, cy = 0;
  double sx = 0, sy = 0;
  double? lastCubicX, lastCubicY;
  double? lastQuadX, lastQuadY;
  String? cmd;

  while (true) {
    skipSep();
    if (i >= len) break;
    final ch = d[i];
    if (RegExp(r'[A-Za-z]').hasMatch(ch)) {
      cmd = ch;
      i++;
    } else if (cmd == null) {
      throw FormatException('Missing command at $i in $iconName: $d');
    }

    final upper = cmd.toUpperCase();
    final rel = cmd == cmd.toLowerCase();

    switch (upper) {
      case 'M':
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        sx = x;
        sy = y;
        cmds.add('moveTo(${_fmt(x)}, ${_fmt(y)})');
        cmd = rel ? 'l' : 'L';
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
      case 'L':
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        cmds.add('lineTo(${_fmt(x)}, ${_fmt(y)})');
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
      case 'H':
        final x = readNum() + (rel ? cx : 0);
        cx = x;
        cmds.add('lineTo(${_fmt(cx)}, ${_fmt(cy)})');
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
      case 'V':
        final y = readNum() + (rel ? cy : 0);
        cy = y;
        cmds.add('lineTo(${_fmt(cx)}, ${_fmt(cy)})');
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
      case 'C':
        final x1 = readNum() + (rel ? cx : 0);
        final y1 = readNum() + (rel ? cy : 0);
        final x2 = readNum() + (rel ? cx : 0);
        final y2 = readNum() + (rel ? cy : 0);
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        lastCubicX = x2;
        lastCubicY = y2;
        lastQuadX = lastQuadY = null;
        cmds.add(
            'cubicTo(${_fmt(x1)}, ${_fmt(y1)}, ${_fmt(x2)}, ${_fmt(y2)}, ${_fmt(x)}, ${_fmt(y)})');
      case 'S':
        final x1 = lastCubicX != null ? 2 * cx - lastCubicX : cx;
        final y1 = lastCubicY != null ? 2 * cy - lastCubicY : cy;
        final x2 = readNum() + (rel ? cx : 0);
        final y2 = readNum() + (rel ? cy : 0);
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        lastCubicX = x2;
        lastCubicY = y2;
        lastQuadX = lastQuadY = null;
        cmds.add(
            'cubicTo(${_fmt(x1)}, ${_fmt(y1)}, ${_fmt(x2)}, ${_fmt(y2)}, ${_fmt(x)}, ${_fmt(y)})');
      case 'Q':
        final x1 = readNum() + (rel ? cx : 0);
        final y1 = readNum() + (rel ? cy : 0);
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        lastQuadX = x1;
        lastQuadY = y1;
        lastCubicX = lastCubicY = null;
        cmds.add(
            'quadraticBezierTo(${_fmt(x1)}, ${_fmt(y1)}, ${_fmt(x)}, ${_fmt(y)})');
      case 'T':
        final x1 = lastQuadX != null ? 2 * cx - lastQuadX : cx;
        final y1 = lastQuadY != null ? 2 * cy - lastQuadY : cy;
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        lastQuadX = x1;
        lastQuadY = y1;
        lastCubicX = lastCubicY = null;
        cmds.add(
            'quadraticBezierTo(${_fmt(x1)}, ${_fmt(y1)}, ${_fmt(x)}, ${_fmt(y)})');
      case 'A':
        final rx = readNum();
        final ry = readNum();
        final rot = readNum();
        final largeArc = readFlag();
        final clockwise = readFlag();
        final x = readNum() + (rel ? cx : 0);
        final y = readNum() + (rel ? cy : 0);
        cx = x;
        cy = y;
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
        final radiusExpr = rx == ry
            ? 'const Radius.circular(${_fmt(rx)})'
            : 'const Radius.elliptical(${_fmt(rx)}, ${_fmt(ry)})';
        cmds.add(
            'arcToPoint(const Offset(${_fmt(x)}, ${_fmt(y)}), radius: $radiusExpr, rotation: ${_fmt(rot)}, largeArc: $largeArc, clockwise: $clockwise)');
      case 'Z':
        cx = sx;
        cy = sy;
        closed = true;
        cmds.add('close()');
        lastCubicX = lastCubicY = lastQuadX = lastQuadY = null;
        cmd = null;
      default:
        throw FormatException('Unsupported SVG path command $cmd in $iconName');
    }

    if (upper != 'Z' && !hasNumber()) {
      cmd = null;
    }
  }

  return _CompiledPath(cmds, closed);
}

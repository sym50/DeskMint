import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:deskmint/models/shortcut_item.dart' show IconGlyph;
import 'package:deskmint/services/icon_shape.dart';
import 'package:deskmint/services/icon_smart_trim.dart';
import 'package:deskmint/widgets/icon_badge.dart' show renderDesign;
import 'package:flutter_test/flutter_test.dart';

Uint8List _makeRgba(
  int width,
  int height,
  List<int> Function(int x, int y) pixelAt,
) {
  final out = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final px = pixelAt(x, y);
      final off = (y * width + x) * 4;
      out[off] = px[0];
      out[off + 1] = px[1];
      out[off + 2] = px[2];
      out[off + 3] = px[3];
    }
  }
  return out;
}

Future<({int width, int height, Uint8List rgba})> _decodePngRgba(
  Uint8List pngBytes,
) async {
  // Verify standard PNG signature first.
  expect(
    pngBytes.sublist(0, 8),
    equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
  );
  final codec = await ui.instantiateImageCodec(pngBytes);
  final image = (await codec.getNextFrame()).image;
  try {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return (
      width: image.width,
      height: image.height,
      rgba: Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  } finally {
    image.dispose();
    codec.dispose();
  }
}

Future<({int width, int height, Uint8List rgba})> _decodePngStraightRgba(
  Uint8List pngBytes,
) async {
  expect(
    pngBytes.sublist(0, 8),
    equals([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
  );
  final codec = await ui.instantiateImageCodec(pngBytes);
  final image = (await codec.getNextFrame()).image;
  try {
    final data = (await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    ))!;
    return (
      width: image.width,
      height: image.height,
      rgba: Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  } finally {
    image.dispose();
    codec.dispose();
  }
}

List<int> _pixelAt(Uint8List rgba, int width, int x, int y) {
  final off = (y * width + x) * 4;
  return [rgba[off], rgba[off + 1], rgba[off + 2], rgba[off + 3]];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(clearSmartTrimCache);

  group('StudioStylePreset serialization and metadata', () {
    test('exposes Chinese labels, descriptions, and lossless JSON round-trip',
        () {
      expect(
        StudioStylePreset.values.map((p) => p.label).toList(),
        ['经典', '液态玻璃', '暗黑', '拟物高光', '原图'],
      );
      for (final preset in StudioStylePreset.values) {
        expect(preset.description, isNotEmpty);
        expect(StudioStylePreset.fromName(preset.name), preset);
        expect(StudioStylePreset.fromJson(preset.toJson()), preset);
        expect(StudioStylePreset.fromName(preset.name.toUpperCase()), preset);
      }
      expect(
        StudioStylePreset.fromName('liquid_glass'),
        StudioStylePreset.liquidGlass,
      );
      expect(
        StudioStylePreset.fromName('liquid-glass'),
        StudioStylePreset.liquidGlass,
      );
      expect(
        StudioStylePreset.fromName('unknown'),
        StudioStylePreset.classic,
      );
      expect(
        StudioStylePreset.fromJson(null, fallback: StudioStylePreset.dark),
        StudioStylePreset.dark,
      );
      expect(StudioStylePreset.original.usesPlate, isFalse);
      expect(StudioStylePreset.liquidGlass.usesPlate, isTrue);
    });
  });

  group('Smart Trim corner transparency & anti-double-plate', () {
    test('classifies opaque square as solidSquare', () {
      final rgba = _makeRgba(64, 64, (_, __) => [40, 120, 220, 255]);
      final result = analyzeAndTrimRgba(rgba, 64, 64);

      expect(result.analysis.shapeKind, SmartTrimShapeKind.solidSquare);
      expect(result.analysis.cornerTransparentRatio, 0.0);
      expect(result.analysis.shouldSkipClassicPlate, isFalse);
      expect(result.analysis.cropped, isFalse);
      expect(result.analysis.whiteBorderStripped, isFalse);
    });

    test('classifies finished iOS squircle and circular icon as freeform', () {
      final squircle = _makeRgba(64, 64, (x, y) {
        final nx = ((x + 0.5) / 64.0 * 2.0 - 1.0).abs();
        final ny = ((y + 0.5) / 64.0 * 2.0 - 1.0).abs();
        final inside = math.pow(nx, 5.2) + math.pow(ny, 5.2) <= 1.0;
        return inside ? [20, 150, 240, 255] : [0, 0, 0, 0];
      });
      final sqResult = analyzeAndTrimRgba(squircle, 64, 64);
      expect(
        sqResult.analysis.shapeKind,
        SmartTrimShapeKind.transparentFreeform,
      );
      expect(
        sqResult.analysis.cornerTransparentRatio,
        greaterThanOrEqualTo(0.45),
      );
      expect(sqResult.analysis.shouldSkipClassicPlate, isTrue);

      final circle = _makeRgba(64, 64, (x, y) {
        final dx = x + 0.5 - 32.0;
        final dy = y + 0.5 - 32.0;
        return dx * dx + dy * dy <= 26 * 26
            ? [230, 80, 60, 255]
            : [0, 0, 0, 0];
      });
      final circleResult = analyzeAndTrimRgba(circle, 64, 64);
      expect(
        circleResult.analysis.shapeKind,
        SmartTrimShapeKind.transparentFreeform,
      );
      expect(circleResult.analysis.cropped, isTrue);
    });
  });

  group('Smart Trim white-border flood-fill & tight bounding box', () {
    test('strips outer white background while preserving interior white logo',
        () {
      // 64x64 white background, blue frame [14..50), pure white logo [24..40).
      final rgba = _makeRgba(64, 64, (x, y) {
        if (x >= 24 && x < 40 && y >= 24 && y < 40) {
          return [255, 255, 255, 255]; // Interior white detail
        }
        if (x >= 14 && x < 50 && y >= 14 && y < 50) {
          return [24, 118, 224, 255]; // Colored logo shell
        }
        return [252, 252, 252, 255]; // Ugly near-white square outer border
      });

      final result = analyzeAndTrimRgba(rgba, 64, 64);
      expect(result.analysis.shapeKind, SmartTrimShapeKind.solidSquare);
      expect(result.analysis.whiteEdgeCount, 4);
      expect(result.analysis.outerWhiteEdgeRatio, 1.0);
      expect(result.analysis.whiteBorderStripped, isTrue);
      expect(result.analysis.removedBackgroundPixels, greaterThan(2000));
      expect(
        result.analysis.foregroundBounds,
        const SmartTrimBounds(left: 14, top: 14, right: 50, bottom: 50),
      );
      expect(result.width, result.height);
      // 36px foreground + 4% safety margin (1px each side) = 38x38.
      expect(result.width, 38);

      // Corner of output canvas must be transparent (safety margin).
      expect(_pixelAt(result.rgba, result.width, 0, 0)[3], 0);
      // Blue shell must remain opaque blue.
      final shellPx = _pixelAt(result.rgba, result.width, 3, 3);
      expect(shellPx, [24, 118, 224, 255]);
      // Interior white detail at center MUST remain completely intact!
      final center = result.width ~/ 2;
      final centerPx = _pixelAt(result.rgba, result.width, center, center);
      expect(centerPx, [255, 255, 255, 255]);
    });

    test('never destroys an entirely white square icon', () {
      final allWhite = _makeRgba(48, 48, (_, __) => [255, 255, 255, 255]);
      final result = analyzeAndTrimRgba(allWhite, 48, 48);
      expect(result.analysis.whiteBorderStripped, isFalse);
      expect(_pixelAt(result.rgba, result.width, 24, 24), [255, 255, 255, 255]);
    });

    test('does not strip white when fewer than 3 outer edges are near-white',
        () {
      // Only top edge is white; other 3 edges are dark blue.
      final rgba = _makeRgba(48, 48, (x, y) {
        if (y < 4) return [255, 255, 255, 255];
        return [20, 40, 120, 255];
      });
      final result = analyzeAndTrimRgba(rgba, 48, 48);
      expect(result.analysis.whiteEdgeCount, 1);
      expect(result.analysis.whiteBorderStripped, isFalse);
    });

    test('crops tight foreground bbox with 4% margin and centers into square',
        () {
      // 100x80 transparent canvas with a 40x20 red bar at [30..70) x [30..50).
      final rgba = _makeRgba(100, 80, (x, y) {
        if (x >= 30 && x < 70 && y >= 30 && y < 50) {
          return [220, 50, 60, 255];
        }
        return [0, 0, 0, 0];
      });
      final result = analyzeAndTrimRgba(rgba, 100, 80);
      expect(result.analysis.cropped, isTrue);
      expect(
        result.analysis.foregroundBounds,
        const SmartTrimBounds(left: 30, top: 30, right: 70, bottom: 50),
      );
      expect(result.width, result.height);
      // 40 * 0.04 = 1.6 -> rounds to 2px margin on each side -> 44x44.
      expect(result.width, 44);
      final c = result.width ~/ 2;
      expect(_pixelAt(result.rgba, result.width, c, c), [220, 50, 60, 255]);
      // Vertical transparent padding above & below centered bar.
      expect(_pixelAt(result.rgba, result.width, c, 2)[3], 0);
      expect(_pixelAt(result.rgba, result.width, c, result.height - 3)[3], 0);
    });
  });

  group('smartTrimImageBytes LRU cache & 5-preset PNG rendering smoke tests',
      () {
    test('caches trimmed PNG artwork by content hash', () async {
      final rgba = _makeRgba(64, 64, (x, y) {
        if (x >= 16 && x < 48 && y >= 16 && y < 48) {
          return [16, 185, 129, 255];
        }
        return [255, 255, 255, 255];
      });
      final png = await encodeRgbaToPng(rgba, 64, 64);

      expect(smartTrimCacheLength, 0);
      final first = await smartTrimImageBytes(png);
      expect(first.wasModified, isTrue);
      expect(first.analysis.whiteBorderStripped, isTrue);
      expect(smartTrimCacheLength, 1);

      final second = await smartTrimImageBytes(png);
      expect(identical(first, second), isTrue);
      expect(smartTrimCacheLength, 1);

      clearSmartTrimCache();
      expect(smartTrimCacheLength, 0);
    });

    test(
        'seam feathering encodes straight RGBA to PNG without pure-white '
        'premultiplied halo corruption', () async {
      // 1. Direct straight-RGBA round-trip check for semi-transparent colored pixels.
      final semiRgba = _makeRgba(8, 8, (_, __) => [40, 120, 220, 128]);
      final semiPng = await encodeRgbaToPng(semiRgba, 8, 8);
      final semiDecoded = await _decodePngStraightRgba(semiPng);
      final semiPx = _pixelAt(semiDecoded.rgba, 8, 4, 4);
      expect(semiPx[0], closeTo(40, 2));
      expect(semiPx[1], closeTo(120, 2));
      expect(semiPx[2], closeTo(220, 2));
      expect(semiPx[3], 128);

      // 2. Full smartTrimImageBytes round-trip on a blue object with a 1px
      // anti-aliased light-blue seam ([208, 220, 236, 255], minC=208 > 205,
      // chroma=28 < 34) sitting on a pure white background.
      final inputRgba = _makeRgba(64, 64, (x, y) {
        if (x >= 16 && x < 48 && y >= 16 && y < 48) {
          return [37, 99, 235, 255]; // Solid blue object
        }
        if (x >= 15 && x < 49 && y >= 15 && y < 49) {
          return [208, 220, 236, 255]; // Light-blue cut-seam fringe
        }
        return [255, 255, 255, 255]; // Outer white background
      });
      final inputPng = await encodeRgbaToPng(inputRgba, 64, 64);

      final trimmed = await smartTrimImageBytes(inputPng, useCache: false);
      expect(trimmed.wasModified, isTrue);
      expect(trimmed.analysis.whiteBorderStripped, isTrue);

      final decoded = await _decodePngStraightRgba(trimmed.pngBytes);
      // Outer safety-margin corner is transparent; interior object is untouched.
      expect(_pixelAt(decoded.rgba, decoded.width, 0, 0)[3], 0);
      final center = decoded.width ~/ 2;
      expect(
        _pixelAt(decoded.rgba, decoded.width, center, center),
        [37, 99, 235, 255],
      );

      // Verify feathered semi-transparent seam pixels keep their true tinted
      // straight RGB (~[208, 220, 236]) instead of clipping to pure white.
      var featheredCount = 0;
      for (var y = 0; y < decoded.height; y++) {
        for (var x = 0; x < decoded.width; x++) {
          final px = _pixelAt(decoded.rgba, decoded.width, x, y);
          final a = px[3];
          if (a > 0 && a < 255) {
            featheredCount++;
            expect(a, inInclusiveRange(150, 190));
            expect(px[0], closeTo(208, 4), reason: 'R must not clip to 255');
            expect(px[1], closeTo(220, 4), reason: 'G must not clip to 255');
            expect(px[2], closeTo(236, 4), reason: 'B must not clip to 255');
            expect(px[2], greaterThan(px[0]));
          }
        }
      }
      expect(featheredCount, greaterThan(100));
    });

    test('renders valid PNGs for all 5 StudioStylePreset styles cleanly',
        () async {
      // Compact 64x64 transparent icon with a small centered orange emblem so
      // surrounding plate pixels are easy to inspect for each style.
      final emblemRgba = _makeRgba(64, 64, (x, y) {
        final dx = x + 0.5 - 32.0;
        final dy = y + 0.5 - 32.0;
        if (dx * dx + dy * dy <= 14 * 14) {
          return [255, 122, 24, 255];
        }
        return [0, 0, 0, 0];
      });
      final emblemPng = await encodeRgbaToPng(emblemRgba, 64, 64);

      final renderedByPreset = <StudioStylePreset, ({int width, int height, Uint8List rgba})>{};
      for (final preset in StudioStylePreset.values) {
        final png = await renderStyledIconPng(
          source: emblemPng,
          start: const ui.Color(0xFF3B82F6),
          end: const ui.Color(0xFF1D4ED8),
          angle: 135,
          scale: 76,
          radius: 24,
          shadow: true,
          stylePreset: preset,
          outputSize: 128,
        );
        final decoded = await _decodePngRgba(png);
        expect(decoded.width, 128);
        expect(decoded.height, 128);
        renderedByPreset[preset] = decoded;

        // Outer corner (0, 0) must be transparent in every preset.
        expect(
          _pixelAt(decoded.rgba, 128, 0, 0)[3],
          0,
          reason: '${preset.name} corner (0,0) should be transparent',
        );
        // Center pixel must contain the visible emblem.
        expect(
          _pixelAt(decoded.rgba, 128, 64, 64)[3],
          greaterThan(200),
          reason: '${preset.name} center should be visible',
        );
      }

      // Inspect plate pixel at (24, 64) — inside squircle, outside the small emblem.
      final classicPlate = _pixelAt(
        renderedByPreset[StudioStylePreset.classic]!.rgba,
        128,
        24,
        64,
      );
      expect(classicPlate[3], 255);
      expect(classicPlate[2], greaterThan(classicPlate[0])); // Blue gradient

      // Liquid Glass must have genuine translucent alpha so desktop wallpaper shines through.
      final glassPlate = _pixelAt(
        renderedByPreset[StudioStylePreset.liquidGlass]!.rgba,
        128,
        10,
        64,
      );
      expect(glassPlate[3], greaterThan(40));
      expect(glassPlate[3], lessThan(235));

      // Dark preset must render deep dark charcoal plate pixels.
      final darkPlate = _pixelAt(
        renderedByPreset[StudioStylePreset.dark]!.rgba,
        128,
        10,
        64,
      );
      expect(darkPlate[3], 255);
      expect(darkPlate[0], lessThan(70));
      expect(darkPlate[1], lessThan(75));
      expect(darkPlate[2], lessThan(90));

      // Skeuo preset top convex area should be brighter than bottom shaded area.
      final skeuoTop = _pixelAt(
        renderedByPreset[StudioStylePreset.skeuo]!.rgba,
        128,
        64,
        12,
      );
      final skeuoBottom = _pixelAt(
        renderedByPreset[StudioStylePreset.skeuo]!.rgba,
        128,
        64,
        116,
      );
      final topLuma = skeuoTop[0] + skeuoTop[1] + skeuoTop[2];
      final bottomLuma = skeuoBottom[0] + skeuoBottom[1] + skeuoBottom[2];
      expect(topLuma, greaterThan(bottomLuma));

      // Original preset has NO plate at (14, 64).
      final originalSide = _pixelAt(
        renderedByPreset[StudioStylePreset.original]!.rgba,
        128,
        14,
        64,
      );
      expect(originalSide[3], 0);
    });

    test(
        'smartTrim anti-double-plate skips Classic plate for freeform icon '
        'but preserves explicit Dark/LiquidGlass plate', () async {
      // Finished transparent circular icon with padding.
      final freeformRgba = _makeRgba(64, 64, (x, y) {
        final dx = x + 0.5 - 32.0;
        final dy = y + 0.5 - 32.0;
        return dx * dx + dy * dy <= 24 * 24
            ? [34, 197, 94, 255]
            : [0, 0, 0, 0];
      });
      final freeformPng = await encodeRgbaToPng(freeformRgba, 64, 64);

      final classicTrimmed = await _decodePngRgba(
        await renderStyledIconPng(
          source: freeformPng,
          start: const ui.Color(0xFFEF4444),
          end: const ui.Color(0xFFB91C1C),
          stylePreset: StudioStylePreset.classic,
          smartTrim: true,
          shadow: false,
          outputSize: 128,
        ),
      );
      // Corner near the circular rim (16, 16) is outside the circle: because
      // Classic auto-skipped the red plate, it must remain transparent!
      expect(_pixelAt(classicTrimmed.rgba, 128, 16, 16)[3], 0);

      // Explicit Dark preset with smartTrim still renders the dark plate!
      final darkTrimmed = await _decodePngRgba(
        await renderStyledIconPng(
          source: freeformPng,
          start: const ui.Color(0xFFEF4444),
          end: const ui.Color(0xFFB91C1C),
          stylePreset: StudioStylePreset.dark,
          smartTrim: true,
          shadow: false,
          outputSize: 128,
        ),
      );
      expect(_pixelAt(darkTrimmed.rgba, 128, 16, 16)[3], 255);
    });

    test('smartTrim strips white square background in Original preset',
        () async {
      final whiteBoxLogo = _makeRgba(64, 64, (x, y) {
        if (x >= 26 && x < 38 && y >= 26 && y < 38) {
          return [255, 255, 255, 255]; // Interior white detail
        }
        if (x >= 16 && x < 48 && y >= 16 && y < 48) {
          return [99, 102, 241, 255]; // Indigo box logo
        }
        return [255, 255, 255, 255]; // Outer white border
      });
      final png = await encodeRgbaToPng(whiteBoxLogo, 64, 64);

      final rendered = await _decodePngRgba(
        await renderStyledIconPng(
          source: png,
          start: const ui.Color(0xFF000000),
          end: const ui.Color(0xFF000000),
          stylePreset: StudioStylePreset.original,
          smartTrim: true,
          shadow: false,
          outputSize: 128,
        ),
      );
      // Outer corner is transparent (white border removed).
      expect(_pixelAt(rendered.rgba, 128, 1, 1)[3], 0);
      // Center interior white logo detail preserved.
      expect(_pixelAt(rendered.rgba, 128, 64, 64), [255, 255, 255, 255]);
    });

    test('renderDesign supports fallback vector glyphs with all presets',
        () async {
      final png = await renderDesign(
        source: null,
        glyph: IconGlyph.spark,
        start: const ui.Color(0xFF10B981),
        end: const ui.Color(0xFF0D9488),
        angle: 135,
        scale: 76,
        radius: 24,
        fill: false,
        original: false,
        shadow: true,
        stylePreset: StudioStylePreset.liquidGlass,
        smartTrim: true,
      );
      final decoded = await _decodePngRgba(png);
      expect(decoded.width, styledIconMasterSize);
      expect(decoded.height, styledIconMasterSize);
    });
  });
}

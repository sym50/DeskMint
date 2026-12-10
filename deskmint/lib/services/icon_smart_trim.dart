import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Studio visual rendering presets shared between live preview and PNG/ICO export.
enum StudioStylePreset {
  classic(
    label: '经典',
    description: '标准超椭圆渐变底板与柔和阴影，清晰百搭',
  ),
  liquidGlass(
    label: '液态玻璃',
    description: 'iOS 半透明折射玻璃质感，可透出桌面壁纸',
  ),
  dark(
    label: '暗黑',
    description: '深邃黑曜碳灰底板与微光背衬，暗色桌面更协调',
  ),
  skeuo(
    label: '拟物高光',
    description: '凸面光影过渡、顶部镜面高光与立体接触阴影',
  ),
  original(
    label: '原图',
    description: '无额外底板，保留素材本身轮廓并可智能去白边',
  );

  final String label;
  final String description;

  const StudioStylePreset({
    required this.label,
    required this.description,
  });

  /// Whether this preset renders a stylized squircle plate behind the artwork.
  bool get usesPlate => this != StudioStylePreset.original;

  /// Canonical JSON / config value.
  String toJson() => name;

  /// Deserializes a preset from its [name] (case-insensitive, also accepts
  /// `liquid_glass` / `liquid-glass`). Falls back to [fallback] when unknown.
  static StudioStylePreset fromName(
    String? value, {
    StudioStylePreset fallback = StudioStylePreset.classic,
  }) {
    if (value == null) return fallback;
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) return fallback;
    for (final preset in values) {
      if (preset.name.toLowerCase() == normalized) return preset;
    }
    if (normalized == 'liquid_glass' || normalized == 'liquid-glass') {
      return StudioStylePreset.liquidGlass;
    }
    return fallback;
  }

  /// Deserializes a preset from decoded JSON values.
  static StudioStylePreset fromJson(
    Object? value, {
    StudioStylePreset fallback = StudioStylePreset.classic,
  }) =>
      value is String ? fromName(value, fallback: fallback) : fallback;
}

/// Classification of the source artwork's outer corner alpha profile.
enum SmartTrimShapeKind {
  /// Corners are predominantly transparent (finished squircle or irregular
  /// freeform PNG): automatically skip double square plate in Classic mode.
  transparentFreeform,

  /// Corners are opaque (solid square artwork or white-backed icon).
  solidSquare,
}

/// Exclusive pixel bounds `[left, right) x [top, bottom)`.
class SmartTrimBounds {
  final int left;
  final int top;
  final int right;
  final int bottom;

  const SmartTrimBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  static const empty = SmartTrimBounds(left: 0, top: 0, right: 0, bottom: 0);

  int get width => right > left ? right - left : 0;
  int get height => bottom > top ? bottom - top : 0;
  bool get isEmpty => width == 0 || height == 0;

  @override
  bool operator ==(Object other) =>
      other is SmartTrimBounds &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'SmartTrimBounds($left, $top, $right, $bottom)';
}

/// Diagnostic & decision summary produced by [analyzeAndTrimRgba].
class SmartTrimAnalysis {
  final SmartTrimShapeKind shapeKind;
  final double cornerTransparentRatio;
  final double outerWhiteEdgeRatio;
  final int whiteEdgeCount;
  final bool whiteBorderStripped;
  final int removedBackgroundPixels;
  final bool cropped;
  final SmartTrimBounds foregroundBounds;
  final int sourceWidth;
  final int sourceHeight;
  final int outputWidth;
  final int outputHeight;

  const SmartTrimAnalysis({
    required this.shapeKind,
    required this.cornerTransparentRatio,
    required this.outerWhiteEdgeRatio,
    required this.whiteEdgeCount,
    required this.whiteBorderStripped,
    required this.removedBackgroundPixels,
    required this.cropped,
    required this.foregroundBounds,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.outputWidth,
    required this.outputHeight,
  });

  bool get isTransparentFreeform =>
      shapeKind == SmartTrimShapeKind.transparentFreeform;

  /// True when Classic mode should skip adding a second plate to prevent
  /// ugly frame-inside-frame double borders.
  bool get shouldSkipClassicPlate => isTransparentFreeform;
}

/// Pure-pixel output of [analyzeAndTrimRgba] (straight RGBA8888).
class SmartTrimResult {
  final Uint8List rgba;
  final int width;
  final int height;
  final SmartTrimAnalysis analysis;

  const SmartTrimResult({
    required this.rgba,
    required this.width,
    required this.height,
    required this.analysis,
  });

  bool get wasModified => analysis.whiteBorderStripped || analysis.cropped;
}

/// Encoded PNG output of [smartTrimImageBytes] cached in memory.
class SmartTrimmedArtwork {
  final Uint8List pngBytes;
  final SmartTrimAnalysis analysis;
  final bool wasModified;

  const SmartTrimmedArtwork({
    required this.pngBytes,
    required this.analysis,
    required this.wasModified,
  });
}

const int _cornerTransparentAlphaThreshold = 24;
const double _cornerRegionFraction = 0.12;
const double _cornerTransparentRatioThreshold = 0.45;

const int _foregroundAlphaThreshold = 18;
const int _perimeterWhiteRgbMin = 242;
const int _perimeterWhiteAlphaMin = 235;
const int _floodWhiteRgbMin = 240;
const int _floodWhiteAlphaMin = 220;
const double _outerPerimeterWhiteRatioThreshold = 0.75;
const double _singleEdgeWhiteRatioThreshold = 0.70;
const int _minMatchingWhiteEdges = 3;

const int _maxSmartTrimCacheEntries = 32;
const int _maxSmartTrimDecodeEdge = 512;

final LinkedHashMap<(int, int, int, bool, int), SmartTrimmedArtwork>
    _smartTrimCache = LinkedHashMap();

/// Number of entries currently held in the in-memory Smart Trim LRU cache.
int get smartTrimCacheLength => _smartTrimCache.length;

/// Clears the in-memory Smart Trim LRU cache.
void clearSmartTrimCache() => _smartTrimCache.clear();

bool _isPerimeterNearWhite(Uint8List rgba, int pixelOffset) {
  final r = rgba[pixelOffset];
  final g = rgba[pixelOffset + 1];
  final b = rgba[pixelOffset + 2];
  final a = rgba[pixelOffset + 3];
  return r > _perimeterWhiteRgbMin &&
      g > _perimeterWhiteRgbMin &&
      b > _perimeterWhiteRgbMin &&
      a > _perimeterWhiteAlphaMin;
}

bool _isFloodNearWhite(Uint8List rgba, int pixelOffset) {
  final r = rgba[pixelOffset];
  final g = rgba[pixelOffset + 1];
  final b = rgba[pixelOffset + 2];
  final a = rgba[pixelOffset + 3];
  return r > _floodWhiteRgbMin &&
      g > _floodWhiteRgbMin &&
      b > _floodWhiteRgbMin &&
      a > _floodWhiteAlphaMin;
}

/// Inspects the 4 corner regions (12% of `min(width, height)`) to detect
/// finished transparent squircles or freeform PNGs (anti-double-plate).
({SmartTrimShapeKind shapeKind, double cornerTransparentRatio})
    analyzeCornerTransparencyRgba(Uint8List rgba, int width, int height) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
    throw ArgumentError('Invalid RGBA buffer dimensions ($width x $height).');
  }
  final minDim = math.min(width, height);
  if (minDim < 8) {
    return (
      shapeKind: SmartTrimShapeKind.solidSquare,
      cornerTransparentRatio: 0.0,
    );
  }
  final corner = math.max(2, (minDim * _cornerRegionFraction).floor()).clamp(
        1,
        minDim,
      );
  final boxes = <(int, int)>[
    (0, 0),
    (width - corner, 0),
    (0, height - corner),
    (width - corner, height - corner),
  ];

  var transparent = 0;
  var total = 0;
  for (final (bx, by) in boxes) {
    for (var y = by; y < by + corner; y++) {
      final rowBase = y * width;
      for (var x = bx; x < bx + corner; x++) {
        total++;
        if (rgba[(rowBase + x) * 4 + 3] < _cornerTransparentAlphaThreshold) {
          transparent++;
        }
      }
    }
  }
  final ratio = total == 0 ? 0.0 : transparent / total;
  final kind = ratio >= _cornerTransparentRatioThreshold
      ? SmartTrimShapeKind.transparentFreeform
      : SmartTrimShapeKind.solidSquare;
  return (shapeKind: kind, cornerTransparentRatio: ratio);
}

/// Pure-pixel Smart Trim analyzer & processor on straight RGBA8888 bytes:
/// 1. Corner transparency check (anti-double-plate).
/// 2. Outer 1px perimeter near-white detection + 4-connected border flood-fill
///    with soft boundary feathering (preserves interior white logo details!).
/// 3. Tight foreground bounding box (`alpha >= 18`), cropped with a small
///    safety margin ([safetyMarginRatio], default 4%) and centered into a
///    crisp square RGBA canvas.
SmartTrimResult analyzeAndTrimRgba(
  Uint8List rgba,
  int width,
  int height, {
  bool stripWhiteBorder = true,
  double safetyMarginRatio = 0.04,
}) {
  if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
    throw ArgumentError('Invalid RGBA buffer dimensions ($width x $height).');
  }

  final cornerCheck = analyzeCornerTransparencyRgba(rgba, width, height);

  // Measure outer 1px perimeter whiteness across all 4 edges.
  var topWhite = 0;
  var bottomWhite = 0;
  for (var x = 0; x < width; x++) {
    if (_isPerimeterNearWhite(rgba, x * 4)) topWhite++;
    if (_isPerimeterNearWhite(rgba, ((height - 1) * width + x) * 4)) {
      bottomWhite++;
    }
  }
  var leftWhite = 0;
  var rightWhite = 0;
  for (var y = 0; y < height; y++) {
    if (_isPerimeterNearWhite(rgba, (y * width) * 4)) leftWhite++;
    if (_isPerimeterNearWhite(rgba, (y * width + (width - 1)) * 4)) {
      rightWhite++;
    }
  }

  var whiteEdgeCount = 0;
  if (topWhite / width >= _singleEdgeWhiteRatioThreshold) whiteEdgeCount++;
  if (bottomWhite / width >= _singleEdgeWhiteRatioThreshold) whiteEdgeCount++;
  if (leftWhite / height >= _singleEdgeWhiteRatioThreshold) whiteEdgeCount++;
  if (rightWhite / height >= _singleEdgeWhiteRatioThreshold) whiteEdgeCount++;

  // Unique outer 1px perimeter pixels.
  var perimeterTotal = 0;
  var perimeterWhite = 0;
  for (var x = 0; x < width; x++) {
    perimeterTotal++;
    if (_isPerimeterNearWhite(rgba, x * 4)) perimeterWhite++;
    if (height > 1) {
      perimeterTotal++;
      if (_isPerimeterNearWhite(rgba, ((height - 1) * width + x) * 4)) {
        perimeterWhite++;
      }
    }
  }
  for (var y = 1; y < height - 1; y++) {
    perimeterTotal++;
    if (_isPerimeterNearWhite(rgba, (y * width) * 4)) perimeterWhite++;
    if (width > 1) {
      perimeterTotal++;
      if (_isPerimeterNearWhite(rgba, (y * width + (width - 1)) * 4)) {
        perimeterWhite++;
      }
    }
  }
  final outerWhiteEdgeRatio =
      perimeterTotal == 0 ? 0.0 : perimeterWhite / perimeterTotal;

  final work = Uint8List.fromList(rgba.sublist(0, width * height * 4));
  var whiteBorderStripped = false;
  var removedBackgroundPixels = 0;

  // Step 2: Border-seeded flood-fill for outer near-white backgrounds.
  if (stripWhiteBorder &&
      outerWhiteEdgeRatio >= _outerPerimeterWhiteRatioThreshold &&
      whiteEdgeCount >= _minMatchingWhiteEdges) {
    final totalPixels = width * height;
    final visited = Uint8List(totalPixels);
    final queue = Int32List(totalPixels);
    var head = 0;
    var tail = 0;

    void trySeed(int x, int y) {
      final idx = y * width + x;
      if (visited[idx] != 0) return;
      if (_isFloodNearWhite(work, idx * 4)) {
        visited[idx] = 1;
        queue[tail++] = idx;
      }
    }

    for (var x = 0; x < width; x++) {
      trySeed(x, 0);
      if (height > 1) trySeed(x, height - 1);
    }
    for (var y = 1; y < height - 1; y++) {
      trySeed(0, y);
      if (width > 1) trySeed(width - 1, y);
    }

    while (head < tail) {
      final idx = queue[head++];
      final x = idx % width;
      final y = idx ~/ width;

      if (x > 0) {
        final n = idx - 1;
        if (visited[n] == 0 && _isFloodNearWhite(work, n * 4)) {
          visited[n] = 1;
          queue[tail++] = n;
        }
      }
      if (x + 1 < width) {
        final n = idx + 1;
        if (visited[n] == 0 && _isFloodNearWhite(work, n * 4)) {
          visited[n] = 1;
          queue[tail++] = n;
        }
      }
      if (y > 0) {
        final n = idx - width;
        if (visited[n] == 0 && _isFloodNearWhite(work, n * 4)) {
          visited[n] = 1;
          queue[tail++] = n;
        }
      }
      if (y + 1 < height) {
        final n = idx + width;
        if (visited[n] == 0 && _isFloodNearWhite(work, n * 4)) {
          visited[n] = 1;
          queue[tail++] = n;
        }
      }
    }

    // Never erase an entirely white image.
    if (tail > 0 && tail < totalPixels) {
      whiteBorderStripped = true;
      removedBackgroundPixels = tail;

      // Clear removed background pixels.
      for (var i = 0; i < tail; i++) {
        final off = queue[i] * 4;
        work[off] = 0;
        work[off + 1] = 0;
        work[off + 2] = 0;
        work[off + 3] = 0;
      }

      // Soft anti-aliased fringe feathering on immediate 4-neighbors of removed pixels.
      for (var y = 0; y < height; y++) {
        final rowBase = y * width;
        for (var x = 0; x < width; x++) {
          final idx = rowBase + x;
          if (visited[idx] != 0) continue;
          final touchesRemoved = (x > 0 && visited[idx - 1] != 0) ||
              (x + 1 < width && visited[idx + 1] != 0) ||
              (y > 0 && visited[idx - width] != 0) ||
              (y + 1 < height && visited[idx + width] != 0);
          if (!touchesRemoved) continue;

          final off = idx * 4;
          final a = work[off + 3];
          if (a < _foregroundAlphaThreshold) continue;
          final r = work[off];
          final g = work[off + 1];
          final b = work[off + 2];
          final minC = math.min(r, math.min(g, b));
          final maxC = math.max(r, math.max(g, b));
          final chroma = maxC - minC;

          // Feather light neutral halo pixels sitting directly on the cut seam.
          if (minC > 205 && chroma < 34) {
            final distFromWhite =
                ((255 - r) + (255 - g) + (255 - b)) / (3.0 * 50.0);
            final keep = distFromWhite.clamp(0.0, 1.0);
            work[off + 3] = (a * keep).round().clamp(0, 255);
          }
        }
      }
    }
  }

  // Step 3: Compute tight foreground bounding box (`alpha >= 18`).
  var minX = width;
  var minY = height;
  var maxX = -1;
  var maxY = -1;
  for (var y = 0; y < height; y++) {
    final rowBase = y * width;
    for (var x = 0; x < width; x++) {
      if (work[(rowBase + x) * 4 + 3] >= _foregroundAlphaThreshold) {
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
  }

  if (maxX < minX || maxY < minY) {
    return SmartTrimResult(
      rgba: Uint8List.fromList(rgba.sublist(0, width * height * 4)),
      width: width,
      height: height,
      analysis: SmartTrimAnalysis(
        shapeKind: cornerCheck.shapeKind,
        cornerTransparentRatio: cornerCheck.cornerTransparentRatio,
        outerWhiteEdgeRatio: outerWhiteEdgeRatio,
        whiteEdgeCount: whiteEdgeCount,
        whiteBorderStripped: false,
        removedBackgroundPixels: 0,
        cropped: false,
        foregroundBounds: SmartTrimBounds.empty,
        sourceWidth: width,
        sourceHeight: height,
        outputWidth: width,
        outputHeight: height,
      ),
    );
  }

  final bounds = SmartTrimBounds(
    left: minX,
    top: minY,
    right: maxX + 1,
    bottom: maxY + 1,
  );
  final bw = bounds.width;
  final bh = bounds.height;
  final alreadyTightSquare = !whiteBorderStripped &&
      minX == 0 &&
      minY == 0 &&
      bw == width &&
      bh == height &&
      width == height;

  if (alreadyTightSquare) {
    return SmartTrimResult(
      rgba: work,
      width: width,
      height: height,
      analysis: SmartTrimAnalysis(
        shapeKind: cornerCheck.shapeKind,
        cornerTransparentRatio: cornerCheck.cornerTransparentRatio,
        outerWhiteEdgeRatio: outerWhiteEdgeRatio,
        whiteEdgeCount: whiteEdgeCount,
        whiteBorderStripped: false,
        removedBackgroundPixels: 0,
        cropped: false,
        foregroundBounds: bounds,
        sourceWidth: width,
        sourceHeight: height,
        outputWidth: width,
        outputHeight: height,
      ),
    );
  }

  final maxSide = math.max(bw, bh);
  final clampedMarginRatio = safetyMarginRatio.clamp(0.0, 0.25);
  final margin = clampedMarginRatio <= 0.0
      ? 0
      : math.max(maxSide >= 16 ? 1 : 0, (maxSide * clampedMarginRatio).round());
  final outSide = maxSide + margin * 2;
  final out = Uint8List(outSide * outSide * 4);
  final offsetX = (outSide - bw) ~/ 2;
  final offsetY = (outSide - bh) ~/ 2;

  for (var row = 0; row < bh; row++) {
    final srcStart = ((minY + row) * width + minX) * 4;
    final dstStart = ((offsetY + row) * outSide + offsetX) * 4;
    out.setRange(dstStart, dstStart + bw * 4, work, srcStart);
  }

  final cropped = minX > 0 ||
      minY > 0 ||
      maxX < width - 1 ||
      maxY < height - 1 ||
      width != height;

  return SmartTrimResult(
    rgba: out,
    width: outSide,
    height: outSide,
    analysis: SmartTrimAnalysis(
      shapeKind: cornerCheck.shapeKind,
      cornerTransparentRatio: cornerCheck.cornerTransparentRatio,
      outerWhiteEdgeRatio: outerWhiteEdgeRatio,
      whiteEdgeCount: whiteEdgeCount,
      whiteBorderStripped: whiteBorderStripped,
      removedBackgroundPixels: removedBackgroundPixels,
      cropped: cropped,
      foregroundBounds: bounds,
      sourceWidth: width,
      sourceHeight: height,
      outputWidth: outSide,
      outputHeight: outSide,
    ),
  );
}

/// Encodes straight (unpremultiplied) RGBA8888 pixels into a 32-bit PNG using
/// `dart:ui` (premultiplying RGB by alpha into a fresh buffer because
/// [ui.PixelFormat.rgba8888] expects premultiplied RGBA).
Future<Uint8List> encodeRgbaToPng(
  Uint8List straightRgba,
  int width,
  int height,
) async {
  final byteLen = width * height * 4;
  if (width <= 0 || height <= 0 || straightRgba.length < byteLen) {
    throw ArgumentError('Invalid RGBA buffer dimensions ($width x $height).');
  }
  final premultiplied = Uint8List(byteLen);
  for (var i = 0; i < byteLen; i += 4) {
    final a = straightRgba[i + 3];
    if (a == 255) {
      premultiplied[i] = straightRgba[i];
      premultiplied[i + 1] = straightRgba[i + 1];
      premultiplied[i + 2] = straightRgba[i + 2];
      premultiplied[i + 3] = 255;
    } else if (a > 0) {
      premultiplied[i] = (straightRgba[i] * a + 127) ~/ 255;
      premultiplied[i + 1] = (straightRgba[i + 1] * a + 127) ~/ 255;
      premultiplied[i + 2] = (straightRgba[i + 2] * a + 127) ~/ 255;
      premultiplied[i + 3] = a;
    }
  }
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    premultiplied,
    width,
    height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  final image = await completer.future;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('无法编码智能裁剪后的 PNG 图标');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

(int, int, int, bool, int) _cacheKeyForBytes(
  Uint8List bytes,
  bool stripWhiteBorder,
  double safetyMarginRatio,
) {
  var h1 = 0x811c9dc5;
  var h2 = 0x9e3779b9;
  for (var i = 0; i < bytes.length; i++) {
    final v = bytes[i];
    h1 = ((h1 ^ v) * 0x01000193) & 0x7fffffff;
    h2 = (((h2 << 5) + h2) ^ (v + (i & 0xff))) & 0x7fffffff;
  }
  final marginMillis = (safetyMarginRatio.clamp(0.0, 0.25) * 1000).round();
  return (bytes.length, h1, h2, stripWhiteBorder, marginMillis);
}

/// Decodes encoded image bytes (PNG/JPG/WebP/BMP), runs [analyzeAndTrimRgba],
/// and caches the trimmed PNG + analysis in an in-memory LRU cache keyed by
/// content hash so Studio slider drags remain silky 60fps.
Future<SmartTrimmedArtwork> smartTrimImageBytes(
  Uint8List encodedBytes, {
  bool stripWhiteBorder = true,
  double safetyMarginRatio = 0.04,
  bool useCache = true,
}) async {
  final key = _cacheKeyForBytes(
    encodedBytes,
    stripWhiteBorder,
    safetyMarginRatio,
  );
  if (useCache) {
    final cached = _smartTrimCache.remove(key);
    if (cached != null) {
      _smartTrimCache[key] = cached;
      return cached;
    }
  }

  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(
      encodedBytes,
      targetWidth: _maxSmartTrimDecodeEdge,
      allowUpscaling: false,
    );
    image = (await codec.getNextFrame()).image;
    final raw = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (raw == null) {
      throw StateError('无法读取图像像素数据');
    }
    final rgba = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
    final trimmed = analyzeAndTrimRgba(
      rgba,
      image.width,
      image.height,
      stripWhiteBorder: stripWhiteBorder,
      safetyMarginRatio: safetyMarginRatio,
    );
    final pngBytes = trimmed.wasModified
        ? await encodeRgbaToPng(trimmed.rgba, trimmed.width, trimmed.height)
        : encodedBytes;
    final result = SmartTrimmedArtwork(
      pngBytes: pngBytes,
      analysis: trimmed.analysis,
      wasModified: trimmed.wasModified,
    );

    if (useCache) {
      _smartTrimCache[key] = result;
      while (_smartTrimCache.length > _maxSmartTrimCacheEntries) {
        _smartTrimCache.remove(_smartTrimCache.keys.first);
      }
    }
    return result;
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

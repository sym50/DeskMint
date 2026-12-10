import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Curated visual presets for custom window backgrounds.
enum BackgroundEffectPreset {
  top(
    '顶部',
    veil: 0.14,
    topScrim: null,
    blurSigma: 0.0,
    panelOpacity: 0.84,
    topFade: true,
  ),
  clear(
    '清晰',
    veil: 0.22,
    topScrim: null,
    blurSigma: 0.0,
    panelOpacity: 0.74,
  ),
  soft(
    '柔和',
    veil: 0.36,
    topScrim: null,
    blurSigma: 6.0,
    panelOpacity: 0.78,
  ),
  blur(
    '模糊',
    veil: 0.28,
    topScrim: null,
    blurSigma: 18.0,
    panelOpacity: 0.80,
  ),
  fade(
    '淡出',
    veil: 0.52,
    topScrim: null,
    blurSigma: 10.0,
    panelOpacity: 0.84,
  );

  const BackgroundEffectPreset(
    this.label, {
    required this.veil,
    required this.topScrim,
    required this.blurSigma,
    required this.panelOpacity,
    this.topFade = false,
  });

  final String label;
  final double veil;
  final double? topScrim;
  final double blurSigma;
  final double panelOpacity;
  final bool topFade;

  static BackgroundEffectPreset fromName(String? name) {
    for (final preset in values) {
      if (preset.name == name) return preset;
    }
    return BackgroundEffectPreset.clear;
  }
}

/// Page visibility scopes for custom backgrounds.
class BackgroundScope {
  const BackgroundScope._();

  static const List<(String id, String label)> all = [
    ('library', '图标库'),
    ('iconPack', '图标包'),
    ('guard', '守护'),
    ('settings', '设置'),
    ('studio', '图标编辑器'),
    ('theme', '主题设置'),
  ];

  static const List<String> defaultIds = [
    'library',
    'iconPack',
    'guard',
    'settings',
    'studio',
    'theme',
  ];

  static Set<String> get validIds => {for (final entry in all) entry.$1};

  static String labelOf(String id) {
    for (final entry in all) {
      if (entry.$1 == id) return entry.$2;
    }
    return id;
  }
}

/// Normalizes a wallpaper file path into a stable per-file profile key.
String wallpaperProfileKey(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return '';
  final segments =
      trimmed.split(RegExp(r'[\\/]+')).where((part) => part.isNotEmpty);
  return segments.isEmpty ? '' : segments.last;
}

/// Immutable per-wallpaper configuration snapshot.
class BackgroundProfile {
  static const Object _unset = Object();

  final BackgroundEffectPreset effect;
  final String fit;
  final double x;
  final double y;
  final double veil;
  final double? topScrim;
  final double blur;
  final double panelOpacity;
  final double? navOpacity;
  final double? contentVeil;
  final bool adaptiveColor;

  const BackgroundProfile({
    this.effect = BackgroundEffectPreset.clear,
    this.fit = 'cover',
    this.x = 0.0,
    this.y = 0.0,
    this.veil = 0.22,
    this.topScrim,
    this.blur = 0.0,
    this.panelOpacity = 0.74,
    this.navOpacity,
    this.contentVeil,
    this.adaptiveColor = true,
  });

  BackgroundProfile copyWith({
    BackgroundEffectPreset? effect,
    String? fit,
    double? x,
    double? y,
    double? veil,
    Object? topScrim = _unset,
    double? blur,
    double? panelOpacity,
    Object? navOpacity = _unset,
    Object? contentVeil = _unset,
    bool? adaptiveColor,
  }) {
    return BackgroundProfile(
      effect: effect ?? this.effect,
      fit: fit ?? this.fit,
      x: x ?? this.x,
      y: y ?? this.y,
      veil: veil ?? this.veil,
      topScrim:
          identical(topScrim, _unset) ? this.topScrim : topScrim as double?,
      blur: blur ?? this.blur,
      panelOpacity: panelOpacity ?? this.panelOpacity,
      navOpacity: identical(navOpacity, _unset)
          ? this.navOpacity
          : navOpacity as double?,
      contentVeil: identical(contentVeil, _unset)
          ? this.contentVeil
          : contentVeil as double?,
      adaptiveColor: adaptiveColor ?? this.adaptiveColor,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'effect': effect.name,
        'fit': fit,
        'x': x,
        'y': y,
        'veil': veil,
        'topScrim': topScrim,
        'blur': blur,
        'panelOpacity': panelOpacity,
        'navOpacity': navOpacity,
        'contentVeil': contentVeil,
        'adaptiveColor': adaptiveColor,
      };

  factory BackgroundProfile.fromJson(Map<String, dynamic> json) {
    final effect = BackgroundEffectPreset.fromName(json['effect'] as String?);
    final rawFit = json['fit'];
    final fit = rawFit == 'contain' || rawFit == 'fill'
        ? rawFit as String
        : 'cover';

    double readDouble(String key, double fallback, double min, double max) {
      final value = json[key];
      return value is num && value.isFinite
          ? value.toDouble().clamp(min, max)
          : fallback;
    }

    double? readNullableDouble(String key, double min, double max) {
      final value = json[key];
      return value is num && value.isFinite
          ? value.toDouble().clamp(min, max)
          : null;
    }

    return BackgroundProfile(
      effect: effect,
      fit: fit,
      x: readDouble('x', 0.0, -1.0, 1.0),
      y: readDouble('y', 0.0, -1.0, 1.0),
      veil: readDouble('veil', effect.veil, 0.0, 0.9),
      topScrim: readNullableDouble('topScrim', 0.0, 0.9),
      blur: readDouble('blur', effect.blurSigma, 0.0, 28.0),
      panelOpacity: readDouble('panelOpacity', effect.panelOpacity, 0.2, 1.0),
      navOpacity: readNullableDouble('navOpacity', 0.2, 1.0),
      contentVeil: readNullableDouble('contentVeil', 0.0, 0.9),
      adaptiveColor: json['adaptiveColor'] is bool
          ? json['adaptiveColor'] as bool
          : true,
    );
  }
}

/// Computes an adaptive top header scrim opacity from wallpaper luminance.
double autoTopScrimFor(double luminance, bool dark) {
  final lum = luminance.isFinite ? luminance.clamp(0.0, 1.0) : 0.5;
  if (dark) {
    return (0.22 + lum * 0.40).clamp(0.18, 0.72);
  }
  return (0.24 + (1.0 - lum) * 0.40).clamp(0.20, 0.74);
}

/// Computes an adaptive content-page readability veil from wallpaper luminance.
double autoContentVeilFor(double luminance, bool dark) {
  final lum = luminance.isFinite ? luminance.clamp(0.0, 1.0) : 0.5;
  if (dark) {
    return (0.10 + lum * 0.28).clamp(0.08, 0.45);
  }
  return (0.12 + (1.0 - lum) * 0.28).clamp(0.10, 0.48);
}

/// Decodes a small 32x32 thumbnail of [path] to compute average luminance and
/// a subtle dominant hue color for adaptive theme tinting.
Future<({Color tint, double luminance})?> sampleWallpaperMetrics(
  String path,
) async {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return null;
  final file = File(trimmed);
  if (!await file.exists()) return null;

  try {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        final codec = await descriptor.instantiateCodec(
          targetWidth: 32,
          targetHeight: 32,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (data == null || data.lengthInBytes < 4) return null;
            final rgba = data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
            return _computeMetricsFromRgba(rgba);
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
}

({Color tint, double luminance})? _computeMetricsFromRgba(List<int> rgba) {
  const bucketCount = 24;
  final bucketWeight = List<double>.filled(bucketCount, 0.0);
  final bucketR = List<double>.filled(bucketCount, 0.0);
  final bucketG = List<double>.filled(bucketCount, 0.0);
  final bucketB = List<double>.filled(bucketCount, 0.0);

  var totalWeight = 0.0;
  var totalLum = 0.0;
  var sumR = 0.0;
  var sumG = 0.0;
  var sumB = 0.0;
  var chromaticWeight = 0.0;

  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final a = rgba[i + 3];
    if (a < 16) continue;
    final alpha = a / 255.0;
    final r = rgba[i] / 255.0;
    final g = rgba[i + 1] / 255.0;
    final b = rgba[i + 2] / 255.0;

    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    totalWeight += alpha;
    totalLum += lum * alpha;
    sumR += r * alpha;
    sumG += g * alpha;
    sumB += b * alpha;

    final hsl = HSLColor.fromColor(
      Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]),
    );
    if (hsl.saturation > 0.08 && hsl.lightness > 0.06 && hsl.lightness < 0.94) {
      final midtone = 1.0 - (2.0 * hsl.lightness - 1.0).abs() * 0.6;
      final weight = alpha * hsl.saturation * hsl.saturation * midtone;
      final index =
          ((hsl.hue / 360.0) * bucketCount).floor() % bucketCount;
      bucketWeight[index] += weight;
      bucketR[index] += r * weight;
      bucketG[index] += g * weight;
      bucketB[index] += b * weight;
      chromaticWeight += weight;
    }
  }

  if (totalWeight <= 0) return null;
  final avgLuminance = (totalLum / totalWeight).clamp(0.0, 1.0);

  Color tint;
  if (chromaticWeight > totalWeight * 0.005) {
    var bestIndex = 0;
    var bestScore = -1.0;
    for (var i = 0; i < bucketCount; i++) {
      final prev = (i + bucketCount - 1) % bucketCount;
      final next = (i + 1) % bucketCount;
      final score =
          bucketWeight[i] + 0.35 * (bucketWeight[prev] + bucketWeight[next]);
      if (score > bestScore) {
        bestScore = score;
        bestIndex = i;
      }
    }
    final prev = (bestIndex + bucketCount - 1) % bucketCount;
    final next = (bestIndex + 1) % bucketCount;
    final clusterWeight =
        bucketWeight[bestIndex] + bucketWeight[prev] + bucketWeight[next];
    final avgR = clusterWeight > 0
        ? (bucketR[bestIndex] + bucketR[prev] + bucketR[next]) / clusterWeight
        : sumR / totalWeight;
    final avgG = clusterWeight > 0
        ? (bucketG[bestIndex] + bucketG[prev] + bucketG[next]) / clusterWeight
        : sumG / totalWeight;
    final avgB = clusterWeight > 0
        ? (bucketB[bestIndex] + bucketB[prev] + bucketB[next]) / clusterWeight
        : sumB / totalWeight;

    final raw = Color.fromARGB(
      255,
      (avgR * 255).round().clamp(0, 255),
      (avgG * 255).round().clamp(0, 255),
      (avgB * 255).round().clamp(0, 255),
    );
    final hsl = HSLColor.fromColor(raw);
    tint = hsl
        .withSaturation(hsl.saturation.clamp(0.18, 0.52))
        .withLightness(0.50)
        .toColor();
  } else {
    tint = Color.fromARGB(
      255,
      ((sumR / totalWeight) * 255).round().clamp(0, 255),
      ((sumG / totalWeight) * 255).round().clamp(0, 255),
      ((sumB / totalWeight) * 255).round().clamp(0, 255),
    );
  }

  return (tint: tint, luminance: avgLuminance);
}

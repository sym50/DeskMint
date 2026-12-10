import 'dart:math' as math;
import 'dart:typed_data';

import 'package:deskmint/services/icon_shape.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  IconShape classify(bool Function(double, double) inside,
      {int width = 64, int height = 64}) {
    final rgba = ByteData(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final dx = ((x + .5) / width * 2 - 1).abs();
        final dy = ((y + .5) / height * 2 - 1).abs();
        rgba.setUint8((y * width + x) * 4 + 3, inside(dx, dy) ? 255 : 28);
      }
    }
    return classifyIconAlpha(rgba, width, height);
  }

  test('only a clear square plate is eligible for automatic masking', () {
    expect(classify((x, y) => true), IconShape.squarePlate);
    expect(classify((x, y) => math.pow(x, 5.2) + math.pow(y, 5.2) <= 1),
        IconShape.roundedPlate);
    expect(classify((x, y) => x * x + y * y <= 1), IconShape.preserve);
    expect(classify((x, y) => x + y <= 1), IconShape.preserve);
    expect(classify((x, y) => true, width: 64, height: 48), IconShape.preserve);
    expect(classify((x, y) => true, width: 16, height: 16), IconShape.preserve);
  });

  test('computeAutoEdgeFitAlpha fits square/rounded plates edge-to-edge and skips irregular shapes',
      () {
    ByteData makeAlpha(bool Function(double, double) inside) {
      const w = 64, h = 64;
      final rgba = ByteData(w * h * 4);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final dx = ((x + .5) / w * 2 - 1).abs();
          final dy = ((y + .5) / h * 2 - 1).abs();
          rgba.setUint8((y * w + x) * 4 + 3, inside(dx, dy) ? 255 : 0);
        }
      }
      return rgba;
    }

    // Pure square plate -> exact 100%, Apple squircle radius 24, fill true.
    final sqFit = computeAutoEdgeFitAlpha(makeAlpha((x, y) => true), 64, 64);
    expect(sqFit, isNotNull);
    expect(sqFit!.scale, 100.0);
    expect(sqFit.radius, 24.0);
    expect(sqFit.fill, isTrue);

    // Rounder superellipse (p=4.6 < DeskMint's 5.2) -> automatically boosts scale > 100% to cover corners.
    final roundedFit = computeAutoEdgeFitAlpha(
      makeAlpha((x, y) => math.pow(x, 4.6) + math.pow(y, 4.6) <= 1),
      64,
      64,
    );
    expect(roundedFit, isNotNull);
    expect(roundedFit!.scale, greaterThan(100.0));
    expect(roundedFit.scale, lessThanOrEqualTo(116.0));
    expect(roundedFit.radius, 24.0);
    expect(roundedFit.fill, isTrue);

    // Outer squircle radius mapping: 0% square, 24% Apple squircle (5.2), 50% circle (2.0).
    expect(outerSquircleExponent(0.0), greaterThan(100.0));
    expect(outerSquircleExponent(24.0), closeTo(5.2, 1e-6));
    expect(outerSquircleExponent(50.0), closeTo(2.0, 1e-6));

    // Circle -> irregular, stays at default 76%.
    final circleFit = computeAutoEdgeFitAlpha(
      makeAlpha((x, y) => x * x + y * y <= 1),
      64,
      64,
    );
    expect(circleFit, isNull);
  });
}

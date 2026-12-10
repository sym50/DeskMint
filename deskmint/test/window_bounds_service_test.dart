import 'dart:ui';

import 'package:deskmint/services/window_bounds_service.dart';
import 'package:deskmint/src/rust/icon_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const primary100 = MonitorWorkArea(
    physicalWorkArea: Rect.fromLTRB(0, 0, 1920, 1040),
    scale: 1.0,
    isPrimary: true,
  );
  const leftSecondary100 = MonitorWorkArea(
    physicalWorkArea: Rect.fromLTRB(-1920, 0, 0, 1040),
    scale: 1.0,
    isPrimary: false,
  );
  const rightSecondary150 = MonitorWorkArea(
    physicalWorkArea: Rect.fromLTRB(1920, 0, 4480, 1400),
    scale: 1.5,
    isPrimary: false,
  );

  group('resolveWindowBounds', () {
    test('disconnected right secondary monitor centers window on primary', () {
      final saved = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(2150, 140, 980, 660),
        dpr: 1.0,
      );

      final resolved = resolveWindowBounds(
        saved: saved,
        monitors: const [primary100],
        currentDpr: 1.0,
      );

      expect(resolved.centeredOnPrimary, isTrue);
      expect(resolved.targetScale, 1.0);
      expect(resolved.physicalRect.width, 980);
      expect(resolved.physicalRect.height, 660);
      expect(resolved.physicalRect.left, closeTo((1920 - 980) / 2, 0.01));
      expect(resolved.physicalRect.top, closeTo((1040 - 660) / 2, 0.01));
    });

    test('connected left secondary monitor preserves negative X coordinate',
        () {
      final saved = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(-1500, 120, 980, 660),
        dpr: 1.0,
      );

      final resolved = resolveWindowBounds(
        saved: saved,
        monitors: const [leftSecondary100, primary100],
        currentDpr: 1.0,
      );

      expect(resolved.centeredOnPrimary, isFalse);
      expect(resolved.targetScale, 1.0);
      expect(resolved.physicalRect, const Rect.fromLTWH(-1500, 120, 980, 660));
    });

    test('oversized window is clamped to work area and respects minimum size',
        () {
      final oversized = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(120, 80, 2600, 1600),
        dpr: 1.0,
      );
      final resolvedOversized = resolveWindowBounds(
        saved: oversized,
        monitors: const [primary100],
        currentDpr: 1.0,
      );

      expect(resolvedOversized.centeredOnPrimary, isFalse);
      expect(resolvedOversized.physicalRect,
          const Rect.fromLTWH(0, 0, 1920, 1040));

      final undersized = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(200, 100, 200, 300),
        dpr: 1.0,
      );
      final resolvedUndersized = resolveWindowBounds(
        saved: undersized,
        monitors: const [primary100],
        currentDpr: 1.0,
      );

      expect(resolvedUndersized.centeredOnPrimary, isFalse);
      expect(
        resolvedUndersized.physicalRect,
        const Rect.fromLTWH(
          200,
          100,
          WindowBoundsService.minimumWidth,
          WindowBoundsService.minimumHeight,
        ),
      );
    });

    test('legacy window_bounds.json without dpr/px fields restores accurately',
        () {
      final legacy = SavedWindowBounds.tryFromJson({
        'x': 240,
        'y': 110,
        'w': 1024,
        'h': 700,
      });
      expect(legacy, isNotNull);
      expect(legacy!.dpr, isNull);
      expect(legacy.pxX, isNull);

      final resolved = resolveWindowBounds(
        saved: legacy,
        monitors: const [primary100],
        currentDpr: 1.0,
      );

      expect(resolved.centeredOnPrimary, isFalse);
      expect(resolved.physicalRect, const Rect.fromLTWH(240, 110, 1024, 700));

      // Verify newly serialized JSON remains backward compatible with legacy readers.
      final modern = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(240, 110, 1024, 700),
        dpr: 1.25,
      );
      final json = modern.toJson();
      expect(json['x'], 240);
      expect(json['y'], 110);
      expect(json['w'], 1024);
      expect(json['h'], 700);
      expect(json['dpr'], 1.25);
      expect(json['px_x'], 300);
      expect(json['px_y'], 137.5);
      expect(json['px_w'], 1280);
      expect(json['px_h'], 875);
    });

    test('mixed DPI preserves logical size and physical placement without drift',
        () {
      // Saved on 150% secondary monitor (2560x1400 work area at x=1920..4480).
      // Physical rect = (2100, 120, 1500, 1050) => logical rect at 1.5x = (1400, 80, 1000, 700).
      final savedOn150 = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(1400, 80, 1000, 700),
        dpr: 1.5,
      );
      expect(savedOn150.pxX, closeTo(2100, 0.01));
      expect(savedOn150.pxY, closeTo(120, 0.01));
      expect(savedOn150.pxW, closeTo(1500, 0.01));
      expect(savedOn150.pxH, closeTo(1050, 0.01));

      // Reopen when initial Flutter view starts on 100% primary (currentDpr = 1.0).
      final resolved = resolveWindowBounds(
        saved: savedOn150,
        monitors: const [primary100, rightSecondary150],
        currentDpr: 1.0,
      );

      expect(resolved.centeredOnPrimary, isFalse);
      expect(resolved.targetScale, 1.5);
      expect(
        resolved.physicalRect,
        const Rect.fromLTWH(2100, 120, 1500, 1050),
      );
      // Initial setBounds while window is still at 1.0x DPR sends physical coords.
      expect(
        resolved.logicalRectForDpr(1.0),
        const Rect.fromLTWH(2100, 120, 1500, 1050),
      );
      // Re-sync setBounds after WM_DPICHANGED updates DPR to 1.5x sends exact logical coords.
      expect(
        resolved.logicalRectForDpr(1.5),
        const Rect.fromLTWH(1400, 80, 1000, 700),
      );

      // If 150% secondary is disconnected, window falls back centered on 100% primary
      // with the same 1000x700 logical size (1000x700 physical at 1.0x).
      final fallback = resolveWindowBounds(
        saved: savedOn150,
        monitors: const [primary100],
        currentDpr: 1.0,
      );
      expect(fallback.centeredOnPrimary, isTrue);
      expect(fallback.targetScale, 1.0);
      expect(fallback.physicalRect.width, 1000);
      expect(fallback.physicalRect.height, 700);
      expect(fallback.physicalRect.left, closeTo(460, 0.01));
      expect(fallback.physicalRect.top, closeTo(170, 0.01));
    });

    test('titlebar off-top or off-bottom edge is nudged into reachable area',
        () {
      // Off-top edge: titlebar above workArea.top while body intersects monitor.
      final offTop = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(260, -40, 980, 660),
        dpr: 1.0,
      );
      final resolvedTop = resolveWindowBounds(
        saved: offTop,
        monitors: const [primary100],
        currentDpr: 1.0,
      );
      expect(resolvedTop.centeredOnPrimary, isFalse);
      expect(resolvedTop.physicalRect.left, 260);
      expect(resolvedTop.physicalRect.top, 0);

      // Off-bottom edge: titlebar mostly hidden below workArea.bottom.
      final offBottom = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(260, 1030, 980, 660),
        dpr: 1.0,
      );
      final resolvedBottom = resolveWindowBounds(
        saved: offBottom,
        monitors: const [primary100],
        currentDpr: 1.0,
      );
      expect(resolvedBottom.centeredOnPrimary, isFalse);
      expect(resolvedBottom.physicalRect.left, 260);
      expect(resolvedBottom.physicalRect.top, lessThanOrEqualTo(1040 - 36));
      expect(resolvedBottom.physicalRect.top, greaterThanOrEqualTo(0));

      // Completely below bottom edge (disconnected bottom monitor) -> centered on primary.
      final totallyBelow = SavedWindowBounds.fromLogicalRect(
        const Rect.fromLTWH(260, 1100, 980, 660),
        dpr: 1.0,
      );
      final resolvedBelow = resolveWindowBounds(
        saved: totallyBelow,
        monitors: const [primary100],
        currentDpr: 1.0,
      );
      expect(resolvedBelow.centeredOnPrimary, isTrue);
    });

    test('MonitorWorkArea converts Rust DisplayWorkArea DPI to scale', () {
      final monitor = MonitorWorkArea.fromDisplayWorkArea(
        const DisplayWorkArea(
          left: 1920,
          top: 0,
          right: 4480,
          bottom: 1400,
          dpi: 144,
          isPrimary: false,
        ),
      );
      expect(monitor.physicalWorkArea, const Rect.fromLTRB(1920, 0, 4480, 1400));
      expect(monitor.scale, closeTo(1.5, 0.001));
      expect(monitor.isPrimary, isFalse);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:window_manager/window_manager.dart';

import '../src/rust/icon_actions.dart';
import 'shortcut_library.dart';

/// 单个显示器的物理工作区与 DPI 缩放信息
class MonitorWorkArea {
  final Rect physicalWorkArea;
  final double scale;
  final bool isPrimary;

  const MonitorWorkArea({
    required this.physicalWorkArea,
    required this.scale,
    required this.isPrimary,
  });

  factory MonitorWorkArea.fromDisplayWorkArea(DisplayWorkArea area) =>
      MonitorWorkArea(
        physicalWorkArea: Rect.fromLTRB(
          area.left.toDouble(),
          area.top.toDouble(),
          area.right.toDouble(),
          area.bottom.toDouble(),
        ),
        scale: area.dpi > 0 ? area.dpi / 96.0 : 1.0,
        isPrimary: area.isPrimary,
      );
}

/// 持久化的窗口几何信息，同时兼容旧版 `{x, y, w, h}` 与新版物理像素/DPI 字段
class SavedWindowBounds {
  final double? x;
  final double? y;
  final double w;
  final double h;
  final double? dpr;
  final double? pxX;
  final double? pxY;
  final double? pxW;
  final double? pxH;

  const SavedWindowBounds({
    this.x,
    this.y,
    required this.w,
    required this.h,
    this.dpr,
    this.pxX,
    this.pxY,
    this.pxW,
    this.pxH,
  });

  factory SavedWindowBounds.fromLogicalRect(Rect rect, {required double dpr}) {
    final safeDpr = (dpr.isFinite && dpr > 0) ? dpr : 1.0;
    return SavedWindowBounds(
      x: rect.left,
      y: rect.top,
      w: rect.width,
      h: rect.height,
      dpr: safeDpr,
      pxX: rect.left * safeDpr,
      pxY: rect.top * safeDpr,
      pxW: rect.width * safeDpr,
      pxH: rect.height * safeDpr,
    );
  }

  static double? _finiteDouble(dynamic value) {
    if (value is! num) return null;
    final d = value.toDouble();
    return d.isFinite ? d : null;
  }

  static SavedWindowBounds? tryFromJson(Map<String, dynamic> map) {
    final rawDpr = _finiteDouble(map['dpr']);
    final dpr = (rawDpr != null && rawDpr > 0) ? rawDpr : null;
    final pxW = _finiteDouble(map['px_w']);
    final pxH = _finiteDouble(map['px_h']);
    var w = _finiteDouble(map['w']);
    var h = _finiteDouble(map['h']);
    if ((w == null || w <= 0) && pxW != null && pxW > 0 && dpr != null) {
      w = pxW / dpr;
    }
    if ((h == null || h <= 0) && pxH != null && pxH > 0 && dpr != null) {
      h = pxH / dpr;
    }
    if (w == null || h == null || w <= 0 || h <= 0) {
      return null;
    }
    return SavedWindowBounds(
      x: _finiteDouble(map['x']),
      y: _finiteDouble(map['y']),
      w: w,
      h: h,
      dpr: dpr,
      pxX: _finiteDouble(map['px_x']),
      pxY: _finiteDouble(map['px_y']),
      pxW: (pxW != null && pxW > 0) ? pxW : null,
      pxH: (pxH != null && pxH > 0) ? pxH : null,
    );
  }

  Map<String, dynamic> toJson() => {
        if (x != null) 'x': x,
        if (y != null) 'y': y,
        'w': w,
        'h': h,
        if (dpr != null) 'dpr': dpr,
        if (pxX != null) 'px_x': pxX,
        if (pxY != null) 'px_y': pxY,
        if (pxW != null) 'px_w': pxW,
        if (pxH != null) 'px_h': pxH,
      };
}

/// 解析后的窗口目标物理矩形与目标显示器缩放
class ResolvedWindowBounds {
  final Rect physicalRect;
  final double targetScale;
  final bool centeredOnPrimary;

  const ResolvedWindowBounds({
    required this.physicalRect,
    required this.targetScale,
    required this.centeredOnPrimary,
  });

  /// 按指定窗口 DPR 转换为 `window_manager` 期望的逻辑坐标矩形
  Rect logicalRectForDpr(double dpr) {
    final effectiveDpr = (dpr.isFinite && dpr > 0) ? dpr : 1.0;
    return Rect.fromLTWH(
      physicalRect.left / effectiveDpr,
      physicalRect.top / effectiveDpr,
      physicalRect.width / effectiveDpr,
      physicalRect.height / effectiveDpr,
    );
  }
}

/// 根据当前实时显示器工作区计算最终窗口位置与尺寸
ResolvedWindowBounds resolveWindowBounds({
  required SavedWindowBounds? saved,
  required List<MonitorWorkArea> monitors,
  required double currentDpr,
  double minWidth = WindowBoundsService.minimumWidth,
  double minHeight = WindowBoundsService.minimumHeight,
  double defaultWidth = WindowBoundsService.defaultWidth,
  double defaultHeight = WindowBoundsService.defaultHeight,
}) {
  final safeDpr = (currentDpr.isFinite && currentDpr > 0) ? currentDpr : 1.0;
  final logicalW = math.max(saved?.w ?? defaultWidth, minWidth);
  final logicalH = math.max(saved?.h ?? defaultHeight, minHeight);

  final validMonitors = monitors
      .where((m) =>
          m.physicalWorkArea.width > 0 &&
          m.physicalWorkArea.height > 0 &&
          m.scale.isFinite &&
          m.scale > 0)
      .toList();
  if (validMonitors.isEmpty) {
    return ResolvedWindowBounds(
      physicalRect: Rect.fromLTWH(
        0,
        0,
        logicalW * safeDpr,
        logicalH * safeDpr,
      ),
      targetScale: safeDpr,
      centeredOnPrimary: true,
    );
  }

  MonitorWorkArea? matchedMonitor;
  double? savedPxX;
  double? savedPxY;

  if (saved != null) {
    final savedDpr =
        (saved.dpr != null && saved.dpr!.isFinite && saved.dpr! > 0)
            ? saved.dpr!
            : safeDpr;
    savedPxX = saved.pxX ?? (saved.x != null ? saved.x! * savedDpr : null);
    savedPxY = saved.pxY ?? (saved.y != null ? saved.y! * savedDpr : null);

    if (savedPxX != null &&
        savedPxY != null &&
        savedPxX.isFinite &&
        savedPxY.isFinite) {
      final savedPhysW = saved.pxW ?? (logicalW * savedDpr);
      final savedPhysH = saved.pxH ?? (logicalH * savedDpr);
      final titlebarCenterX = savedPxX + savedPhysW / 2.0;

      // 第一优先级：标题栏在某块活动显示器工作区内可直接触及
      double bestScore = -1;
      bool bestHasCenter = false;
      for (final m in validMonitors) {
        final work = m.physicalWorkArea;
        final minHoriz =
            math.min(120.0 * m.scale, math.min(savedPhysW, work.width));
        final horizOverlap = math.min(savedPxX + savedPhysW, work.right) -
            math.max(savedPxX, work.left);
        final topReachable = savedPxY >= work.top - 8.0 * m.scale &&
            savedPxY <= work.bottom - 24.0 * m.scale;
        if (horizOverlap < minHoriz || !topReachable) continue;

        final titlebarCenterY = savedPxY + 18.0 * m.scale;
        final containsCenter = titlebarCenterX >= work.left &&
            titlebarCenterX <= work.right &&
            titlebarCenterY >= work.top - 8.0 * m.scale &&
            titlebarCenterY <= work.bottom;

        final better = matchedMonitor == null ||
            (containsCenter && !bestHasCenter) ||
            (containsCenter == bestHasCenter && horizOverlap > bestScore) ||
            (containsCenter == bestHasCenter &&
                horizOverlap == bestScore &&
                m.isPrimary &&
                !matchedMonitor.isPrimary);
        if (better) {
          matchedMonitor = m;
          bestHasCenter = containsCenter;
          bestScore = horizOverlap;
        }
      }

      // 第二优先级：窗口主体仍在某块显示器内，但标题栏被挤出上/下边缘，轻推回工作区
      if (matchedMonitor == null) {
        double bestArea = 0;
        for (final m in validMonitors) {
          final work = m.physicalWorkArea;
          final minHoriz =
              math.min(120.0 * m.scale, math.min(savedPhysW, work.width));
          final horizOverlap = math.min(savedPxX + savedPhysW, work.right) -
              math.max(savedPxX, work.left);
          final vertOverlap = math.min(savedPxY + savedPhysH, work.bottom) -
              math.max(savedPxY, work.top);
          if (horizOverlap < minHoriz || vertOverlap <= 0) continue;
          final area = horizOverlap * vertOverlap;
          if (matchedMonitor == null ||
              area > bestArea ||
              (area == bestArea && m.isPrimary && !matchedMonitor.isPrimary)) {
            matchedMonitor = m;
            bestArea = area;
          }
        }
      }
    }
  }

  if (matchedMonitor != null && savedPxX != null && savedPxY != null) {
    final work = matchedMonitor.physicalWorkArea;
    final scale = matchedMonitor.scale;
    final desiredPhysW = logicalW * scale;
    final desiredPhysH = logicalH * scale;
    final minPhysW = math.min(minWidth * scale, work.width);
    final minPhysH = math.min(minHeight * scale, work.height);
    final physW = desiredPhysW.clamp(minPhysW, work.width).toDouble();
    final physH = desiredPhysH.clamp(minPhysH, work.height).toDouble();
    final titlebarHeight = math.min(36.0 * scale, physH);
    final minFinalHoriz = math.min(120.0 * scale, physW);

    final double finalX = desiredPhysW > work.width
        ? work.left
        : savedPxX
            .clamp(
              work.left - (physW - minFinalHoriz),
              work.right - minFinalHoriz,
            )
            .toDouble();
    final double finalY = desiredPhysH > work.height
        ? work.top
        : savedPxY.clamp(work.top, work.bottom - titlebarHeight).toDouble();

    return ResolvedWindowBounds(
      physicalRect: Rect.fromLTWH(finalX, finalY, physW, physH),
      targetScale: scale,
      centeredOnPrimary: false,
    );
  }

  final primary = validMonitors.firstWhere(
    (m) => m.isPrimary,
    orElse: () => validMonitors.first,
  );
  final work = primary.physicalWorkArea;
  final scale = primary.scale;
  final minPhysW = math.min(minWidth * scale, work.width);
  final minPhysH = math.min(minHeight * scale, work.height);
  final physW = (logicalW * scale).clamp(minPhysW, work.width).toDouble();
  final physH = (logicalH * scale).clamp(minPhysH, work.height).toDouble();
  final finalX = work.left + (work.width - physW) / 2.0;
  final finalY = work.top + (work.height - physH) / 2.0;

  return ResolvedWindowBounds(
    physicalRect: Rect.fromLTWH(finalX, finalY, physW, physH),
    targetScale: scale,
    centeredOnPrimary: true,
  );
}

/// 窗口几何记忆服务：基于当前实时显示器工作区恢复位置与尺寸，兼容混合 DPI 与副屏负坐标
class WindowBoundsService with WindowListener {
  static const minimumWidth = 460.0;
  static const minimumHeight = 600.0;
  static const defaultWidth = 980.0;
  static const defaultHeight = 660.0;

  Timer? _pendingSave;
  Future<void> _writes = Future.value();
  Rect? _lastSaved;
  double? _lastSavedDpr;

  File get _boundsFile {
    final base =
        Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
    return File(
        '$base${Platform.pathSeparator}DeskMint${Platform.pathSeparator}window_bounds.json');
  }

  static double _readCurrentDpr() {
    final views = PlatformDispatcher.instance.views;
    if (views.isEmpty) return 1.0;
    final dpr = views.first.devicePixelRatio;
    return (dpr.isFinite && dpr > 0) ? dpr : 1.0;
  }

  Future<SavedWindowBounds?> _loadSavedBounds() async {
    try {
      final file = _boundsFile;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return SavedWindowBounds.tryFromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<List<MonitorWorkArea>> _queryMonitors() async {
    if (!Platform.isWindows) return const [];
    try {
      await ShortcutLibrary.initialize();
      final areas = await listDisplayWorkAreas();
      return areas
          .map(MonitorWorkArea.fromDisplayWorkArea)
          .where((m) =>
              m.physicalWorkArea.width > 0 &&
              m.physicalWorkArea.height > 0 &&
              m.scale.isFinite &&
              m.scale > 0)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> restoreOrCenter() async {
    final saved = await _loadSavedBounds();
    final monitors = await _queryMonitors();

    if (monitors.isEmpty) {
      if (saved != null) {
        final size = Size(
          math.max(saved.w, minimumWidth),
          math.max(saved.h, minimumHeight),
        );
        await windowManager.setSize(size);
      }
      await windowManager.center();
      return;
    }

    try {
      final currentDpr = _readCurrentDpr();
      final resolved = resolveWindowBounds(
        saved: saved,
        monitors: monitors,
        currentDpr: currentDpr,
      );
      await windowManager.setBounds(resolved.logicalRectForDpr(currentDpr));
      if ((resolved.targetScale - currentDpr).abs() > 0.01) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final updatedDpr = _readCurrentDpr();
        if ((updatedDpr - currentDpr).abs() > 0.01) {
          await windowManager.setBounds(resolved.logicalRectForDpr(updatedDpr));
        }
      }
    } catch (_) {
      await windowManager.center();
    }
  }

  Future<void> _saveCurrent() async {
    try {
      if (await windowManager.isMinimized() ||
          await windowManager.isMaximized()) {
        return;
      }
      final r = await windowManager.getBounds();
      final dpr = _readCurrentDpr();
      if (r.width <= 0 || r.height <= 0) return;
      if (r == _lastSaved && dpr == _lastSavedDpr) return;
      final saved = SavedWindowBounds.fromLogicalRect(r, dpr: dpr);
      final file = _boundsFile;
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(jsonEncode(saved.toJson()), flush: true);
      await temporary.rename(file.path);
      _lastSaved = r;
      _lastSavedDpr = dpr;
    } catch (_) {}
  }

  Future<void> saveNow() {
    _pendingSave?.cancel();
    return _writes = _writes.then((_) => _saveCurrent());
  }

  void _scheduleSave() {
    _pendingSave?.cancel();
    _pendingSave = Timer(const Duration(milliseconds: 180), saveNow);
  }

  void attach() => windowManager.addListener(this);

  void detach() {
    _pendingSave?.cancel();
    windowManager.removeListener(this);
  }

  @override
  void onWindowMove() => _scheduleSave();

  @override
  void onWindowResize() => _scheduleSave();

  @override
  void onWindowMoved() => saveNow();

  @override
  void onWindowResized() => saveNow();
}

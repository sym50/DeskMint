// GENERATED CODE - DO NOT MODIFY BY HAND.
// Generated from vendored Lucide 0.468.0 (ISC) SVGs & CSS in assets/lucide.
// Regenerate with: dart tools/generate_flutter_icons.dart

import 'dart:ui';

enum LucideIconId {
  aLargeSmall,
  appWindow,
  arrowLeft,
  arrowRight,
  check,
  chevronRight,
  chevronsUpDown,
  cloud,
  cornerUpRight,
  download,
  droplet,
  ellipsis,
  ellipsisVertical,
  fileText,
  folderOpen,
  grid2x2,
  grip,
  hardDrive,
  history,
  image,
  layers,
  layoutGrid,
  listChecks,
  monitor,
  moon,
  music,
  package,
  palette,
  panelLeft,
  plus,
  power,
  redo2,
  refreshCcw,
  rotateCcw,
  rotateCw,
  save,
  search,
  settings,
  shield,
  shieldCheck,
  slidersHorizontal,
  sparkles,
  sun,
  sunMoon,
  trash2,
  type,
  undo2,
  upload,
  x,
}

int lucideCodePointFor(LucideIconId id) => switch (id) {
      LucideIconId.aLargeSmall => 0xe58b,
      LucideIconId.appWindow => 0xe42a,
      LucideIconId.arrowLeft => 0xe04c,
      LucideIconId.arrowRight => 0xe04d,
      LucideIconId.check => 0xe070,
      LucideIconId.chevronRight => 0xe073,
      LucideIconId.chevronsUpDown => 0xe210,
      LucideIconId.cloud => 0xe08c,
      LucideIconId.cornerUpRight => 0xe0ac,
      LucideIconId.download => 0xe0b6,
      LucideIconId.droplet => 0xe0b8,
      LucideIconId.ellipsis => 0xe0ba,
      LucideIconId.ellipsisVertical => 0xe0bb,
      LucideIconId.fileText => 0xe0d0,
      LucideIconId.folderOpen => 0xe246,
      LucideIconId.grid2x2 => 0xe503,
      LucideIconId.grip => 0xe3b4,
      LucideIconId.hardDrive => 0xe0f0,
      LucideIconId.history => 0xe1f4,
      LucideIconId.image => 0xe0f9,
      LucideIconId.layers => 0xe52d,
      LucideIconId.layoutGrid => 0xe104,
      LucideIconId.listChecks => 0xe1cf,
      LucideIconId.monitor => 0xe120,
      LucideIconId.moon => 0xe121,
      LucideIconId.music => 0xe125,
      LucideIconId.package => 0xe12c,
      LucideIconId.palette => 0xe1dc,
      LucideIconId.panelLeft => 0xe12d,
      LucideIconId.plus => 0xe140,
      LucideIconId.power => 0xe143,
      LucideIconId.redo2 => 0xe29f,
      LucideIconId.refreshCcw => 0xe147,
      LucideIconId.rotateCcw => 0xe14b,
      LucideIconId.rotateCw => 0xe14c,
      LucideIconId.save => 0xe150,
      LucideIconId.search => 0xe154,
      LucideIconId.settings => 0xe157,
      LucideIconId.shield => 0xe15b,
      LucideIconId.shieldCheck => 0xe1fe,
      LucideIconId.slidersHorizontal => 0xe299,
      LucideIconId.sparkles => 0xe416,
      LucideIconId.sun => 0xe17b,
      LucideIconId.sunMoon => 0xe2b1,
      LucideIconId.trash2 => 0xe18d,
      LucideIconId.type => 0xe197,
      LucideIconId.undo2 => 0xe2a0,
      LucideIconId.upload => 0xe19d,
      LucideIconId.x => 0xe1b1,
    };

class LucideVectorData {
  const LucideVectorData({
    required this.stroke,
    this.fill,
    this.tint,
  });

  final Path stroke;
  final Path? fill;
  final Path? tint;
}

final Map<LucideIconId, LucideVectorData> _cache =
    <LucideIconId, LucideVectorData>{};

LucideVectorData lucideVectorFor(LucideIconId id) =>
    _cache.putIfAbsent(id, () => _buildVector(id));

LucideVectorData _buildVector(LucideIconId id) => switch (id) {
      LucideIconId.aLargeSmall => _buildALargeSmall(),
      LucideIconId.appWindow => _buildAppWindow(),
      LucideIconId.arrowLeft => _buildArrowLeft(),
      LucideIconId.arrowRight => _buildArrowRight(),
      LucideIconId.check => _buildCheck(),
      LucideIconId.chevronRight => _buildChevronRight(),
      LucideIconId.chevronsUpDown => _buildChevronsUpDown(),
      LucideIconId.cloud => _buildCloud(),
      LucideIconId.cornerUpRight => _buildCornerUpRight(),
      LucideIconId.download => _buildDownload(),
      LucideIconId.droplet => _buildDroplet(),
      LucideIconId.ellipsis => _buildEllipsis(),
      LucideIconId.ellipsisVertical => _buildEllipsisVertical(),
      LucideIconId.fileText => _buildFileText(),
      LucideIconId.folderOpen => _buildFolderOpen(),
      LucideIconId.grid2x2 => _buildGrid2x2(),
      LucideIconId.grip => _buildGrip(),
      LucideIconId.hardDrive => _buildHardDrive(),
      LucideIconId.history => _buildHistory(),
      LucideIconId.image => _buildImage(),
      LucideIconId.layers => _buildLayers(),
      LucideIconId.layoutGrid => _buildLayoutGrid(),
      LucideIconId.listChecks => _buildListChecks(),
      LucideIconId.monitor => _buildMonitor(),
      LucideIconId.moon => _buildMoon(),
      LucideIconId.music => _buildMusic(),
      LucideIconId.package => _buildPackage(),
      LucideIconId.palette => _buildPalette(),
      LucideIconId.panelLeft => _buildPanelLeft(),
      LucideIconId.plus => _buildPlus(),
      LucideIconId.power => _buildPower(),
      LucideIconId.redo2 => _buildRedo2(),
      LucideIconId.refreshCcw => _buildRefreshCcw(),
      LucideIconId.rotateCcw => _buildRotateCcw(),
      LucideIconId.rotateCw => _buildRotateCw(),
      LucideIconId.save => _buildSave(),
      LucideIconId.search => _buildSearch(),
      LucideIconId.settings => _buildSettings(),
      LucideIconId.shield => _buildShield(),
      LucideIconId.shieldCheck => _buildShieldCheck(),
      LucideIconId.slidersHorizontal => _buildSlidersHorizontal(),
      LucideIconId.sparkles => _buildSparkles(),
      LucideIconId.sun => _buildSun(),
      LucideIconId.sunMoon => _buildSunMoon(),
      LucideIconId.trash2 => _buildTrash2(),
      LucideIconId.type => _buildType(),
      LucideIconId.undo2 => _buildUndo2(),
      LucideIconId.upload => _buildUpload(),
      LucideIconId.x => _buildX(),
    };

LucideVectorData _buildALargeSmall() {
  final stroke = Path();
  stroke.moveTo(21, 14);
  stroke.lineTo(16, 14);
  stroke.moveTo(16, 16);
  stroke.lineTo(16, 12.5);
  stroke.arcToPoint(const Offset(21, 12.5), radius: const Radius.circular(2.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(21, 16);
  stroke.moveTo(4.5, 13);
  stroke.lineTo(10.5, 13);
  stroke.moveTo(3, 16);
  stroke.lineTo(7.5, 7);
  stroke.lineTo(12, 16);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildAppWindow() {
  final stroke = Path();
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(2, 4, 20, 16), 2, 2));
  stroke.moveTo(10, 4);
  stroke.lineTo(10, 8);
  stroke.moveTo(2, 8);
  stroke.lineTo(22, 8);
  stroke.moveTo(6, 4);
  stroke.lineTo(6, 8);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(2, 4, 20, 16), 2, 2));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildArrowLeft() {
  final stroke = Path();
  stroke.moveTo(12, 19);
  stroke.lineTo(5, 12);
  stroke.lineTo(12, 5);
  stroke.moveTo(19, 12);
  stroke.lineTo(5, 12);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildArrowRight() {
  final stroke = Path();
  stroke.moveTo(5, 12);
  stroke.lineTo(19, 12);
  stroke.moveTo(12, 5);
  stroke.lineTo(19, 12);
  stroke.lineTo(12, 19);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildCheck() {
  final stroke = Path();
  stroke.moveTo(20, 6);
  stroke.lineTo(9, 17);
  stroke.lineTo(4, 12);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildChevronRight() {
  final stroke = Path();
  stroke.moveTo(9, 18);
  stroke.lineTo(15, 12);
  stroke.lineTo(9, 6);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildChevronsUpDown() {
  final stroke = Path();
  stroke.moveTo(7, 15);
  stroke.lineTo(12, 20);
  stroke.lineTo(17, 15);
  stroke.moveTo(7, 9);
  stroke.lineTo(12, 4);
  stroke.lineTo(17, 9);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildCloud() {
  final stroke = Path();
  stroke.moveTo(17.5, 19);
  stroke.lineTo(9, 19);
  stroke.arcToPoint(const Offset(15.71, 10), radius: const Radius.circular(7), rotation: 0, largeArc: true, clockwise: true);
  stroke.lineTo(17.5, 10);
  stroke.arcToPoint(const Offset(17.5, 19), radius: const Radius.circular(4.5), rotation: 0, largeArc: true, clockwise: true);
  stroke.close();
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(17.5, 19);
  tint.lineTo(9, 19);
  tint.arcToPoint(const Offset(15.71, 10), radius: const Radius.circular(7), rotation: 0, largeArc: true, clockwise: true);
  tint.lineTo(17.5, 10);
  tint.arcToPoint(const Offset(17.5, 19), radius: const Radius.circular(4.5), rotation: 0, largeArc: true, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildCornerUpRight() {
  final stroke = Path();
  stroke.moveTo(15, 14);
  stroke.lineTo(20, 9);
  stroke.lineTo(15, 4);
  stroke.moveTo(4, 20);
  stroke.lineTo(4, 13);
  stroke.arcToPoint(const Offset(8, 9), radius: const Radius.circular(4), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20, 9);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildDownload() {
  final stroke = Path();
  stroke.moveTo(21, 15);
  stroke.lineTo(21, 19);
  stroke.arcToPoint(const Offset(19, 21), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(5, 21);
  stroke.arcToPoint(const Offset(3, 19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(3, 15);
  stroke.moveTo(7, 10);
  stroke.lineTo(12, 15);
  stroke.lineTo(17, 10);
  stroke.moveTo(12, 15);
  stroke.lineTo(12, 3);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildDroplet() {
  final stroke = Path();
  stroke.moveTo(12, 22);
  stroke.arcToPoint(const Offset(19, 15), radius: const Radius.circular(7), rotation: 0, largeArc: false, clockwise: false);
  stroke.cubicTo(19, 13, 18, 11.1, 16, 9.5);
  stroke.cubicTo(14, 7.9, 12.5, 5.5, 12, 3);
  stroke.cubicTo(11.5, 5.5, 10, 7.9, 8, 9.5);
  stroke.cubicTo(6, 11.1, 5, 13, 5, 15);
  stroke.arcToPoint(const Offset(12, 22), radius: const Radius.circular(7), rotation: 0, largeArc: false, clockwise: false);
  stroke.close();
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(12, 22);
  tint.arcToPoint(const Offset(19, 15), radius: const Radius.circular(7), rotation: 0, largeArc: false, clockwise: false);
  tint.cubicTo(19, 13, 18, 11.1, 16, 9.5);
  tint.cubicTo(14, 7.9, 12.5, 5.5, 12, 3);
  tint.cubicTo(11.5, 5.5, 10, 7.9, 8, 9.5);
  tint.cubicTo(6, 11.1, 5, 13, 5, 15);
  tint.arcToPoint(const Offset(12, 22), radius: const Radius.circular(7), rotation: 0, largeArc: false, clockwise: false);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildEllipsis() {
  final stroke = Path();
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(19, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(5, 12), radius: 1));
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildEllipsisVertical() {
  final stroke = Path();
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 5), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 19), radius: 1));
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildFileText() {
  final stroke = Path();
  stroke.moveTo(15, 2);
  stroke.lineTo(6, 2);
  stroke.arcToPoint(const Offset(4, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(4, 20);
  stroke.arcToPoint(const Offset(6, 22), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(18, 22);
  stroke.arcToPoint(const Offset(20, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20, 7);
  stroke.close();
  stroke.moveTo(14, 2);
  stroke.lineTo(14, 6);
  stroke.arcToPoint(const Offset(16, 8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20, 8);
  stroke.moveTo(10, 9);
  stroke.lineTo(8, 9);
  stroke.moveTo(16, 13);
  stroke.lineTo(8, 13);
  stroke.moveTo(16, 17);
  stroke.lineTo(8, 17);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(15, 2);
  tint.lineTo(6, 2);
  tint.arcToPoint(const Offset(4, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(4, 20);
  tint.arcToPoint(const Offset(6, 22), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(18, 22);
  tint.arcToPoint(const Offset(20, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(20, 7);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildFolderOpen() {
  final stroke = Path();
  stroke.moveTo(6, 14);
  stroke.lineTo(7.5, 11.1);
  stroke.arcToPoint(const Offset(9.24, 10), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20, 10);
  stroke.arcToPoint(const Offset(21.94, 12.5), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20.4, 18.5);
  stroke.arcToPoint(const Offset(18.45, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(4, 20);
  stroke.arcToPoint(const Offset(2, 18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(2, 5);
  stroke.arcToPoint(const Offset(4, 3), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(7.9, 3);
  stroke.arcToPoint(const Offset(9.59, 3.9), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(10.4, 5.1);
  stroke.arcToPoint(const Offset(12.07, 6), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(18, 6);
  stroke.arcToPoint(const Offset(20, 8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20, 10);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildGrid2x2() {
  final stroke = Path();
  stroke.moveTo(12, 3);
  stroke.lineTo(12, 21);
  stroke.moveTo(3, 12);
  stroke.lineTo(21, 12);
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildGrip() {
  final stroke = Path();
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 5), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(19, 5), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(5, 5), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(19, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(5, 12), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 19), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(19, 19), radius: 1));
  stroke.addOval(Rect.fromCircle(center: const Offset(5, 19), radius: 1));
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildHardDrive() {
  final stroke = Path();
  stroke.moveTo(22, 12);
  stroke.lineTo(2, 12);
  stroke.moveTo(5.45, 5.11);
  stroke.lineTo(2, 12);
  stroke.lineTo(2, 18);
  stroke.arcToPoint(const Offset(4, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20, 20);
  stroke.arcToPoint(const Offset(22, 18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(22, 12);
  stroke.lineTo(18.55, 5.11);
  stroke.arcToPoint(const Offset(16.76, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(7.24, 4);
  stroke.arcToPoint(const Offset(5.45, 5.11), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.close();
  stroke.moveTo(6, 16);
  stroke.lineTo(6.01, 16);
  stroke.moveTo(10, 16);
  stroke.lineTo(10.01, 16);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(5.45, 5.11);
  tint.lineTo(2, 12);
  tint.lineTo(2, 18);
  tint.arcToPoint(const Offset(4, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(20, 20);
  tint.arcToPoint(const Offset(22, 18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(22, 12);
  tint.lineTo(18.55, 5.11);
  tint.arcToPoint(const Offset(16.76, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(7.24, 4);
  tint.arcToPoint(const Offset(5.45, 5.11), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildHistory() {
  final stroke = Path();
  stroke.moveTo(3, 12);
  stroke.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: false);
  stroke.arcToPoint(const Offset(5.26, 5.74), radius: const Radius.circular(9.75), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3, 8);
  stroke.moveTo(3, 3);
  stroke.lineTo(3, 8);
  stroke.lineTo(8, 8);
  stroke.moveTo(12, 7);
  stroke.lineTo(12, 12);
  stroke.lineTo(16, 14);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildImage() {
  final stroke = Path();
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  stroke.addOval(Rect.fromCircle(center: const Offset(9, 9), radius: 2));
  stroke.moveTo(21, 15);
  stroke.lineTo(17.914, 11.914);
  stroke.arcToPoint(const Offset(15.086, 11.914), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(6, 21);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  tint.addOval(Rect.fromCircle(center: const Offset(9, 9), radius: 2));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildLayers() {
  final stroke = Path();
  stroke.moveTo(12.83, 2.18);
  stroke.arcToPoint(const Offset(11.17, 2.18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(2.6, 6.08);
  stroke.arcToPoint(const Offset(2.6, 7.91), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(11.18, 11.82);
  stroke.arcToPoint(const Offset(12.84, 11.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21.42, 7.92);
  stroke.arcToPoint(const Offset(21.42, 6.09), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.close();
  stroke.moveTo(2, 12);
  stroke.arcToPoint(const Offset(2.58, 12.91), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(11.18, 16.82);
  stroke.arcToPoint(const Offset(12.83, 16.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21.41, 12.92);
  stroke.arcToPoint(const Offset(22, 12), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.moveTo(2, 17);
  stroke.arcToPoint(const Offset(2.58, 17.91), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(11.18, 21.82);
  stroke.arcToPoint(const Offset(12.83, 21.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21.41, 17.92);
  stroke.arcToPoint(const Offset(22, 17), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(12.83, 2.18);
  tint.arcToPoint(const Offset(11.17, 2.18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(2.6, 6.08);
  tint.arcToPoint(const Offset(2.6, 7.91), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(11.18, 11.82);
  tint.arcToPoint(const Offset(12.84, 11.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(21.42, 7.92);
  tint.arcToPoint(const Offset(21.42, 6.09), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildLayoutGrid() {
  final stroke = Path();
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 7, 7), 1, 1));
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(14, 3, 7, 7), 1, 1));
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(14, 14, 7, 7), 1, 1));
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 14, 7, 7), 1, 1));
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 7, 7), 1, 1));
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(14, 3, 7, 7), 1, 1));
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(14, 14, 7, 7), 1, 1));
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 14, 7, 7), 1, 1));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildListChecks() {
  final stroke = Path();
  stroke.moveTo(3, 17);
  stroke.lineTo(5, 19);
  stroke.lineTo(9, 15);
  stroke.moveTo(3, 7);
  stroke.lineTo(5, 9);
  stroke.lineTo(9, 5);
  stroke.moveTo(13, 6);
  stroke.lineTo(21, 6);
  stroke.moveTo(13, 12);
  stroke.lineTo(21, 12);
  stroke.moveTo(13, 18);
  stroke.lineTo(21, 18);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildMonitor() {
  final stroke = Path();
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(2, 3, 20, 14), 2, 2));
  stroke.moveTo(8, 21);
  stroke.lineTo(16, 21);
  stroke.moveTo(12, 17);
  stroke.lineTo(12, 21);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(2, 3, 20, 14), 2, 2));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildMoon() {
  final stroke = Path();
  stroke.moveTo(12, 3);
  stroke.arcToPoint(const Offset(21, 12), radius: const Radius.circular(6), rotation: 0, largeArc: false, clockwise: false);
  stroke.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: true);
  stroke.close();
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(12, 3);
  tint.arcToPoint(const Offset(21, 12), radius: const Radius.circular(6), rotation: 0, largeArc: false, clockwise: false);
  tint.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildMusic() {
  final stroke = Path();
  stroke.moveTo(9, 18);
  stroke.lineTo(9, 5);
  stroke.lineTo(21, 3);
  stroke.lineTo(21, 16);
  stroke.addOval(Rect.fromCircle(center: const Offset(6, 18), radius: 3));
  stroke.addOval(Rect.fromCircle(center: const Offset(18, 16), radius: 3));
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addOval(Rect.fromCircle(center: const Offset(6, 18), radius: 3));
  tint.addOval(Rect.fromCircle(center: const Offset(18, 16), radius: 3));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildPackage() {
  final stroke = Path();
  stroke.moveTo(11, 21.73);
  stroke.arcToPoint(const Offset(13, 21.73), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20, 17.73);
  stroke.arcToPoint(const Offset(21, 16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21, 8);
  stroke.arcToPoint(const Offset(20, 6.27), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(13, 2.27);
  stroke.arcToPoint(const Offset(11, 2.27), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(4, 6.27);
  stroke.arcToPoint(const Offset(3, 8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3, 16);
  stroke.arcToPoint(const Offset(4, 17.73), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.close();
  stroke.moveTo(12, 22);
  stroke.lineTo(12, 12);
  stroke.moveTo(3.3, 7);
  stroke.lineTo(11.003, 11.734);
  stroke.arcToPoint(const Offset(12.997, 11.734), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20.7, 7);
  stroke.moveTo(7.5, 4.27);
  stroke.lineTo(16.5, 9.42);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(11, 21.73);
  tint.arcToPoint(const Offset(13, 21.73), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(20, 17.73);
  tint.arcToPoint(const Offset(21, 16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(21, 8);
  tint.arcToPoint(const Offset(20, 6.27), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(13, 2.27);
  tint.arcToPoint(const Offset(11, 2.27), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(4, 6.27);
  tint.arcToPoint(const Offset(3, 8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(3, 16);
  tint.arcToPoint(const Offset(4, 17.73), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildPalette() {
  final stroke = Path();
  stroke.moveTo(12, 2);
  stroke.cubicTo(6.5, 2, 2, 6.5, 2, 12);
  stroke.cubicTo(2, 17.5, 6.5, 22, 12, 22);
  stroke.cubicTo(12.926, 22, 13.648, 21.254, 13.648, 20.312);
  stroke.cubicTo(13.648, 19.875, 13.468, 19.477, 13.211, 19.187);
  stroke.cubicTo(12.921, 18.898, 12.773, 18.535, 12.773, 18.062);
  stroke.arcToPoint(const Offset(14.441, 16.394), radius: const Radius.circular(1.64), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(16.437, 16.394);
  stroke.cubicTo(19.488, 16.394, 21.992, 13.891, 21.992, 10.84);
  stroke.cubicTo(21.965, 6.012, 17.461, 2, 12, 2);
  stroke.close();
  final fill = Path();
  fill.addOval(Rect.fromCircle(center: const Offset(13.5, 6.5), radius: 0.5));
  fill.addOval(Rect.fromCircle(center: const Offset(17.5, 10.5), radius: 0.5));
  fill.addOval(Rect.fromCircle(center: const Offset(8.5, 7.5), radius: 0.5));
  fill.addOval(Rect.fromCircle(center: const Offset(6.5, 12.5), radius: 0.5));
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(12, 2);
  tint.cubicTo(6.5, 2, 2, 6.5, 2, 12);
  tint.cubicTo(2, 17.5, 6.5, 22, 12, 22);
  tint.cubicTo(12.926, 22, 13.648, 21.254, 13.648, 20.312);
  tint.cubicTo(13.648, 19.875, 13.468, 19.477, 13.211, 19.187);
  tint.cubicTo(12.921, 18.898, 12.773, 18.535, 12.773, 18.062);
  tint.arcToPoint(const Offset(14.441, 16.394), radius: const Radius.circular(1.64), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(16.437, 16.394);
  tint.cubicTo(19.488, 16.394, 21.992, 13.891, 21.992, 10.84);
  tint.cubicTo(21.965, 6.012, 17.461, 2, 12, 2);
  tint.close();
  return LucideVectorData(stroke: stroke, fill: fill, tint: tint);
}

LucideVectorData _buildPanelLeft() {
  final stroke = Path();
  stroke.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  stroke.moveTo(9, 3);
  stroke.lineTo(9, 21);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addRRect(RRect.fromRectXY(const Rect.fromLTWH(3, 3, 18, 18), 2, 2));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildPlus() {
  final stroke = Path();
  stroke.moveTo(5, 12);
  stroke.lineTo(19, 12);
  stroke.moveTo(12, 5);
  stroke.lineTo(12, 19);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildPower() {
  final stroke = Path();
  stroke.moveTo(12, 2);
  stroke.lineTo(12, 12);
  stroke.moveTo(18.4, 6.6);
  stroke.arcToPoint(const Offset(5.63, 6.64), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: true);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildRedo2() {
  final stroke = Path();
  stroke.moveTo(15, 14);
  stroke.lineTo(20, 9);
  stroke.lineTo(15, 4);
  stroke.moveTo(20, 9);
  stroke.lineTo(9.5, 9);
  stroke.arcToPoint(const Offset(4, 14.5), radius: const Radius.circular(5.5), rotation: 0, largeArc: false, clockwise: false);
  stroke.arcToPoint(const Offset(9.5, 20), radius: const Radius.circular(5.5), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(13, 20);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildRefreshCcw() {
  final stroke = Path();
  stroke.moveTo(21, 12);
  stroke.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: false, clockwise: false);
  stroke.arcToPoint(const Offset(5.26, 5.74), radius: const Radius.circular(9.75), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3, 8);
  stroke.moveTo(3, 3);
  stroke.lineTo(3, 8);
  stroke.lineTo(8, 8);
  stroke.moveTo(3, 12);
  stroke.arcToPoint(const Offset(12, 21), radius: const Radius.circular(9), rotation: 0, largeArc: false, clockwise: false);
  stroke.arcToPoint(const Offset(18.74, 18.26), radius: const Radius.circular(9.75), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21, 16);
  stroke.moveTo(16, 16);
  stroke.lineTo(21, 16);
  stroke.lineTo(21, 21);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildRotateCcw() {
  final stroke = Path();
  stroke.moveTo(3, 12);
  stroke.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: false);
  stroke.arcToPoint(const Offset(5.26, 5.74), radius: const Radius.circular(9.75), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3, 8);
  stroke.moveTo(3, 3);
  stroke.lineTo(3, 8);
  stroke.lineTo(8, 8);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildRotateCw() {
  final stroke = Path();
  stroke.moveTo(21, 12);
  stroke.arcToPoint(const Offset(12, 3), radius: const Radius.circular(9), rotation: 0, largeArc: true, clockwise: true);
  stroke.cubicTo(14.52, 3, 16.93, 4, 18.74, 5.74);
  stroke.lineTo(21, 8);
  stroke.moveTo(21, 3);
  stroke.lineTo(21, 8);
  stroke.lineTo(16, 8);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildSave() {
  final stroke = Path();
  stroke.moveTo(15.2, 3);
  stroke.arcToPoint(const Offset(16.6, 3.6), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20.4, 7.4);
  stroke.arcToPoint(const Offset(21, 8.8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(21, 19);
  stroke.arcToPoint(const Offset(19, 21), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(5, 21);
  stroke.arcToPoint(const Offset(3, 19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(3, 5);
  stroke.arcToPoint(const Offset(5, 3), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.close();
  stroke.moveTo(17, 21);
  stroke.lineTo(17, 14);
  stroke.arcToPoint(const Offset(16, 13), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(8, 13);
  stroke.arcToPoint(const Offset(7, 14), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(7, 21);
  stroke.moveTo(7, 3);
  stroke.lineTo(7, 7);
  stroke.arcToPoint(const Offset(8, 8), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(15, 8);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(15.2, 3);
  tint.arcToPoint(const Offset(16.6, 3.6), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(20.4, 7.4);
  tint.arcToPoint(const Offset(21, 8.8), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(21, 19);
  tint.arcToPoint(const Offset(19, 21), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(5, 21);
  tint.arcToPoint(const Offset(3, 19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(3, 5);
  tint.arcToPoint(const Offset(5, 3), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildSearch() {
  final stroke = Path();
  stroke.addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 8));
  stroke.moveTo(21, 21);
  stroke.lineTo(16.7, 16.7);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 8));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildSettings() {
  final stroke = Path();
  stroke.moveTo(12.22, 2);
  stroke.lineTo(11.78, 2);
  stroke.arcToPoint(const Offset(9.78, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(9.78, 4.18);
  stroke.arcToPoint(const Offset(8.78, 5.91), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(8.35, 6.16);
  stroke.arcToPoint(const Offset(6.35, 6.16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(6.2, 6.08);
  stroke.arcToPoint(const Offset(3.47, 6.81), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3.25, 7.19);
  stroke.arcToPoint(const Offset(3.98, 9.92), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(4.13, 10.02);
  stroke.arcToPoint(const Offset(5.13, 11.74), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(5.13, 12.25);
  stroke.arcToPoint(const Offset(4.13, 13.99), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(3.98, 14.08);
  stroke.arcToPoint(const Offset(3.25, 16.81), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(3.47, 17.19);
  stroke.arcToPoint(const Offset(6.2, 17.92), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(6.35, 17.84);
  stroke.arcToPoint(const Offset(8.35, 17.84), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(8.78, 18.09);
  stroke.arcToPoint(const Offset(9.78, 19.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(9.78, 20);
  stroke.arcToPoint(const Offset(11.78, 22), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(12.22, 22);
  stroke.arcToPoint(const Offset(14.22, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(14.22, 19.82);
  stroke.arcToPoint(const Offset(15.22, 18.09), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(15.65, 17.84);
  stroke.arcToPoint(const Offset(17.65, 17.84), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(17.8, 17.92);
  stroke.arcToPoint(const Offset(20.53, 17.19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20.75, 16.8);
  stroke.arcToPoint(const Offset(20.02, 14.07), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(19.87, 13.99);
  stroke.arcToPoint(const Offset(18.87, 12.25), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(18.87, 11.75);
  stroke.arcToPoint(const Offset(19.87, 10.01), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(20.02, 9.92);
  stroke.arcToPoint(const Offset(20.75, 7.19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(20.53, 6.81);
  stroke.arcToPoint(const Offset(17.8, 6.08), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(17.65, 6.16);
  stroke.arcToPoint(const Offset(15.65, 6.16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(15.22, 5.91);
  stroke.arcToPoint(const Offset(14.22, 4.18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(14.22, 4);
  stroke.arcToPoint(const Offset(12.22, 2), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.close();
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3));
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(12.22, 2);
  tint.lineTo(11.78, 2);
  tint.arcToPoint(const Offset(9.78, 4), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(9.78, 4.18);
  tint.arcToPoint(const Offset(8.78, 5.91), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(8.35, 6.16);
  tint.arcToPoint(const Offset(6.35, 6.16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(6.2, 6.08);
  tint.arcToPoint(const Offset(3.47, 6.81), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(3.25, 7.19);
  tint.arcToPoint(const Offset(3.98, 9.92), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(4.13, 10.02);
  tint.arcToPoint(const Offset(5.13, 11.74), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(5.13, 12.25);
  tint.arcToPoint(const Offset(4.13, 13.99), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(3.98, 14.08);
  tint.arcToPoint(const Offset(3.25, 16.81), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(3.47, 17.19);
  tint.arcToPoint(const Offset(6.2, 17.92), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(6.35, 17.84);
  tint.arcToPoint(const Offset(8.35, 17.84), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(8.78, 18.09);
  tint.arcToPoint(const Offset(9.78, 19.82), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(9.78, 20);
  tint.arcToPoint(const Offset(11.78, 22), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(12.22, 22);
  tint.arcToPoint(const Offset(14.22, 20), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(14.22, 19.82);
  tint.arcToPoint(const Offset(15.22, 18.09), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(15.65, 17.84);
  tint.arcToPoint(const Offset(17.65, 17.84), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(17.8, 17.92);
  tint.arcToPoint(const Offset(20.53, 17.19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(20.75, 16.8);
  tint.arcToPoint(const Offset(20.02, 14.07), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(19.87, 13.99);
  tint.arcToPoint(const Offset(18.87, 12.25), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(18.87, 11.75);
  tint.arcToPoint(const Offset(19.87, 10.01), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(20.02, 9.92);
  tint.arcToPoint(const Offset(20.75, 7.19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(20.53, 6.81);
  tint.arcToPoint(const Offset(17.8, 6.08), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(17.65, 6.16);
  tint.arcToPoint(const Offset(15.65, 6.16), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(15.22, 5.91);
  tint.arcToPoint(const Offset(14.22, 4.18), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(14.22, 4);
  tint.arcToPoint(const Offset(12.22, 2), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.close();
  tint.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildShield() {
  final stroke = Path();
  stroke.moveTo(20, 13);
  stroke.cubicTo(20, 18, 16.5, 20.5, 12.34, 21.95);
  stroke.arcToPoint(const Offset(11.67, 21.94), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(7.5, 20.5, 4, 18, 4, 13);
  stroke.lineTo(4, 6);
  stroke.arcToPoint(const Offset(5, 5), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(7, 5, 9.5, 3.8, 11.24, 2.28);
  stroke.arcToPoint(const Offset(12.76, 2.28), radius: const Radius.circular(1.17), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(14.51, 3.81, 17, 5, 19, 5);
  stroke.arcToPoint(const Offset(20, 6), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.close();
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(20, 13);
  tint.cubicTo(20, 18, 16.5, 20.5, 12.34, 21.95);
  tint.arcToPoint(const Offset(11.67, 21.94), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(7.5, 20.5, 4, 18, 4, 13);
  tint.lineTo(4, 6);
  tint.arcToPoint(const Offset(5, 5), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(7, 5, 9.5, 3.8, 11.24, 2.28);
  tint.arcToPoint(const Offset(12.76, 2.28), radius: const Radius.circular(1.17), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(14.51, 3.81, 17, 5, 19, 5);
  tint.arcToPoint(const Offset(20, 6), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildShieldCheck() {
  final stroke = Path();
  stroke.moveTo(20, 13);
  stroke.cubicTo(20, 18, 16.5, 20.5, 12.34, 21.95);
  stroke.arcToPoint(const Offset(11.67, 21.94), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(7.5, 20.5, 4, 18, 4, 13);
  stroke.lineTo(4, 6);
  stroke.arcToPoint(const Offset(5, 5), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(7, 5, 9.5, 3.8, 11.24, 2.28);
  stroke.arcToPoint(const Offset(12.76, 2.28), radius: const Radius.circular(1.17), rotation: 0, largeArc: false, clockwise: true);
  stroke.cubicTo(14.51, 3.81, 17, 5, 19, 5);
  stroke.arcToPoint(const Offset(20, 6), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  stroke.close();
  stroke.moveTo(9, 12);
  stroke.lineTo(11, 14);
  stroke.lineTo(15, 10);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(20, 13);
  tint.cubicTo(20, 18, 16.5, 20.5, 12.34, 21.95);
  tint.arcToPoint(const Offset(11.67, 21.94), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(7.5, 20.5, 4, 18, 4, 13);
  tint.lineTo(4, 6);
  tint.arcToPoint(const Offset(5, 5), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(7, 5, 9.5, 3.8, 11.24, 2.28);
  tint.arcToPoint(const Offset(12.76, 2.28), radius: const Radius.circular(1.17), rotation: 0, largeArc: false, clockwise: true);
  tint.cubicTo(14.51, 3.81, 17, 5, 19, 5);
  tint.arcToPoint(const Offset(20, 6), radius: const Radius.circular(1), rotation: 0, largeArc: false, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildSlidersHorizontal() {
  final stroke = Path();
  stroke.moveTo(21, 4);
  stroke.lineTo(14, 4);
  stroke.moveTo(10, 4);
  stroke.lineTo(3, 4);
  stroke.moveTo(21, 12);
  stroke.lineTo(12, 12);
  stroke.moveTo(8, 12);
  stroke.lineTo(3, 12);
  stroke.moveTo(21, 20);
  stroke.lineTo(16, 20);
  stroke.moveTo(12, 20);
  stroke.lineTo(3, 20);
  stroke.moveTo(14, 2);
  stroke.lineTo(14, 6);
  stroke.moveTo(8, 10);
  stroke.lineTo(8, 14);
  stroke.moveTo(16, 18);
  stroke.lineTo(16, 22);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildSparkles() {
  final stroke = Path();
  stroke.moveTo(9.937, 15.5);
  stroke.arcToPoint(const Offset(8.5, 14.063), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(2.365, 12.481);
  stroke.arcToPoint(const Offset(2.365, 11.519), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(8.5, 9.936);
  stroke.arcToPoint(const Offset(9.937, 8.5), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(11.519, 2.365);
  stroke.arcToPoint(const Offset(12.482, 2.365), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(14.063, 8.5);
  stroke.arcToPoint(const Offset(15.5, 9.937), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(21.635, 11.518);
  stroke.arcToPoint(const Offset(21.635, 12.482), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(15.5, 14.063);
  stroke.arcToPoint(const Offset(14.063, 15.5), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  stroke.lineTo(12.481, 21.635);
  stroke.arcToPoint(const Offset(11.518, 21.635), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.close();
  stroke.moveTo(20, 3);
  stroke.lineTo(20, 7);
  stroke.moveTo(22, 5);
  stroke.lineTo(18, 5);
  stroke.moveTo(4, 17);
  stroke.lineTo(4, 19);
  stroke.moveTo(5, 18);
  stroke.lineTo(3, 18);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.moveTo(9.937, 15.5);
  tint.arcToPoint(const Offset(8.5, 14.063), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(2.365, 12.481);
  tint.arcToPoint(const Offset(2.365, 11.519), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(8.5, 9.936);
  tint.arcToPoint(const Offset(9.937, 8.5), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(11.519, 2.365);
  tint.arcToPoint(const Offset(12.482, 2.365), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(14.063, 8.5);
  tint.arcToPoint(const Offset(15.5, 9.937), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(21.635, 11.518);
  tint.arcToPoint(const Offset(21.635, 12.482), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  tint.lineTo(15.5, 14.063);
  tint.arcToPoint(const Offset(14.063, 15.5), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: false);
  tint.lineTo(12.481, 21.635);
  tint.arcToPoint(const Offset(11.518, 21.635), radius: const Radius.circular(0.5), rotation: 0, largeArc: false, clockwise: true);
  tint.close();
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildSun() {
  final stroke = Path();
  stroke.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 4));
  stroke.moveTo(12, 2);
  stroke.lineTo(12, 4);
  stroke.moveTo(12, 20);
  stroke.lineTo(12, 22);
  stroke.moveTo(4.93, 4.93);
  stroke.lineTo(6.34, 6.34);
  stroke.moveTo(17.66, 17.66);
  stroke.lineTo(19.07, 19.07);
  stroke.moveTo(2, 12);
  stroke.lineTo(4, 12);
  stroke.moveTo(20, 12);
  stroke.lineTo(22, 12);
  stroke.moveTo(6.34, 17.66);
  stroke.lineTo(4.93, 19.07);
  stroke.moveTo(19.07, 4.93);
  stroke.lineTo(17.66, 6.34);
  final tint = Path()..fillType = PathFillType.evenOdd;
  tint.addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 4));
  return LucideVectorData(stroke: stroke, tint: tint);
}

LucideVectorData _buildSunMoon() {
  final stroke = Path();
  stroke.moveTo(12, 8);
  stroke.arcToPoint(const Offset(16, 12), radius: const Radius.circular(2.83), rotation: 0, largeArc: false, clockwise: false);
  stroke.arcToPoint(const Offset(12, 8), radius: const Radius.circular(4), rotation: 0, largeArc: true, clockwise: true);
  stroke.moveTo(12, 2);
  stroke.lineTo(12, 4);
  stroke.moveTo(12, 20);
  stroke.lineTo(12, 22);
  stroke.moveTo(4.9, 4.9);
  stroke.lineTo(6.3, 6.3);
  stroke.moveTo(17.7, 17.7);
  stroke.lineTo(19.1, 19.1);
  stroke.moveTo(2, 12);
  stroke.lineTo(4, 12);
  stroke.moveTo(20, 12);
  stroke.lineTo(22, 12);
  stroke.moveTo(6.3, 17.7);
  stroke.lineTo(4.9, 19.1);
  stroke.moveTo(19.1, 4.9);
  stroke.lineTo(17.7, 6.3);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildTrash2() {
  final stroke = Path();
  stroke.moveTo(3, 6);
  stroke.lineTo(21, 6);
  stroke.moveTo(19, 6);
  stroke.lineTo(19, 20);
  stroke.cubicTo(19, 21, 18, 22, 17, 22);
  stroke.lineTo(7, 22);
  stroke.cubicTo(6, 22, 5, 21, 5, 20);
  stroke.lineTo(5, 6);
  stroke.moveTo(8, 6);
  stroke.lineTo(8, 4);
  stroke.cubicTo(8, 3, 9, 2, 10, 2);
  stroke.lineTo(14, 2);
  stroke.cubicTo(15, 2, 16, 3, 16, 4);
  stroke.lineTo(16, 6);
  stroke.moveTo(10, 11);
  stroke.lineTo(10, 17);
  stroke.moveTo(14, 11);
  stroke.lineTo(14, 17);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildType() {
  final stroke = Path();
  stroke.moveTo(4, 7);
  stroke.lineTo(4, 4);
  stroke.lineTo(20, 4);
  stroke.lineTo(20, 7);
  stroke.moveTo(9, 20);
  stroke.lineTo(15, 20);
  stroke.moveTo(12, 4);
  stroke.lineTo(12, 20);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildUndo2() {
  final stroke = Path();
  stroke.moveTo(9, 14);
  stroke.lineTo(4, 9);
  stroke.lineTo(9, 4);
  stroke.moveTo(4, 9);
  stroke.lineTo(14.5, 9);
  stroke.arcToPoint(const Offset(20, 14.5), radius: const Radius.circular(5.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.arcToPoint(const Offset(14.5, 20), radius: const Radius.circular(5.5), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(11, 20);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildUpload() {
  final stroke = Path();
  stroke.moveTo(21, 15);
  stroke.lineTo(21, 19);
  stroke.arcToPoint(const Offset(19, 21), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(5, 21);
  stroke.arcToPoint(const Offset(3, 19), radius: const Radius.circular(2), rotation: 0, largeArc: false, clockwise: true);
  stroke.lineTo(3, 15);
  stroke.moveTo(17, 8);
  stroke.lineTo(12, 3);
  stroke.lineTo(7, 8);
  stroke.moveTo(12, 3);
  stroke.lineTo(12, 15);
  return LucideVectorData(stroke: stroke);
}

LucideVectorData _buildX() {
  final stroke = Path();
  stroke.moveTo(18, 6);
  stroke.lineTo(6, 18);
  stroke.moveTo(6, 6);
  stroke.lineTo(18, 18);
  return LucideVectorData(stroke: stroke);
}


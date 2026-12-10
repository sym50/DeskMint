import 'package:flutter/widgets.dart';

import 'app_icon.dart';

enum ToolGlyphKind {
  upload,
  download,
  palette,
  chevronRight,
  fileText,
  history,
  folderOpen,
  search,
  sync,
  checklist,
  layoutGrid,
  shieldCheck,
  shield,
  appWindow,
  slidersHorizontal,
  moon,
  sunMoon,
  panelLeft,
  sparkles,
  image,
  type,
  textScale,
  save,
  hardDrive,
  rotateCcw,
  trash,
  cornerUpRight,
  power,
  music,
  grid,
  package,
  settings,
  check,
  close,
  moreVertical,
  arrowLeft,
  chevronsUpDown,
  droplet,
  grip,
  layers,
  monitor,
  plus,
}

class ToolGlyph extends StatelessWidget {
  const ToolGlyph(
    this.kind, {
    super.key,
    required this.color,
    required this.size,
    this.strokeWidth = 1.9,
  });

  final ToolGlyphKind kind;
  final Color color;
  final double size;
  final double strokeWidth;

  LucideIconId get _iconId => switch (kind) {
        ToolGlyphKind.upload => LucideIconId.upload,
        ToolGlyphKind.download => LucideIconId.download,
        ToolGlyphKind.palette => LucideIconId.palette,
        ToolGlyphKind.chevronRight => LucideIconId.chevronRight,
        ToolGlyphKind.fileText => LucideIconId.fileText,
        ToolGlyphKind.history => LucideIconId.history,
        ToolGlyphKind.folderOpen => LucideIconId.folderOpen,
        ToolGlyphKind.search => LucideIconId.search,
        ToolGlyphKind.sync => LucideIconId.refreshCcw,
        ToolGlyphKind.checklist => LucideIconId.listChecks,
        ToolGlyphKind.layoutGrid => LucideIconId.layoutGrid,
        ToolGlyphKind.shieldCheck => LucideIconId.shieldCheck,
        ToolGlyphKind.shield => LucideIconId.shield,
        ToolGlyphKind.appWindow => LucideIconId.appWindow,
        ToolGlyphKind.slidersHorizontal => LucideIconId.slidersHorizontal,
        ToolGlyphKind.moon => LucideIconId.moon,
        ToolGlyphKind.sunMoon => LucideIconId.sunMoon,
        ToolGlyphKind.panelLeft => LucideIconId.panelLeft,
        ToolGlyphKind.sparkles => LucideIconId.sparkles,
        ToolGlyphKind.image => LucideIconId.image,
        ToolGlyphKind.type => LucideIconId.type,
        ToolGlyphKind.textScale => LucideIconId.aLargeSmall,
        ToolGlyphKind.save => LucideIconId.save,
        ToolGlyphKind.hardDrive => LucideIconId.hardDrive,
        ToolGlyphKind.rotateCcw => LucideIconId.rotateCcw,
        ToolGlyphKind.trash => LucideIconId.trash2,
        ToolGlyphKind.cornerUpRight => LucideIconId.cornerUpRight,
        ToolGlyphKind.power => LucideIconId.power,
        ToolGlyphKind.music => LucideIconId.music,
        ToolGlyphKind.grid => LucideIconId.grid2x2,
        ToolGlyphKind.package => LucideIconId.package,
        ToolGlyphKind.settings => LucideIconId.settings,
        ToolGlyphKind.check => LucideIconId.check,
        ToolGlyphKind.close => LucideIconId.x,
        ToolGlyphKind.moreVertical => LucideIconId.ellipsisVertical,
        ToolGlyphKind.arrowLeft => LucideIconId.arrowLeft,
        ToolGlyphKind.chevronsUpDown => LucideIconId.chevronsUpDown,
        ToolGlyphKind.droplet => LucideIconId.droplet,
        ToolGlyphKind.grip => LucideIconId.grip,
        ToolGlyphKind.layers => LucideIconId.layers,
        ToolGlyphKind.monitor => LucideIconId.monitor,
        ToolGlyphKind.plus => LucideIconId.plus,
      };

  @override
  Widget build(BuildContext context) => AppIcon(
        _iconId,
        color: color,
        size: size,
        strokeWidth: strokeWidth,
      );
}

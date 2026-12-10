import 'package:flutter/gestures.dart';
import 'dart:convert';

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../services/config_service.dart';
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';
import '../theme/ypm_theme.dart';
import 'tap.dart';
import 'icon_badge.dart';
import 'fluid_controls.dart';
import 'liquid_glass.dart';
import 'tool_glyph.dart';

Future<bool> confirmIconChanges(
    BuildContext context, List<IconChange> rows) async {
  if (!context.mounted) return false;
  final groups = <String, List<IconChange>>{
    for (final location in ['桌面', '开始菜单', '任务栏', '文件夹', '其他'])
      location: rows.where((row) => row.location == location).toList(),
  };
  final count = rows.where((row) => row.action != '未匹配').length;
  return await iconDialog<bool>(
          context,
          '确认图标变更',
          (route, theme) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                      height: (MediaQuery.sizeOf(route).height * .42)
                          .clamp(120.0, 260.0),
                      child: ListView(children: [
                        for (final entry in groups.entries)
                          if (entry.value.isNotEmpty ||
                              entry.key == '桌面' ||
                              entry.key == '开始菜单' ||
                              entry.key == '任务栏') ...[
                            Text(entry.key,
                                style: theme.sectionTitle(color: theme.ink)),
                            if (entry.value.isEmpty)
                              Text('本次无变更', style: theme.caption()),
                            for (final row in entry.value)
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('${row.action} · ${row.name}',
                                            style: theme.body()),
                                        if (row.path case final path?)
                                          Text(path, style: theme.caption()),
                                      ])),
                            const SizedBox(height: 12),
                          ],
                      ])),
                  const SizedBox(height: 8),
                  SizedBox(
                      width: double.infinity,
                      child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          children: [
                            iconAction(
                                theme, '取消', () => Navigator.pop(route, false)),
                            iconAction(
                                theme,
                                '确认应用 $count 项',
                                count == 0
                                    ? null
                                    : () => Navigator.pop(route, true),
                                primary: true),
                          ])),
                ],
              )) ==
      true;
}

Widget startMenuSyncAction(
        YpmTheme theme, bool checked, ValueChanged<bool>? onChanged,
        {bool hasMatch = true,
        VoidCallback? onMissing,
        bool compact = false}) =>
    _locationSyncAction(theme, '同步开始菜单', checked, onChanged,
        hasMatch: hasMatch, onMissing: onMissing, compact: compact);

Widget _locationSyncAction(YpmTheme theme, String label, bool checked,
        ValueChanged<bool>? onChanged,
        {required bool hasMatch,
        VoidCallback? onMissing,
        required bool compact}) =>
    Semantics(
        checked: hasMatch && checked,
        label: hasMatch ? label : '$label，未找到匹配项',
        child: ExcludeSemantics(
          child: iconAction(
              theme,
              '$label${hasMatch || compact ? '' : ' · 未匹配'}',
              hasMatch
                  ? (onChanged == null ? null : () => onChanged(!checked))
                  : onMissing,
              leading: SquircleCheckbox(
                checked: hasMatch && checked,
                circular: compact,
                activeColor: theme.accentColor,
                checkColor: theme.accentInk,
                borderColor: theme.faint,
              )),
        ));

Widget pageBackButton(YpmTheme theme, VoidCallback onTap) =>
    LiquidGlassCircleButton(
      label: '返回',
      icon: ToolGlyphKind.arrowLeft,
      iconSize: 19,
      onTap: onTap,
    );

Widget iconAction(YpmTheme theme, String label, VoidCallback? action,
    {bool primary = false,
    bool danger = false,
    Widget? leading,
    double? height,
    TextStyle? labelStyle}) {
  final emphasized = primary && action != null;
  final isDanger = !emphasized && danger && action != null;
  final dangerInk =
      theme.dark ? const Color(0xFFFF8A98) : const Color(0xFFDC2626);
  final dangerBase =
      theme.dark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
  final color = action == null
      ? theme.faint
      : emphasized
          ? theme.accentInk
          : isDanger
              ? dangerInk
              : theme.ink;
  final normalBg = emphasized
      ? theme.accentColor
      : isDanger
          ? dangerBase.withValues(alpha: theme.dark ? 0.14 : 0.09)
          : theme.raised;
  final hoverBg = emphasized
      ? theme.accentColor.withValues(alpha: .88)
      : isDanger
          ? dangerBase.withValues(alpha: theme.dark ? 0.22 : 0.15)
          : theme.hover;
  return Tap(
    radius: 99,
    keepContrast: emphasized,
    normalBg: normalBg,
    hoverBg: hoverBg,
    padding:
        EdgeInsets.symmetric(horizontal: 14, vertical: height == null ? 8 : 0),
    onTap: action,
    child: SizedBox(
        height: height,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading, const SizedBox(width: 6)],
          Text(label,
              style: labelStyle ??
                  theme.buttonLabel(
                    color: color,
                    emphasized: primary,
                  )),
        ])),
  );
}

Future<T?> iconDialog<T>(BuildContext context, String title,
    Widget Function(BuildContext, YpmTheme) content,
    {bool dismissWithBackMouse = false}) {
  final theme = YpmThemeScope.of(context);
  final reduceMotion = theme.scene == VisualScenePreset.silentEco ||
      MediaQuery.disableAnimationsOf(context);
  final dialogShape = theme.squircle(
    22,
    borderColor: theme.lineStrong,
  );
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: false,
    barrierColor: Color(theme.dark ? 0x68000000 : 0x38000000),
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
    transitionBuilder: (context, animation, _, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (route, animation, secondaryAnimation) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        if (event.kind == PointerDeviceKind.mouse &&
            event.buttons == kBackMouseButton) {
          Navigator.pop(route);
        }
      },
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: YpmThemeScope(
                theme: theme,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: theme.ground,
                    shape: dialogShape,
                    shadows: const [
                      BoxShadow(
                        color: Color(0x38000000),
                        blurRadius: 24,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipPath(
                    clipper: ShapeBorderClipper(shape: dialogShape),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(title, style: theme.dialogTitle())),
                            if (dismissWithBackMouse)
                              iconAction(
                                  theme, '关闭', () => Navigator.pop(route)),
                          ]),
                          const SizedBox(height: 12),
                          content(route, theme),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<bool> confirmIcons(
        BuildContext context, String title, String message) async =>
    await iconDialog<bool>(
        context,
        title,
        (route, theme) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: theme.text(size: 13)),
                const SizedBox(height: 14),
                SizedBox(
                    width: double.infinity,
                    child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        children: [
                          iconAction(
                              theme, '取消', () => Navigator.pop(route, false)),
                          iconAction(
                              theme, '确认', () => Navigator.pop(route, true),
                              primary: true),
                        ])),
              ],
            )) ??
    false;

String _formatSnapshotTime(String raw) {
  final match = RegExp(r'^snap-(\d+)(?:-\d+)?$').firstMatch(raw.trim());
  if (match == null) return raw;
  final secs = int.tryParse(match.group(1) ?? '');
  if (secs == null) return raw;
  final dt = DateTime.fromMillisecondsSinceEpoch(secs * 1000).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
}

String _formatBackupId(String raw) {
  final trimmed = raw.trim();
  final match = RegExp(r'^snap-(\d+)(?:-(\d+))?$').firstMatch(trimmed);
  if (match == null) return trimmed;
  final secs = int.tryParse(match.group(1) ?? '');
  if (secs == null) return trimmed;
  final dt = DateTime.fromMillisecondsSinceEpoch(secs * 1000).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final formatted =
      '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  final suffix = match.group(2);
  return suffix == null ? formatted : '$formatted #$suffix';
}

Future<void> showSnapshots(
    BuildContext context, AppController controller) async {
  await controller.runIconOperation(() async {
    await ShortcutLibrary.initialize();
    final snapshots = await iconSnapshots();
    if (!context.mounted) return;
    final id = await iconDialog<String>(
      context,
      '快照',
      (route, theme) {
        final cardShape = theme.cardShape(radius: YpmTheme.controlRadius);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('暂无快照', style: theme.body(color: theme.muted)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: theme.surface,
                    shape: cardShape,
                  ),
                  child: ClipPath(
                    clipper: ShapeBorderClipper(shape: cardShape),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: snapshots.length,
                      separatorBuilder: (_, __) => Container(
                        height: 1,
                        color: theme.hairline,
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      itemBuilder: (_, index) {
                        final snapshot = snapshots[index];
                        return Tap(
                          radius: 0,
                          scaleOnInteraction: false,
                          hoverBg: theme.hover,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          onTap: () => Navigator.pop(route, snapshot.id),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _formatSnapshotTime(snapshot.createdAt),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.rowTitle(),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${snapshot.count} 项',
                                style: theme.caption(color: theme.muted),
                              ),
                              const SizedBox(width: 6),
                              ToolGlyph(
                                ToolGlyphKind.chevronRight,
                                size: 15,
                                color: theme.faint,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                iconAction(theme, '关闭', () => Navigator.pop(route)),
              ],
            ),
          ],
        );
      },
    );
    if (id == null || !context.mounted) return;
    if (await confirmIcons(context, '还原快照', '将快照中的快捷方式还原为备份时的图标。')) {
      final result = await recoverIcons(
        action: 'snapshot',
        value: id,
        excluded: controller.excludedShortcuts.toList(),
      );
      await controller.finishIconOperation(result, '还原');
    }
  });
}

Future<void> saveCurrentIcons(BuildContext context, AppController controller) =>
    controller.runIconOperation(() async {
      if (controller.shortcutLoading || controller.shortcutScanFailed) {
        controller.showToast('请等待快捷方式扫描完成后再保存');
        return;
      }
      final paths = controller.shortcuts
          .map((item) => item.shortcutPath)
          .nonNulls
          .where((path) => !controller.isExcluded(path))
          .toSet();
      if (paths.isEmpty) {
        controller.showToast('没有可保存的快捷方式');
        return;
      }
      final confirmed = await confirmIcons(
          context, '保存当前图标', '保存当前扫描到的 ${paths.length} 个快捷方式图标，覆盖上一份一键恢复保存点。');
      if (!confirmed) return;
      await ShortcutLibrary.initialize();
      final result = await recoverIcons(
        action: 'save_current',
        value: jsonEncode(paths.toList()),
        excluded: [],
      );
      controller.showToast('已保存 ${result.succeeded} 个快捷方式图标');
    });

Future<void> restoreIcons(BuildContext context, AppController controller,
        {required bool reapply}) =>
    controller.runIconOperation(() async {
      final confirmed = await confirmIcons(context, reapply ? '一键恢复' : '还原原始图标',
          reapply ? '恢复到最近一次保存的图标。' : '将有快照记录的快捷方式还原为最早备份的图标。');
      if (!confirmed) return;
      await ShortcutLibrary.initialize();
      final result = await recoverIcons(
          action: reapply ? 'reapply' : 'all',
          value: '',
          excluded: controller.excludedShortcuts.toList());
      await controller.finishIconOperation(result, '恢复');
    });

Future<void> restoreSingleIcon(
        BuildContext context, AppController controller, String path) =>
    controller.runIconOperation(() async {
      if (!await confirmIcons(context, '还原原始图标', '还原此快捷方式最早备份的图标。')) return;
      await ShortcutLibrary.initialize();
      await controller.finishIconOperation(
          await recoverIcons(action: 'one', value: path, excluded: []), '还原');
    });

Future<void> importIconPack(BuildContext context, AppController controller,
        {required String location}) =>
    controller.runIconOperation(() async {
      final directory = await getDirectoryPath();
      if (directory == null || !context.mounted) return;
      await ShortcutLibrary.initialize();
      final paths = controller.shortcuts
          .where((item) => location == '全部' || item.folder == location)
          .where((item) => item.status != ShortcutStatus.broken)
          .map((item) => item.shortcutPath)
          .nonNulls
          .where((path) => !controller.isExcluded(path))
          .toList();
      if (paths.isEmpty) {
        controller.showToast('此位置没有可导入的快捷方式');
        return;
      }
      final rows = await planIconPack(paths: paths, directory: directory);
      if (!context.mounted) return;
      await applyPackMatches(context, controller, rows,
          title: '图标包匹配 · $location');
    });

Future<void> applyPackMatches(
    BuildContext context, AppController controller, List<PackMatch> rows,
    {String title = '图标包匹配'}) async {
  final choices = <String, String>{
    for (final row in rows)
      if (row.selected) row.shortcut: row.candidates.first,
  };
  var syncStartMenu = false;
  final desktopRows = controller.shortcuts
      .where((item) =>
          item.folder == '桌面' &&
          rows.any((row) => row.shortcut == item.shortcutPath))
      .toList();
  final confirmed = await iconDialog<bool>(
    context,
    title,
    (route, theme) => StatefulBuilder(
        builder: (_, update) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (rows.isEmpty) Text('没有匹配的图标', style: theme.text(size: 13)),
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.name,
                              style: theme.body(weight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final path in row.candidates.take(5))
                              iconAction(
                                theme,
                                Uri.file(path, windows: true).pathSegments.last,
                                () {
                                  update(() {
                                    if (choices[row.shortcut] == path) {
                                      choices.remove(row.shortcut);
                                    } else {
                                      choices[row.shortcut] = path;
                                    }
                                  });
                                },
                                primary: choices[row.shortcut] == path,
                                leading: choices[row.shortcut] == path
                                    ? ToolGlyph(ToolGlyphKind.check,
                                        size: 14, color: theme.accentInk)
                                    : null,
                              ),
                          ]),
                        ]),
                  ),
                Wrap(spacing: 8, children: [
                  if (desktopRows.isNotEmpty)
                    startMenuSyncAction(
                      theme,
                      syncStartMenu,
                      (value) => update(() => syncStartMenu = value),
                    ),
                  iconAction(theme, '取消', () => Navigator.pop(route, false)),
                  iconAction(
                      theme,
                      '查看变更',
                      choices.isEmpty
                          ? null
                          : () => Navigator.pop(route, true)),
                ]),
              ],
            )),
  );
  if (confirmed != true) return;
  final requests = <IconWrite>[];
  for (final entry in choices.entries) {
    requests.add(IconWrite(
        shortcut: entry.key, png: await readIconImage(path: entry.value)));
  }
  final report = await controller.writeIconRequests(requests,
      sync: syncStartMenu,
      confirm: (rows) => confirmIconChanges(context, rows));
  if (report != null) await controller.finishIconOperation(report, '应用');
}

Future<void> manageTheme(BuildContext context, AppController controller,
        {required bool export}) =>
    controller.runIconOperation(() async {
      const type = XTypeGroup(label: 'IconForge 主题', extensions: ['iftheme']);
      await ShortcutLibrary.initialize();
      final paths = controller.filteredShortcuts
          .map((item) => item.shortcutPath)
          .nonNulls
          .toList();
      if (export) {
        final file = await getSaveLocation(
            suggestedName: 'DeskMint.iftheme', acceptedTypeGroups: [type]);
        if (file == null) return;
        final name = Uri.file(file.path, windows: true)
            .pathSegments
            .last
            .replaceFirst(RegExp(r'\.iftheme$', caseSensitive: false), '');
        controller.showToast(await exportIconTheme(
            path: file.path,
            name: name,
            paths: paths,
            presets: controller.portableStyles));
        return;
      }
      final file = await openFile(acceptedTypeGroups: [type]);
      if (file == null || !context.mounted) return;
      final theme = await inspectIconTheme(path: file.path);
      if (!context.mounted ||
          !await confirmIcons(context, theme.name,
              '${theme.icons} 个图标 · ${theme.presets.length} 个样式。导入后可预览匹配，再选择要应用的图标。')) {
        return;
      }
      final rows = await matchIconTheme(
          path: file.path,
          paths: paths.where((path) => !controller.isExcluded(path)).toList());
      controller.portableStyles = await mergeThemeStyles(
          current: controller.portableStyles, incoming: theme.presets);
      DeskMintConfigService.saveNow(controller);
      if (context.mounted) await applyPackMatches(context, controller, rows);
    });

Future<void> saveStyle(
    BuildContext context, AppController controller, ShortcutItem item) async {
  final field = TextEditingController();
  final focus = FocusNode();
  try {
    final name = await iconDialog<String>(
        context,
        '保存样式',
        (route, theme) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: ShapeDecoration(
                      color: theme.raised,
                      shape: theme.cardShape(radius: YpmTheme.controlRadius),
                    ),
                    child: EditableText(
                        controller: field,
                        focusNode: focus,
                        autofocus: true,
                        style: theme.body(),
                        cursorColor: theme.accentColor,
                        backgroundCursorColor: theme.ground)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  iconAction(theme, '取消', () => Navigator.pop(route)),
                  iconAction(theme, '保存',
                      () => Navigator.pop(route, field.text.trim())),
                ]),
              ],
            ));
    if (name == null || name.isEmpty) return;
    await controller.runIconOperation(() async {
      await ShortcutLibrary.initialize();
      controller.portableStyles = await mergeThemeStyles(
          current: controller.portableStyles,
          incoming: [StudioPreset.encode(name, item)]);
      DeskMintConfigService.saveNow(controller);
      controller.showToast('样式已保存');
    });
  } finally {
    // The route can still paint its close transition after its result resolves.
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      field.dispose();
      focus.dispose();
    });
  }
}

Widget buildBackupSpaceDialogBody({
  required BuildContext route,
  required YpmTheme theme,
  required List<BackupInventoryRow> rows,
  required Set<String> selected,
  required void Function(VoidCallback) update,
}) {
  final totalKiB =
      (rows.fold<double>(0, (sum, row) => sum + row.bytes) / 1024)
          .toStringAsFixed(1);
  final summaryText = selected.isEmpty
      ? '共 ${rows.length} 份备份 · $totalKiB KiB'
      : '共 ${rows.length} 份备份 · $totalKiB KiB · 已选 ${selected.length} 项';
  final cardShape = theme.cardShape(radius: YpmTheme.controlRadius);

  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(summaryText, style: theme.caption(color: theme.muted)),
      const SizedBox(height: 10),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('暂无备份', style: theme.body(color: theme.muted)),
        )
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: theme.surface,
              shape: cardShape,
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: cardShape),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: rows.length,
                separatorBuilder: (_, __) => Container(
                  height: 1,
                  color: theme.hairline,
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                ),
                itemBuilder: (_, index) {
                  final row = rows[index];
                  final isProtected = row.protection != null;
                  final isSelected = selected.contains(row.id);
                  final kb = (row.bytes / 1024).toStringAsFixed(1);
                  final subtitle = isProtected
                      ? '${row.count} 项 · ${row.protection}'
                      : '${row.count} 项';

                  final Widget indicator;
                  if (isProtected) {
                    indicator = SizedBox.square(
                      dimension: 18,
                      child: Center(
                        child: ToolGlyph(
                          ToolGlyphKind.shield,
                          size: 14,
                          color: theme.faint,
                          strokeWidth: 1.8,
                        ),
                      ),
                    );
                  } else if (isSelected) {
                    indicator = Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: theme.accentColor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: ToolGlyph(
                          ToolGlyphKind.check,
                          size: 11.5,
                          color: theme.accentInk,
                          strokeWidth: 2.3,
                        ),
                      ),
                    );
                  } else {
                    indicator = Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.faint.withValues(alpha: 0.7),
                          width: 1.4,
                        ),
                      ),
                    );
                  }

                  return Tap(
                    radius: 0,
                    scaleOnInteraction: false,
                    normalBg: isSelected
                        ? theme.accentSoft.withValues(alpha: 0.35)
                        : null,
                    hoverBg: isProtected ? null : theme.hover,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    onTap: isProtected
                        ? null
                        : () => update(() {
                              if (!selected.add(row.id)) {
                                selected.remove(row.id);
                              }
                            }),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1.5),
                          child: indicator,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _formatBackupId(row.id),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.rowTitle(
                                        color: isProtected
                                            ? theme.muted
                                            : theme.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '$kb KiB',
                                    style: theme.caption(color: theme.muted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                softWrap: true,
                                style: theme.caption(color: theme.faint),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          iconAction(theme, '关闭', () => Navigator.pop(route, false)),
          const SizedBox(width: 8),
          iconAction(
            theme,
            '清理所选',
            selected.isEmpty ? null : () => Navigator.pop(route, true),
            primary: selected.isNotEmpty,
          ),
        ],
      ),
    ],
  );
}

Future<void> manageBackupSpace(
        BuildContext context, AppController controller) =>
    controller.runIconOperation(() async {
      await ShortcutLibrary.initialize();
      final rows = await backupInventory();
      if (!context.mounted) return;
      final selected = <String>{};
      final confirm = await iconDialog<bool>(
        context,
        '备份空间',
        (route, theme) => StatefulBuilder(
          builder: (_, update) => buildBackupSpaceDialogBody(
            route: route,
            theme: theme,
            rows: rows,
            selected: selected,
            update: update,
          ),
        ),
      );
      if (confirm == true &&
          context.mounted &&
          await confirmIcons(
              context, '清理备份', '删除以下快照副本？\n${selected.join('\n')}')) {
        controller.showToast(await cleanupIconBackups(ids: selected.toList()));
      }
    });

Future<void> exportIcon(AppController controller, ShortcutItem item,
        {required bool ico}) =>
    controller.runIconOperation(() async {
      final ext = ico ? 'ico' : 'png';
      final destination = await getSaveLocation(
          suggestedName: 'DeskMint.$ext',
          acceptedTypeGroups: [
            XTypeGroup(label: ext.toUpperCase(), extensions: [ext])
          ]);
      if (destination == null) return;
      await ShortcutLibrary.initialize();
      await exportRenderedIcon(
          path: destination.path,
          png: await renderIcon(
            item,
            shadow: controller.softShadowEnabled,
            stylePreset: item.stylePreset,
            smartTrim: item.smartTrim,
          ));
      controller.showToast('已导出图标');
    });

Future<void> pickLocalArtwork(AppController controller, String id) async {
  final file = await openFile(acceptedTypeGroups: const [
    XTypeGroup(
        label: '图片与图标',
        extensions: ['png', 'ico', 'jpg', 'jpeg', 'webp', 'bmp']),
  ]);
  if (file != null) {
    await controller.loadArtwork(id, () => readIconImage(path: file.path));
  }
}

Future<void> pickResourceArtwork(
    BuildContext context, AppController controller, String id) async {
  final file = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: 'Windows 图标资源', extensions: ['exe', 'dll', 'icl', 'ico']),
  ]);
  if (file == null || !context.mounted) return;
  await controller.loadArtwork(id, () async {
    var start = 0;
    while (context.mounted) {
      final page = await readResourceIcons(path: file.path, start: start);
      if (!context.mounted) break;
      final selection = await iconDialog<int>(
          context,
          file.name,
          (route, theme) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final icon in page.icons)
                      Tap(
                        onTap: () => Navigator.pop(route, icon.index),
                        child: Column(children: [
                          Image.memory(icon.png, width: 42, height: 42),
                          Text('${icon.index}', style: theme.text(size: 11)),
                        ]),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    iconAction(theme, '上一页',
                        start == 0 ? null : () => Navigator.pop(route, -1)),
                    iconAction(
                        theme,
                        '下一页',
                        start + 24 >= page.total
                            ? null
                            : () => Navigator.pop(route, -2)),
                    iconAction(theme, '关闭', () => Navigator.pop(route)),
                  ]),
                ],
              ));
      if (selection == null) break;
      if (selection >= 0) {
        return extractResourceIcon(path: file.path, index: selection);
      }
      start += selection == -1 ? -24 : 24;
    }
    return Uint8List(0);
  });
}

Future<void> pickArtworkColor(
    BuildContext context, AppController controller, ShortcutItem item) async {
  final replacement = item.artworkBytes;
  ui.Codec? codec;
  ui.Image? image;
  try {
    final source = replacement ??
        (item.shortcutPath == null
            ? item.previewPng
            : (await item.studioArtwork)?.original);
    if (!context.mounted || controller.selected != item) return;
    if (source == null || source.isEmpty) {
      controller.showToast('请先选择图标素材');
      return;
    }
    codec = await ui.instantiateImageCodec(source,
        targetWidth: 256, allowUpscaling: false);
    final artwork = (await codec.getNextFrame()).image;
    image = artwork;
    final pixels =
        await artwork.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (pixels == null || !context.mounted || controller.selected != item) {
      return;
    }

    Color? sample(int x, int y) {
      final offset = (y * artwork.width + x) * 4;
      if (pixels.getUint8(offset + 3) < 192) return null;
      return Color.fromARGB(255, pixels.getUint8(offset),
          pixels.getUint8(offset + 1), pixels.getUint8(offset + 2));
    }

    final color = await iconDialog<Color>(context, '从图标取色', (route, theme) {
      final fit = applyBoxFit(
              BoxFit.contain,
              Size(artwork.width.toDouble(), artwork.height.toDouble()),
              const Size.square(200))
          .destination;
      return Column(children: [
        GestureDetector(
          onTapUp: (event) {
            final x = (event.localPosition.dx / fit.width * artwork.width)
                .floor()
                .clamp(0, artwork.width - 1);
            final y = (event.localPosition.dy / fit.height * artwork.height)
                .floor()
                .clamp(0, artwork.height - 1);
            final picked = sample(x, y);
            if (picked != null) Navigator.pop(route, picked);
          },
          child: RawImage(
              image: artwork,
              width: fit.width,
              height: fit.height,
              fit: BoxFit.contain),
        ),
        const SizedBox(height: 12),
        iconAction(theme, '取消', () => Navigator.pop(route)),
      ]);
    });
    if (controller.selected != item || item.artworkBytes != replacement) return;
    if (color == null) return;
    controller.updateSelected(
      bgStart: color,
      bgEnd: color,
      scale: 100,
      recordUndo: true,
    );
  } catch (_) {
    if (context.mounted && controller.selected == item) {
      controller.showToast('无法读取图标颜色');
    }
  } finally {
    // The dialog route may still paint during its closing transition.
    if (image != null) {
      final usedImage = image;
      Future<void>.delayed(
          const Duration(milliseconds: 500), usedImage.dispose);
    }
    codec?.dispose();
  }
}

Future<void> editGradient(
    BuildContext context, AppController controller, ShortcutItem item) async {
  String hex(Color color) =>
      color.toARGB32().toRadixString(16).substring(2).toUpperCase();
  final values = await iconDialog<List<Color>>(
      context,
      '渐变颜色',
      (route, theme) => _GradientFields(
          route: route,
          theme: theme,
          start: hex(item.bgStart),
          end: hex(item.bgEnd)));
  if (values != null && controller.editingId == item.id) {
    controller.updateSelected(
        bgStart: values[0], bgEnd: values[1], recordUndo: true);
  }
}

class _GradientFields extends StatefulWidget {
  const _GradientFields(
      {required this.route,
      required this.theme,
      required this.start,
      required this.end});
  final BuildContext route;
  final YpmTheme theme;
  final String start;
  final String end;

  @override
  State<_GradientFields> createState() => _GradientFieldsState();
}

class _GradientFieldsState extends State<_GradientFields> {
  late final fields = [
    TextEditingController(text: widget.start),
    TextEditingController(text: widget.end)
  ];
  final focus = [FocusNode(), FocusNode()];
  bool valid = true;

  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    for (final node in focus) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 2; i++) ...[
        Text(i == 0 ? '起始色' : '结束色', style: theme.sectionTitle()),
        const SizedBox(height: 6),
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: ShapeDecoration(
              color: theme.raised,
              shape: theme.cardShape(radius: YpmTheme.controlRadius),
            ),
            child: EditableText(
                controller: fields[i],
                focusNode: focus[i],
                style: theme.body(),
                cursorColor: theme.accentColor,
                backgroundCursorColor: theme.ground)),
      ],
      if (!valid)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('请输入六位十六进制颜色，例如 10B981',
              style: theme.caption(color: theme.accentColor)),
        ),
      Wrap(spacing: 8, children: [
        iconAction(theme, '取消', () => Navigator.pop(widget.route)),
        iconAction(theme, '应用', () {
          final values = fields
              .map((field) => field.text.trim().replaceFirst('#', ''))
              .toList();
          if (!values.every(RegExp(r'^[0-9a-fA-F]{6}$').hasMatch)) {
            setState(() => valid = false);
            return;
          }
          Navigator.pop(
              widget.route,
              values
                  .map((value) =>
                      Color(0xFF000000 | int.parse(value, radix: 16)))
                  .toList());
        }),
      ]),
    ]);
  }
}

Future<void> pickCustomFontFile(AppController controller) async {
  final file = await openFile(acceptedTypeGroups: const [
    XTypeGroup(label: '字体文件', extensions: ['ttf', 'otf']),
  ]);
  if (file == null) return;
  try {
    final ok = await controller.loadFontFile(file.path);
    if (!ok) {
      controller.showToast('无法加载该字体文件');
    }
  } catch (error) {
    controller.showToast('字体加载失败：$error');
  }
}

Future<void> showSystemFontPicker(
    BuildContext context, AppController controller) async {
  await ShortcutLibrary.initialize();
  final fonts = await listSystemFonts();
  if (!context.mounted) return;
  final picked = await iconDialog<String>(
    context,
    '选择系统字体',
    (route, theme) => _SystemFontPickerBody(
      route: route,
      theme: theme,
      fonts: fonts,
      currentFont: controller.customFontFamily,
    ),
  );
  if (picked != null) {
    controller.setFontFamily(picked);
  }
}

class _SystemFontPickerBody extends StatefulWidget {
  final BuildContext route;
  final YpmTheme theme;
  final List<String> fonts;
  final String currentFont;
  const _SystemFontPickerBody({
    required this.route,
    required this.theme,
    required this.fonts,
    required this.currentFont,
  });

  @override
  State<_SystemFontPickerBody> createState() => _SystemFontPickerBodyState();
}

class _SystemFontPickerBodyState extends State<_SystemFontPickerBody> {
  final TextEditingController _query = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final q = _query.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.fonts
        : widget.fonts
            .where((f) => YpmTheme.fontSearchMatches(f, q))
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: ShapeDecoration(
            color: theme.surface,
            shape: theme.cardShape(radius: YpmTheme.controlRadius),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (_query.text.isEmpty)
                Text('搜索已安装字体名…', style: theme.body(color: theme.faint)),
              EditableText(
                controller: _query,
                focusNode: _focus,
                style: theme.body(),
                cursorColor: theme.accentColor,
                backgroundCursorColor: theme.raised,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '共 ${filtered.length} 个可用系统字体（点选即生效）',
          style: theme.caption(),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final name = filtered[index];
              final selected =
                  YpmTheme.areSameFontFamily(name, widget.currentFont);
              return Tap(
                radius: YpmTheme.controlRadius,
                normalBg: selected ? theme.accentSoft : theme.surface,
                hoverBg: theme.hover,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                onTap: () => Navigator.pop(widget.route, name),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textForFont(
                          name,
                          size: 13.5,
                          weight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? theme.accentColor : theme.ink,
                          height: 1.28,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Aa 中文',
                      style: theme.textForFont(
                        name,
                        size: 12,
                        color: theme.muted,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          iconAction(theme, '恢复默认', () => Navigator.pop(widget.route, '')),
          iconAction(theme, '关闭', () => Navigator.pop(widget.route)),
        ]),
      ],
    );
  }
}

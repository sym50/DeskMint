import '../widgets/bottom_navigation_inset.dart';
import 'package:flutter/gestures.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import '../widgets/tool_glyph.dart';
import 'package:flutter/widgets.dart';
import '../models/shortcut_item.dart';
import '../theme/ypm_theme.dart';
import '../widgets/tap.dart';
import '../widgets/fluid_controls.dart';
import '../widgets/custom_background.dart';
import '../widgets/material_panel.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/icon_dialogs.dart';
import '../widgets/color_wheel_picker.dart';
import '../widgets/theme_previews.dart';
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';

class SettingsPage extends StatelessWidget {
  final AppController controller;
  const SettingsPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return ListView(
      padding: YpmTheme.pageHeaderPadding
          .copyWith(bottom: 36 + BottomNavigationInset.of(context)),
      children: [
        Text('设置', style: theme.pageTitle()),
        const SizedBox(height: YpmTheme.pageHeadingGap),
        _section(
          theme,
          '外观',
          [
            Tap(
              leading: ToolGlyph(ToolGlyphKind.palette,
                  size: 19, color: theme.muted, strokeWidth: 1.75),
              hoverBg: theme.hover,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              onTap: () {
                final reducedMotion = controller.reduceMotion ||
                    MediaQuery.disableAnimationsOf(context);
                final duration = reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 240);
                Navigator.of(context).push(PageRouteBuilder<void>(
                  transitionDuration: duration,
                  reverseTransitionDuration: duration,
                  pageBuilder: (route, _, __) => Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (event) {
                      if (event.kind == PointerDeviceKind.mouse &&
                          event.buttons == kBackMouseButton) {
                        Navigator.pop(route);
                      }
                    },
                    child: ThemeSettingsPage(controller: controller),
                  ),
                  transitionsBuilder: (_, animation, __, child) =>
                      SlideTransition(
                    position: animation
                        .drive(CurveTween(curve: Curves.easeOutCubic))
                        .drive(Tween(
                            begin: const Offset(1, 0), end: Offset.zero)),
                    child: child,
                  ),
                ));
              },
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 54),
                  child: Row(children: [
                    Expanded(child: Text('主题', style: theme.rowTitle())),
                    Text(controller.appearanceMode.label,
                        style: theme.body(color: theme.muted)),
                    const SizedBox(width: 10),
                    ToolGlyph(ToolGlyphKind.chevronRight,
                        size: 16, color: theme.muted, strokeWidth: 1.75),
                  ])),
            ),
            _SettingToggle(
              label: '棋盘格',
              value: !controller.hideCheckerboard,
              onTap: controller.toggleCheckerboard,
            ),
          ],
          first: true,
        ),
        _section(theme, '备份与恢复', [
          _action(theme, '保存当前图标', () => saveCurrentIcons(context, controller)),
          _action(theme, '快照', () => showSnapshots(context, controller)),
          _action(theme, '备份空间', () => manageBackupSpace(context, controller)),
          _action(
            theme,
            '还原原始图标',
            () => restoreIcons(context, controller, reapply: false),
            danger: true,
          ),
        ]),
        _section(theme, '系统操作', [
          _action(theme, '批量修改图标', controller.enterBatchMode),
          _action(theme, '检测失效项', () => _inspectShortcuts(context)),
          _action(theme, '清理已卸载应用残留', () => _cleanResidue(context)),
          _action(
              theme,
              '刷新 Windows 图标',
              () => controller.runIconOperation(() async {
                    await ShortcutLibrary.initialize();
                    await refreshWindowsIcons();
                    await controller.refreshShortcuts();
                  })),
          for (final apps in [true, false])
            _action(
                theme,
                apps ? '应用快捷方式' : '图标目录',
                () => controller.runIconOperation(() async {
                      await ShortcutLibrary.initialize();
                      await openIconFolder(apps: apps);
                    })),
          _action(theme, '以管理员身份启动', controller.restartElevated),
          _SettingToggle(
            label: '缺少时创建开始菜单快捷方式',
            value: controller.createMissingStartMenu,
            onTap: controller.iconOperationBusy
                ? null
                : controller.toggleCreateMissingStartMenu,
          ),
        ]),
      ],
    );
  }

  Future<void> _cleanResidue(BuildContext context) =>
      controller.runIconOperation(() async {
        if (controller.shortcutLoading || controller.shortcutScanFailed) {
          controller.showToast('请先刷新图标库');
          return;
        }
        if (!controller.shortcutScanComplete) {
          final failed = controller.shortcutScanFailedDirs;
          final message = failed.isEmpty
              ? '快捷方式扫描不完整，已暂停清理以保护仍被引用的图标。'
              : '以下目录读取失败，已暂停清理以保护仍被引用的图标：\n${failed.join('\n')}';
          controller.showToast('快捷方式扫描不完整，已暂停清理');
          if (!context.mounted) return;
          await iconDialog<void>(
            context,
            '暂不可清理残留',
            (route, theme) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: theme.text(size: 13)),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: iconAction(
                    theme,
                    '关闭',
                    () => Navigator.pop(route),
                    primary: true,
                  ),
                ),
              ],
            ),
          );
          return;
        }
        final preview = await controller.manageResidue('residue_preview');
        if (!context.mounted) return;
        final sizeMb = preview.errors.isEmpty ? '0.00' : preview.errors.first;
        final notes = preview.errors.length > 1
            ? preview.errors.sublist(1)
            : const <String>[];
        if (preview.succeeded == 0 &&
            preview.skipped == 0 &&
            sizeMb == '0.00') {
          final incompleteNotice = notes.where((line) =>
              line.contains('扫描不完整') ||
              line.contains('扫描未完成') ||
              line.contains('无法读取') ||
              line.contains('无法解析'));
          if (incompleteNotice.isNotEmpty) {
            final notice = incompleteNotice.join('\n');
            controller.showToast('扫描不完整，已暂停清理');
            await iconDialog<void>(
              context,
              '暂不可清理残留',
              (route, theme) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(notice, style: theme.text(size: 13)),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerRight,
                    child: iconAction(
                      theme,
                      '关闭',
                      () => Navigator.pop(route),
                      primary: true,
                    ),
                  ),
                ],
              ),
            );
          } else {
            controller.showToast('未发现可清理的残留');
          }
          return;
        }
        final confirmed = await iconDialog<bool>(
              context,
              '清理已卸载应用残留',
              (route, theme) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '将清理 ${preview.succeeded} 条已卸载应用记录、${preview.skipped} 个孤儿图标（$sizeMb MB）。',
                    style: theme.body(weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  for (final note in notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(note, style: theme.caption(color: theme.muted)),
                    ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      children: [
                        iconAction(
                          theme,
                          '取消',
                          () => Navigator.pop(route, false),
                        ),
                        iconAction(
                          theme,
                          '确认清理',
                          () => Navigator.pop(route, true),
                          primary: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ) ??
            false;
        if (!confirmed) return;
        final result = await controller.manageResidue('residue_clean');
        await controller.finishIconOperation(result, '清理');
        if (result.errors.isNotEmpty && context.mounted) {
          await iconDialog<void>(
            context,
            '部分残留未能清理',
            (route, theme) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '以下项目未能移入回收站，已保留待清理状态以便稍后重试：',
                  style: theme.text(size: 13),
                ),
                const SizedBox(height: 8),
                for (final err in result.errors)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(err, style: theme.caption(color: theme.muted)),
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: iconAction(
                    theme,
                    '关闭',
                    () => Navigator.pop(route),
                    primary: true,
                  ),
                ),
              ],
            ),
          );
        }
      });

  Future<void> _inspectShortcuts(BuildContext context) async {
    if (!await controller.checkTargets() || !context.mounted) return;
    final shown = <String>{};
    final results = controller.shortcuts.where((item) {
      final path = item.shortcutPath?.toLowerCase();
      return path != null &&
          controller.missingTargets.contains(path) &&
          shown.add(path);
    }).toList();
    final clean = await iconDialog<bool>(
        context,
        '失效快捷方式',
        (route, theme) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(results.isEmpty ? '未发现失效快捷方式' : '发现 ${results.length} 项',
                    style: theme.text(color: theme.muted)),
                for (final item in results)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${item.name} · ${item.folder}',
                              style: theme.text(weight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 8, runSpacing: 6, children: [
                            iconAction(theme, '在资源管理器中定位', () async {
                              final path = item.shortcutPath!;
                              if (!await File(path).exists()) {
                                controller.showToast('快捷方式已移除，请重新检测');
                                return;
                              }
                              try {
                                await Process.start(
                                    'explorer.exe', ['/select,$path']);
                              } on ProcessException {
                                controller.showToast('无法打开资源管理器');
                              }
                            }),
                            iconAction(theme, '复制路径', () async {
                              await Clipboard.setData(
                                  ClipboardData(text: item.shortcutPath!));
                            }),
                          ]),
                        ]),
                  ),
                const SizedBox(height: 16),
                Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(spacing: 8, children: [
                      iconAction(theme, '关闭', () => Navigator.pop(route)),
                      if (results.isNotEmpty)
                        iconAction(
                            theme, '清理失效项', () => Navigator.pop(route, true)),
                    ])),
              ],
            ));
    if (clean != true || !context.mounted) return;
    if (!await confirmIcons(
        context, '清理失效项', '重新核对这 ${results.length} 项，将仍然失效的快捷方式移到回收站。')) {
      return;
    }
    await controller.runIconOperation(() async {
      final result = await recoverIcons(
        action: 'recycle_missing',
        value: jsonEncode(results.map((item) => item.shortcutPath!).toList()),
        excluded: [],
      );
      await controller.finishIconOperation(result, '清理');
    });
  }

  Widget _action(YpmTheme theme, String title, VoidCallback action,
      {bool danger = false}) {
    final enabled = !controller.iconOperationBusy;
    final dangerColor =
        theme.dark ? const Color(0xFFFF8A85) : const Color(0xFFDC2626);
    final leadingColor = !enabled
        ? theme.muted
        : danger
            ? dangerColor
            : theme.muted;
    final labelColor = !enabled
        ? theme.muted
        : danger
            ? dangerColor
            : theme.ink;
    final icon = switch (title) {
      '保存当前图标' => ToolGlyphKind.save,
      '快照' => ToolGlyphKind.history,
      '备份空间' => ToolGlyphKind.hardDrive,
      '还原原始图标' => ToolGlyphKind.rotateCcw,
      '批量修改图标' => ToolGlyphKind.checklist,
      '检测失效项' => ToolGlyphKind.search,
      '清理已卸载应用残留' => ToolGlyphKind.trash,
      '刷新 Windows 图标' => ToolGlyphKind.sync,
      '应用快捷方式' => ToolGlyphKind.layoutGrid,
      '图标目录' => ToolGlyphKind.folderOpen,
      _ => ToolGlyphKind.shieldCheck,
    };
    return Semantics(
      button: true,
      enabled: enabled,
      child: Tap(
        leading:
            ToolGlyph(icon, size: 19, color: leadingColor, strokeWidth: 1.75),
        hoverBg: enabled ? theme.hover : null,
        onTap: enabled ? action : null,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Row(children: [
              Expanded(
                  child: Text(title, style: theme.rowTitle(color: labelColor))),
              ToolGlyph(ToolGlyphKind.chevronRight,
                  size: 16, color: theme.muted, strokeWidth: 1.75),
            ])),
      ),
    );
  }

  Widget _section(
    YpmTheme theme,
    String title,
    List<Widget> rows, {
    bool first = false,
  }) =>
      Padding(
        padding: EdgeInsets.only(top: first ? 0 : YpmTheme.sectionGap),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 10),
            child: Text(title, style: theme.sectionTitle()),
          ),
          _SettingsCard(
              theme: theme,
              compact: true,
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Container(
                        height: 1,
                        color: theme.hairline,
                        margin: const EdgeInsets.only(left: 53, right: 18)),
                  rows[i],
                ],
              ])),
        ]),
      );
}

class _SettingToggle extends StatelessWidget {
  const _SettingToggle({required this.label, required this.value, this.onTap});

  final String label;
  final bool value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return Tap(
      onTap: onTap,
      hoverBg: onTap == null ? null : theme.hover,
      leading: ToolGlyph(
          label == '棋盘格' ? ToolGlyphKind.grid : ToolGlyphKind.appWindow,
          size: 19,
          color: theme.muted,
          strokeWidth: 1.75),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Row(children: [
            Expanded(
                child: ExcludeSemantics(
                    child: Text(label, style: theme.rowTitle()))),
            const SizedBox(width: 12),
            FluidToggle(label: label, value: value, onTap: onTap),
          ])),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final YpmTheme theme;
  final Widget child;
  const _SettingsCard(
      {required this.theme, required this.child, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final shape = theme.groupedCardShape();
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: MaterialPanel(
        padding: compact ? null : YpmTheme.panelPadding,
        shape: shape,
        child: child,
      ),
    );
  }
}

class ThemeSettingsPage extends StatelessWidget {
  const ThemeSettingsPage({super.key, required this.controller});
  final AppController controller;
  static const _presetFonts = <(String label, String family)>[
    ('系统默认', ''),
    ('微软雅黑 UI', 'Microsoft YaHei UI'),
    ('微软雅黑', 'Microsoft YaHei'),
    ('等线', 'DengXian'),
    ('宋体', 'SimSun'),
    ('楷体', 'KaiTi'),
    ('仿宋', 'FangSong'),
    ('黑体', 'SimHei'),
    ('Segoe UI（仅英文）', 'Segoe UI'),
    ('Cascadia Code（仅英文）', 'Cascadia Code'),
  ];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final theme = controller.theme;
          final hasBg = controller.hasCustomBackground;
          final activeFontLabel = controller.customFontFilePath.isNotEmpty
              ? controller.customFontFilePath.split(RegExp(r'[\\/]')).last
              : controller.customFontFamily.isEmpty
                  ? '系统默认'
                  : controller.customFontFamily;
          final dynamicSeed =
              hasBg && controller.backgroundAdaptiveTint != null
                  ? controller.backgroundAdaptiveTint!
                  : theme.accentColor;
          return YpmThemeScope(
            theme: theme,
            child: ColoredBox(
              color: theme.ground,
              child: Stack(fit: StackFit.expand, children: [
                if (controller.shouldShowBackground('theme'))
                  IgnorePointer(
                    child: CustomBackground(
                      controller: controller,
                      pageId: 'theme',
                    ),
                  ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: YpmTheme.pageHeaderPadding.copyWith(bottom: 36),
                      children: [
                        Row(children: [
                          pageBackButton(theme, () => Navigator.pop(context)),
                          const SizedBox(width: 14),
                          Text(
                            '主题',
                            style: theme.pageTitle().copyWith(
                                  shadows: hasBg
                                      ? [
                                          Shadow(
                                            color: theme.ground
                                                .withValues(alpha: 0.55),
                                            blurRadius: 12,
                                          ),
                                        ]
                                      : null,
                                ),
                          ),
                        ]),
                        const SizedBox(height: YpmTheme.pageHeadingGap),
                        ThemeHeroPreview(
                          theme: theme,
                          rounded: controller.roundedRail,
                          liquidGlass: controller.liquidGlass,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.sunMoon,
                          '主题模式',
                          [
                            for (final mode in AppearanceMode.values)
                              _option(
                                theme,
                                mode.label,
                                controller.appearanceMode == mode,
                                () => controller.setAppearanceMode(mode),
                                preview: switch (mode) {
                                  AppearanceMode.system =>
                                    ThemePreviewKind.modeSystem,
                                  AppearanceMode.light =>
                                    ThemePreviewKind.modeLight,
                                  AppearanceMode.dark =>
                                    ThemePreviewKind.modeDark,
                                },
                              ),
                          ],
                          hasPreview: true,
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.monitor,
                          '纯黑模式',
                          [
                            _option(
                              theme,
                              '标准',
                              !controller.pureBlack,
                              () {
                                if (controller.pureBlack) {
                                  controller.togglePureBlack();
                                }
                              },
                              preview: ThemePreviewKind.pureBlackStandard,
                            ),
                            _option(
                              theme,
                              '纯黑',
                              controller.pureBlack,
                              () {
                                if (!controller.pureBlack) {
                                  controller.togglePureBlack();
                                }
                              },
                              preview: ThemePreviewKind.pureBlackTrue,
                            ),
                          ],
                          hasPreview: true,
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.palette,
                          '主题色彩',
                          [
                            _SettingsCard(
                              theme: theme,
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  _TriToneSwatchTile(
                                    label: '壁纸取色',
                                    triTone: accentTriToneFor(
                                      dynamicSeed,
                                      dark: theme.dark,
                                      style: controller.accentStyle,
                                    ),
                                    selected:
                                        controller.useDynamicWallpaperAccent,
                                    showEyedropperBadge: true,
                                    onTap: () {
                                      controller.selectDynamicWallpaperAccent();
                                      if (!controller.hasCustomBackground) {
                                        controller
                                            .showToast('请先在个性背景中选择壁纸');
                                      }
                                    },
                                  ),
                                  for (final accent in YpmTheme.curatedAccents)
                                    _TriToneSwatchTile(
                                      label: accent.label,
                                      triTone: accentTriToneForPreset(
                                        accent,
                                        dark: theme.dark,
                                        style: controller.accentStyle,
                                      ),
                                      selected: !controller
                                              .useDynamicWallpaperAccent &&
                                          controller.customAccentArgb == null &&
                                          controller.accent == accent,
                                      onTap: () => controller
                                          .selectPresetAccent(accent),
                                    ),
                                  for (final argb
                                      in controller.customAccentSwatches)
                                    Builder(builder: (context) {
                                      final opaqueArgb = argb | 0xFF000000;
                                      final color = Color(opaqueArgb);
                                      final hexLabel = formatHexRgb(color);
                                      return _TriToneSwatchTile(
                                        label: hexLabel,
                                        triTone: accentTriToneFor(
                                          color,
                                          dark: theme.dark,
                                          style: controller.accentStyle,
                                        ),
                                        selected: !controller
                                                .useDynamicWallpaperAccent &&
                                            controller.customAccentArgb ==
                                                opaqueArgb,
                                        onTap: () =>
                                            controller.selectCustomAccent(
                                          color,
                                          saveToSwatches: false,
                                        ),
                                        onSecondaryTap: () => controller
                                            .removeCustomAccentSwatch(argb),
                                      );
                                    }),
                                  _AddCustomAccentTile(
                                    onTap: () async {
                                      final picked =
                                          await showColorWheelPicker(
                                        context,
                                        initialColor: theme.accentColor,
                                      );
                                      if (picked != null) {
                                        controller.selectCustomAccent(
                                          picked,
                                          saveToSwatches: true,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                          bare: true,
                          hasBackground: hasBg,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              wrapGlassTooltip(
                                context,
                                theme,
                                '配色风格',
                                Semantics(
                                  label: '配色风格',
                                  button: true,
                                  child: Tap(
                                    radius: 99,
                                    keepContrast: true,
                                    normalBg: theme.accentColor,
                                    hoverBg: theme.accentColor
                                        .withValues(alpha: 0.88),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    onTap: () =>
                                        _pickAccentStyle(context, controller),
                                    child: Text(
                                      '${controller.accentStyle.label}主题',
                                      style: theme
                                          .buttonLabel(
                                            color: theme.accentInk,
                                            emphasized: true,
                                          )
                                          .copyWith(fontSize: 12.5),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              wrapGlassTooltip(
                                context,
                                theme,
                                '重置主题色彩',
                                Semantics(
                                  label: '重置主题色彩',
                                  button: true,
                                  child: Tap(
                                    radius: 99,
                                    normalBg: hasBg
                                        ? theme.surface.withValues(
                                            alpha: theme.dark ? 0.68 : 0.80)
                                        : theme.raised,
                                    hoverBg: theme.hover,
                                    onTap: controller.resetThemeAccent,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: theme.line,
                                          width: 1,
                                        ),
                                      ),
                                      child: SizedBox.square(
                                        dimension: 30,
                                        child: Center(
                                          child: ToolGlyph(
                                            ToolGlyphKind.rotateCcw,
                                            size: 14.5,
                                            color: theme.muted,
                                            strokeWidth: 1.8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.layers,
                          '底栏',
                          [
                            _option(
                              theme,
                              '悬浮',
                              controller.roundedRail,
                              () {
                                if (!controller.roundedRail) {
                                  controller.toggleRoundedRail();
                                }
                              },
                              preview: ThemePreviewKind.barFloating,
                            ),
                            _option(
                              theme,
                              '固定',
                              !controller.roundedRail,
                              () {
                                if (controller.roundedRail) {
                                  controller.toggleRoundedRail();
                                }
                              },
                              preview: ThemePreviewKind.barDocked,
                            ),
                          ],
                          hasPreview: true,
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.sparkles,
                          '选项卡动画',
                          [
                            _option(
                              theme,
                              '滑动',
                              !controller.fadeWorkspace,
                              () {
                                if (controller.fadeWorkspace) {
                                  controller.toggleFadeWorkspace();
                                }
                              },
                              preview: ThemePreviewKind.animSlide,
                            ),
                            _option(
                              theme,
                              '淡入',
                              controller.fadeWorkspace,
                              () {
                                if (!controller.fadeWorkspace) {
                                  controller.toggleFadeWorkspace();
                                }
                              },
                              preview: ThemePreviewKind.animFade,
                            ),
                          ],
                          hasPreview: true,
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.droplet,
                          '液态玻璃',
                          [
                            for (final level in LiquidGlassLevel.values)
                              _option(
                                theme,
                                level.label,
                                controller.liquidGlass == level,
                                () => controller.setLiquidGlass(level),
                                preview: switch (level) {
                                  LiquidGlassLevel.none =>
                                    ThemePreviewKind.glassNone,
                                  LiquidGlassLevel.standard =>
                                    ThemePreviewKind.glassStandard,
                                  LiquidGlassLevel.ultra =>
                                    ThemePreviewKind.glassUltra,
                                },
                              ),
                          ],
                          hasPreview: true,
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.grip,
                          '侧边栏',
                          [
                            Tap(
                              onTap: controller.toggleSidebarBlur,
                              hoverBg: theme.hover,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 54),
                                child: Row(children: [
                                  Expanded(
                                    child: ExcludeSemantics(
                                      child: Text('背景模糊',
                                          style: theme.rowTitle()),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  FluidToggle(
                                    label: '背景模糊',
                                    value: controller.sidebarBlur,
                                    onTap: controller.toggleSidebarBlur,
                                  ),
                                ]),
                              ),
                            ),
                          ],
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.type,
                          '字体',
                          [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '当前：$activeFontLabel',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.rowTitle(),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  iconAction(theme, '选择字体…', () async {
                                    final choice = await iconDialog<String>(
                                        context,
                                        '选择字体',
                                        (route, theme) => Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: [
                                                  for (final (label, family)
                                                      in _presetFonts)
                                                    Builder(builder: (_) {
                                                      final isSelected =
                                                          controller
                                                                  .customFontFilePath
                                                                  .isEmpty &&
                                                              YpmTheme
                                                                  .areSameFontFamily(
                                                                controller
                                                                    .customFontFamily,
                                                                family,
                                                              );
                                                      return iconAction(
                                                        theme,
                                                        label,
                                                        () => Navigator.pop(
                                                            route, family),
                                                        primary: isSelected,
                                                        labelStyle:
                                                            theme.textForFont(
                                                          family.isEmpty
                                                              ? null
                                                              : family,
                                                          size: 12.5,
                                                          weight: isSelected
                                                              ? FontWeight.w600
                                                              : FontWeight.w500,
                                                          color: isSelected
                                                              ? theme.accentInk
                                                              : theme.ink,
                                                          height: 1.2,
                                                        ),
                                                      );
                                                    }),
                                                  iconAction(
                                                      theme,
                                                      '选择系统字体…',
                                                      () => Navigator.pop(
                                                          route, 'system')),
                                                  iconAction(
                                                      theme,
                                                      '导入字体文件…',
                                                      () => Navigator.pop(
                                                          route, 'file')),
                                                  iconAction(
                                                      theme,
                                                      '取消',
                                                      () =>
                                                          Navigator.pop(route)),
                                                ]));
                                    if (!context.mounted || choice == null) {
                                      return;
                                    }
                                    if (choice == 'system') {
                                      await showSystemFontPicker(
                                          context, controller);
                                    } else if (choice == 'file') {
                                      await pickCustomFontFile(controller);
                                    } else if (choice.isEmpty) {
                                      controller.resetFont();
                                    } else {
                                      controller.setFontFamily(choice);
                                    }
                                  }),
                                ],
                              ),
                            ),
                          ],
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.textScale,
                          '文字缩放',
                          [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(18, 14, 18, 12),
                              child: Column(children: [
                                Row(
                                  children: [
                                    for (final (follow, label) in [
                                      (true, '跟随系统'),
                                      (false, '自定义')
                                    ]) ...[
                                      if (!follow) const SizedBox(width: 8),
                                      Expanded(
                                          child: Semantics(
                                        selected:
                                            controller.followSystemTextScale ==
                                                follow,
                                        button: true,
                                        child: Tap(
                                          radius: 99,
                                          scaleOnInteraction: false,
                                          normalBg: controller
                                                      .followSystemTextScale ==
                                                  follow
                                              ? theme.accentColor
                                              : theme.raised,
                                          onTap: () => controller
                                              .setFollowSystemTextScale(follow),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                            child: Text(label,
                                                textAlign: TextAlign.center,
                                                style: theme.buttonLabel(
                                                    emphasized: controller
                                                            .followSystemTextScale ==
                                                        follow,
                                                    color: controller
                                                                .followSystemTextScale ==
                                                            follow
                                                        ? theme.accentInk
                                                        : theme.ink)),
                                          ),
                                        ),
                                      )),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(children: [
                                  Expanded(
                                    child: Text('应用内文字大小',
                                        style: theme.body(color: theme.muted)),
                                  ),
                                  Text(
                                      '${(controller.effectiveTextScale * 100).round()}%',
                                      style:
                                          theme.body(weight: FontWeight.w600)),
                                ]),
                                const SizedBox(height: 6),
                                Row(children: [
                                  Text('A', style: theme.caption()),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: IgnorePointer(
                                    ignoring: controller.followSystemTextScale,
                                    child: ExcludeSemantics(
                                      excluding:
                                          controller.followSystemTextScale,
                                      child: Opacity(
                                        opacity:
                                            controller.followSystemTextScale
                                                ? .55
                                                : 1,
                                        child: YpmSlider(
                                          value: controller.effectiveTextScale,
                                          min: .9,
                                          max: 1.2,
                                          detents: const [
                                            .9,
                                            .95,
                                            1,
                                            1.05,
                                            1.1,
                                            1.15,
                                            1.2
                                          ],
                                          onChanged:
                                              controller.setThemeTextScale,
                                        ),
                                      ),
                                    ),
                                  )),
                                  const SizedBox(width: 10),
                                  Text('A',
                                      style: theme.dialogTitle()
                                          .copyWith(color: theme.muted)),
                                ]),
                              ]),
                            ),
                          ],
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.image,
                          '背景',
                          [
                            _option(
                              theme,
                              '个性背景',
                              null,
                              () => editCustomBackground(context, controller),
                              subtitle: controller.hasCustomBackground
                                  ? '${controller.backgroundEffect.label} · 卡片 ${(controller.backgroundPanelOpacity * 100).round()}%'
                                  : '自定义壁纸、模糊与遮罩',
                            ),
                          ],
                          hasBackground: hasBg,
                        ),
                        _group(
                          theme,
                          ToolGlyphKind.fileText,
                          '主题文件',
                          [
                            _option(
                                theme,
                                '导入主题',
                                null,
                                controller.iconOperationBusy
                                    ? null
                                    : () => manageTheme(context, controller,
                                        export: false)),
                            _option(
                                theme,
                                '导出主题',
                                null,
                                controller.iconOperationBusy
                                    ? null
                                    : () => manageTheme(context, controller,
                                        export: true)),
                          ],
                          hasBackground: hasBg,
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
      );

  Future<void> _pickAccentStyle(
      BuildContext context, AppController controller) async {
    final chosen = await iconDialog<AccentStyle>(
      context,
      '配色风格',
      (route, theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final style in AccentStyle.values)
            Tap(
              radius: YpmTheme.controlRadius,
              normalBg: controller.accentStyle == style ? theme.accentSoft : null,
              hoverBg: theme.hover,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => Navigator.pop(route, style),
              child: Row(children: [
                Expanded(
                  child: Text(
                    style.label,
                    style: theme.rowTitle(
                      color: controller.accentStyle == style
                          ? theme.accentColor
                          : theme.ink,
                    ),
                  ),
                ),
                if (controller.accentStyle == style)
                  ToolGlyph(ToolGlyphKind.check,
                      size: 18, color: theme.accentColor),
              ]),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: iconAction(theme, '关闭', () => Navigator.pop(route)),
          ),
        ],
      ),
      dismissWithBackMouse: true,
    );
    if (chosen != null) controller.setAccentStyle(chosen);
  }

  Widget _group(
    YpmTheme theme,
    ToolGlyphKind icon,
    String title,
    List<Widget> rows, {
    bool bare = false,
    bool hasPreview = false,
    bool hasBackground = false,
    Widget? trailing,
  }) {
    final headerLabel = hasBackground
        ? DecoratedBox(
            decoration: ShapeDecoration(
              color: theme.surface.withValues(alpha: theme.dark ? 0.68 : 0.80),
              shape: StadiumBorder(side: BorderSide(color: theme.line)),
            ),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ToolGlyph(icon,
                      size: 16, color: theme.muted, strokeWidth: 1.75),
                  const SizedBox(width: 7),
                  Text(title, style: theme.sectionTitle()),
                ],
              ),
            ),
          )
        : Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ToolGlyph(icon,
                    size: 19, color: theme.muted, strokeWidth: 1.75),
                const SizedBox(width: 10),
                Text(title, style: theme.sectionTitle()),
              ],
            ),
          );

    return Padding(
      padding: const EdgeInsets.only(top: YpmTheme.sectionGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              headerLabel,
              const Spacer(),
              if (trailing != null) trailing,
            ],
          ),
        ),
        if (bare)
          ...rows
        else
          _SettingsCard(
            theme: theme,
            compact: true,
            child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Container(
                    height: 1,
                    color: theme.hairline,
                    margin: hasPreview
                        ? const EdgeInsets.only(left: 84, right: 18)
                        : const EdgeInsets.symmetric(horizontal: 18),
                  ),
                rows[i],
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _option(
    YpmTheme theme,
    String label,
    bool? selected,
    VoidCallback? onTap, {
    ThemePreviewKind? preview,
    String? subtitle,
  }) =>
      Semantics(
        selected: selected,
        button: true,
        child: Tap(
          radius: YpmTheme.controlRadius,
          hoverBg: theme.hover,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(children: [
              if (preview != null) ...[
                ThemeOptionPreview(kind: preview, theme: theme),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: subtitle == null
                    ? Text(label, style: theme.rowTitle())
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label, style: theme.rowTitle()),
                          const SizedBox(height: 2),
                          Text(subtitle, style: theme.caption()),
                        ],
                      ),
              ),
              SizedBox(
                  width: 22,
                  height: 22,
                  child: Center(
                    child: selected == null
                        ? ToolGlyph(ToolGlyphKind.chevronRight,
                            size: 16, color: theme.muted, strokeWidth: 1.75)
                        : selected
                            ? ToolGlyph(ToolGlyphKind.check,
                                size: 19, color: theme.accentColor)
                            : null,
                  )),
            ]),
          ),
        ),
      );
}

class _TriToneSwatchTile extends StatefulWidget {
  const _TriToneSwatchTile({
    required this.label,
    required this.triTone,
    required this.selected,
    required this.onTap,
    this.onSecondaryTap,
    this.showEyedropperBadge = false,
  });

  final String label;
  final AccentTriTone triTone;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onSecondaryTap;
  final bool showEyedropperBadge;

  @override
  State<_TriToneSwatchTile> createState() => _TriToneSwatchTileState();
}

class _TriToneSwatchTileState extends State<_TriToneSwatchTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
        MediaQuery.disableAnimationsOf(context);
    final tileBg = widget.selected
        ? theme.accentSoft
        : _hovered
            ? theme.hover
            : theme.raised.withValues(alpha: theme.dark ? 0.68 : 0.86);

    final tile = Semantics(
      label: widget.label,
      selected: widget.selected,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          onSecondaryTap: widget.onSecondaryTap,
          child: AnimatedScale(
            scale: _pressed ? 0.94 : 1.0,
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: tileBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: widget.selected
                      ? theme.accentColor
                      : _hovered
                          ? theme.lineStrong
                          : theme.hairline,
                  width: widget.selected ? 1.8 : 1.0,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.square(
                    dimension: 38,
                    child: CustomPaint(
                      painter: _TriToneWheelPainter(
                        triTone: widget.triTone,
                        dark: theme.dark,
                      ),
                    ),
                  ),
                  if (widget.selected)
                    Container(
                      width: 21,
                      height: 21,
                      decoration: BoxDecoration(
                        color: theme.accentColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.surface,
                          width: 1.8,
                        ),
                      ),
                      child: Center(
                        child: ToolGlyph(
                          ToolGlyphKind.check,
                          size: 12,
                          color: theme.accentInk,
                          strokeWidth: 2.3,
                        ),
                      ),
                    ),
                  if (widget.showEyedropperBadge)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: theme.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: widget.selected
                                ? theme.accentColor
                                : theme.lineStrong,
                            width: 1,
                          ),
                        ),
                        child: Center(
                          child: SizedBox.square(
                            dimension: 11,
                            child: CustomPaint(
                              painter: _EyedropperPainter(
                                color: widget.selected
                                    ? theme.accentColor
                                    : theme.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return wrapGlassTooltip(context, theme, widget.label, tile);
  }
}

class _AddCustomAccentTile extends StatefulWidget {
  const _AddCustomAccentTile({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_AddCustomAccentTile> createState() => _AddCustomAccentTileState();
}

class _AddCustomAccentTileState extends State<_AddCustomAccentTile> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
        MediaQuery.disableAnimationsOf(context);
    final tileBg = _hovered
        ? theme.hover
        : theme.raised.withValues(alpha: theme.dark ? 0.68 : 0.86);

    final tile = Semantics(
      label: '添加自定义颜色',
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.94 : 1.0,
            duration: reducedMotion
                ? Duration.zero
                : const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: tileBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hovered ? theme.accentColor : theme.hairline,
                  width: 1.0,
                ),
              ),
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: theme.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: ToolGlyph(
                      ToolGlyphKind.plus,
                      size: 18,
                      color: theme.accentColor,
                      strokeWidth: 2.0,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return wrapGlassTooltip(context, theme, '自定义颜色', tile);
  }
}

class _TriToneWheelPainter extends CustomPainter {
  const _TriToneWheelPainter({
    required this.triTone,
    required this.dark,
  });

  final AccentTriTone triTone;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = math.min(size.width, size.height) / 2;
    final circleRect = Rect.fromCircle(center: center, radius: radius);

    // Left semicircle: primary.
    canvas.drawArc(
      circleRect,
      math.pi / 2,
      math.pi,
      true,
      Paint()
        ..color = triTone.primary
        ..isAntiAlias = true,
    );

    // Top-right quadrant: secondary.
    canvas.drawArc(
      circleRect,
      -math.pi / 2,
      math.pi / 2,
      true,
      Paint()
        ..color = triTone.secondary
        ..isAntiAlias = true,
    );

    // Bottom-right quadrant: tertiary.
    canvas.drawArc(
      circleRect,
      0,
      math.pi / 2,
      true,
      Paint()
        ..color = triTone.tertiary
        ..isAntiAlias = true,
    );

    // Subtle crisp outer ring so light/monochrome tones stay well-defined.
    canvas.drawCircle(
      center,
      radius - 0.4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Color(dark ? 0x2AFFFFFF : 0x1E000000)
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_TriToneWheelPainter oldDelegate) =>
      oldDelegate.triTone != triTone || oldDelegate.dark != dark;
}

class _EyedropperPainter extends CustomPainter {
  const _EyedropperPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // Angled dropper tube + tip (bottom-left to top-right).
    final body = Path()
      ..moveTo(w * 0.14, h * 0.86)
      ..lineTo(w * 0.28, h * 0.56)
      ..lineTo(w * 0.62, h * 0.22)
      ..lineTo(w * 0.78, h * 0.38)
      ..lineTo(w * 0.44, h * 0.72)
      ..close();
    canvas.drawPath(body, stroke);

    // Collar + bulb at top-right.
    canvas.drawLine(
      Offset(w * 0.54, h * 0.14),
      Offset(w * 0.86, h * 0.46),
      stroke,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w * 0.76, h * 0.24), radius: w * 0.14),
      -math.pi * 0.75,
      math.pi,
      false,
      stroke,
    );
  }

  @override
  bool shouldRepaint(_EyedropperPainter oldDelegate) =>
      oldDelegate.color != color;
}

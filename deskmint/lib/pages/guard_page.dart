import '../widgets/bottom_navigation_inset.dart';
import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';
import '../theme/ypm_theme.dart';
import '../widgets/fluid_controls.dart';
import '../widgets/material_panel.dart';
import '../widgets/icon_dialogs.dart';
import '../widgets/tool_glyph.dart';

String formatGuardTimestamp(int unixSeconds) {
  final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
}

String defaultDesktopLayoutName([DateTime? now]) {
  final dt = (now ?? DateTime.now()).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '桌面布局 ${two(dt.month)}-${two(dt.day)} '
      '${two(dt.hour)}:${two(dt.minute)}';
}

class GuardPage extends StatefulWidget {
  final AppController controller;
  final Future<OverlayStatus> Function()? loadOverlayStatus;
  final Future<GuardHistoryDto> Function()? loadGuardHistory;
  final Future<void> Function()? clearGuardHistoryAction;
  final Future<void> Function()? runManualGuardAction;
  final Future<List<DesktopLayoutSummary>> Function()? loadDesktopLayouts;
  final Future<DesktopLayoutSummary> Function(String name)?
      captureDesktopLayoutAction;
  final Future<DesktopLayoutRestoreReport> Function(String presetId)?
      restoreDesktopLayoutAction;
  final Future<void> Function(String presetId)? deleteDesktopLayoutAction;

  const GuardPage({
    super.key,
    required this.controller,
    this.loadOverlayStatus,
    this.loadGuardHistory,
    this.clearGuardHistoryAction,
    this.runManualGuardAction,
    this.loadDesktopLayouts,
    this.captureDesktopLayoutAction,
    this.restoreDesktopLayoutAction,
    this.deleteDesktopLayoutAction,
  });

  @override
  State<GuardPage> createState() => _GuardPageState();
}

class _GuardPageState extends State<GuardPage> {
  AppController get controller => widget.controller;
  late Future<OverlayStatus> _overlays = _readOverlays();
  late Future<GuardHistoryDto> _guardHistory = _readGuardHistory();
  late Future<List<DesktopLayoutSummary>> _desktopLayouts =
      _readDesktopLayouts();
  late int _lastGuardHistoryRevision = controller.guardHistoryRevision;
  late bool _lastGuardRunning = controller.guardRunning;
  late bool _lastBusy = controller.iconOperationBusy;

  @override
  void initState() {
    super.initState();
    controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant GuardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastGuardHistoryRevision = controller.guardHistoryRevision;
      _lastGuardRunning = controller.guardRunning;
      _lastBusy = controller.iconOperationBusy;
      controller.addListener(_onControllerChanged);
      _guardHistory = _readGuardHistory();
      _desktopLayouts = _readDesktopLayouts();
      _overlays = _readOverlays();
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final revChanged =
        controller.guardHistoryRevision != _lastGuardHistoryRevision;
    final stateChanged = controller.guardRunning != _lastGuardRunning ||
        controller.iconOperationBusy != _lastBusy;
    if (!revChanged && !stateChanged) return;
    setState(() {
      if (revChanged) {
        _lastGuardHistoryRevision = controller.guardHistoryRevision;
        _guardHistory = _readGuardHistory();
      }
      _lastGuardRunning = controller.guardRunning;
      _lastBusy = controller.iconOperationBusy;
    });
  }

  Future<OverlayStatus> _readOverlays() async {
    final loader = widget.loadOverlayStatus;
    if (loader != null) return loader();
    await ShortcutLibrary.initialize();
    return readOverlayStatus();
  }

  Future<GuardHistoryDto> _readGuardHistory() async {
    final loader = widget.loadGuardHistory;
    if (loader != null) return loader();
    await ShortcutLibrary.initialize();
    return readGuardHistory();
  }

  Future<List<DesktopLayoutSummary>> _readDesktopLayouts() async {
    final loader = widget.loadDesktopLayouts;
    if (loader != null) return loader();
    await ShortcutLibrary.initialize();
    return listDesktopLayouts();
  }

  Future<void> _runManualGuard() async {
    final runner = widget.runManualGuardAction;
    if (runner != null) {
      await runner();
      if (mounted) {
        setState(() {
          _guardHistory = _readGuardHistory();
        });
      }
      return;
    }
    await controller.runUpgradeGuard(manual: true);
  }

  Future<void> _clearGuardHistory() => controller.runIconOperation(() async {
        final action = widget.clearGuardHistoryAction;
        if (action != null) {
          await action();
        } else {
          await ShortcutLibrary.initialize();
          await clearGuardHistory();
        }
        controller.notifyGuardHistoryChanged();
        if (mounted) {
          setState(() {
            _guardHistory = _readGuardHistory();
          });
        }
        controller.showToast('已清空巡检记录');
      });

  Future<void> _saveCurrentDesktopLayout() async {
    final name = await iconDialog<String>(
      context,
      '保存桌面布局',
      (route, theme) => _LayoutNameDialogBody(
        route: route,
        theme: theme,
        initialName: defaultDesktopLayoutName(),
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    await controller.runIconOperation(() async {
      final capture = widget.captureDesktopLayoutAction;
      final DesktopLayoutSummary summary;
      if (capture != null) {
        summary = await capture(name);
      } else {
        await ShortcutLibrary.initialize();
        summary = await captureDesktopLayoutPreset(name: name);
      }
      if (mounted) {
        setState(() {
          _desktopLayouts = _readDesktopLayouts();
        });
      }
      controller.showToast('已保存布局「${summary.name}」（${summary.itemCount} 个图标）');
    });
  }

  Future<void> _restoreDesktopLayout(DesktopLayoutSummary preset) =>
      controller.runIconOperation(() async {
        final restore = widget.restoreDesktopLayoutAction;
        final DesktopLayoutRestoreReport report;
        if (restore != null) {
          report = await restore(preset.id);
        } else {
          await ShortcutLibrary.initialize();
          report = await restoreDesktopLayoutPreset(presetId: preset.id);
        }
        if (report.autoArrangeEnabled) {
          const warning =
              '检测到 Windows 开启了「自动排列图标」，系统会阻止图标移动到保存的位置。'
              '请在桌面空白处右键 → 查看 → 取消勾选「自动排列图标」后再试。';
          if (mounted) {
            await iconDialog<void>(
              context,
              '无法恢复桌面图标位置',
              (route, theme) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(warning, style: theme.body()),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerRight,
                    child: iconAction(
                      theme,
                      '知道了',
                      () => Navigator.pop(route),
                      primary: true,
                    ),
                  ),
                ],
              ),
            );
          } else {
            controller.showToast(warning);
          }
          return;
        }
        controller.showToast(
          '已恢复 ${report.restored}/${report.total} 个桌面图标位置',
        );
      });

  Future<void> _deleteDesktopLayout(DesktopLayoutSummary preset) async {
    final confirmed = await confirmIcons(
      context,
      '删除桌面布局',
      '确定删除布局快照「${preset.name}」吗？删除后无法恢复。',
    );
    if (!confirmed || !mounted) return;
    await controller.runIconOperation(() async {
      final remove = widget.deleteDesktopLayoutAction;
      if (remove != null) {
        await remove(preset.id);
      } else {
        await ShortcutLibrary.initialize();
        await deleteDesktopLayoutPreset(presetId: preset.id);
      }
      if (mounted) {
        setState(() {
          _desktopLayouts = _readDesktopLayouts();
        });
      }
      controller.showToast('已删除布局「${preset.name}」');
    });
  }

  Future<void> _toggleOverlay(bool arrow, bool hidden) =>
      controller.runIconOperation(() async {
        await setOverlayHidden(arrow: arrow, hidden: hidden);
        if (!mounted) return;
        setState(() {
          _overlays = _readOverlays();
        });
        controller
            .showToast(hidden ? '已保存隐藏设置，若未刷新，请重新登录' : '已恢复原角标配置，若未刷新，请重新登录');
      });

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return ListView(
      padding: YpmTheme.pageHeaderPadding
          .copyWith(bottom: 36 + BottomNavigationInset.of(context)),
      children: [
        Text('守护', style: theme.pageTitle()),
        const SizedBox(height: YpmTheme.pageHeadingGap),
        _section(
          theme,
          '权限与巡检',
          [
            _row(
              theme,
              '启动时自动获取管理员权限',
              icon: ToolGlyphKind.shieldCheck,
              subtitle: controller.isAdmin
                  ? '当前已处于管理员模式，可修改系统与公共桌面快捷方式'
                  : '启动时自动请求 UAC 提权，避免替换部分桌面图标时权限不足',
              control: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.end,
                children: [
                  if (!controller.isAdmin)
                    iconAction(
                      theme,
                      '立即提权',
                      controller.iconOperationBusy
                          ? null
                          : controller.restartElevated,
                    ),
                  _switchPill(
                    theme,
                    active: controller.autoElevateOnStartup,
                    label: '启动时自动提权',
                    onTap: controller.toggleAutoElevate,
                  ),
                ],
              ),
            ),
            _row(
              theme,
              '登录时静默启动',
              icon: ToolGlyphKind.power,
              subtitle: '开机自动后台驻留托盘',
              control: _switchPill(
                theme,
                active: controller.launchAtStartup,
                label: '登录时静默启动',
                onTap: controller.iconOperationBusy
                    ? null
                    : controller.toggleLaunchAtStartup,
              ),
            ),
            _row(
              theme,
              '自动恢复被覆盖的自定义图标',
              icon: ToolGlyphKind.history,
              subtitle: '每 2 分钟巡检被系统重置为默认的自定义图标并自动补回',
              control: _switchPill(
                theme,
                active: controller.autoRestoreOnUpgrade,
                label: '自动恢复被覆盖的自定义图标',
                onTap: controller.toggleUpgradeGuard,
              ),
            ),
            _row(
              theme,
              '自动清理失效快捷方式',
              icon: ToolGlyphKind.trash,
              subtitle: '刷新时自动将目标已不存在的快捷方式移入回收站',
              control: _switchPill(
                theme,
                active: controller.autoCleanBrokenShortcuts,
                label: '自动清理失效快捷方式',
                onTap: controller.iconOperationBusy
                    ? null
                    : controller.toggleAutoCleanBroken,
              ),
            ),
            _row(
              theme,
              '应用后刷新 Windows 图标',
              icon: ToolGlyphKind.sync,
              subtitle: '写入快捷方式后自动触发系统图标缓存刷新',
              control: Text('自动', style: theme.caption()),
              last: true,
            ),
          ],
        ),
        const SizedBox(height: YpmTheme.sectionGap),
        FutureBuilder<GuardHistoryDto>(
          future: _guardHistory,
          builder: (context, snapshot) => _buildGuardLogSection(theme, snapshot),
        ),
        const SizedBox(height: YpmTheme.sectionGap),
        FutureBuilder<List<DesktopLayoutSummary>>(
          future: _desktopLayouts,
          builder: (context, snapshot) =>
              _buildDesktopLayoutSection(theme, snapshot),
        ),
        const SizedBox(height: YpmTheme.sectionGap),
        FutureBuilder<OverlayStatus>(
          future: _overlays,
          builder: (context, snapshot) => _section(
            theme,
            '桌面角标',
            [
              for (final arrow in [true, false])
                _row(
                  theme,
                  arrow ? '隐藏快捷方式小箭头' : '隐藏管理员盾牌',
                  icon: arrow
                      ? ToolGlyphKind.cornerUpRight
                      : ToolGlyphKind.shield,
                  subtitle:
                      arrow ? '修改 Windows 快捷方式的系统角标' : '仅隐藏角标，管理员确认仍然有效',
                  control: _overlaySwitch(theme, snapshot, arrow),
                  last: !arrow,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGuardLogSection(
    YpmTheme theme,
    AsyncSnapshot<GuardHistoryDto> snapshot,
  ) {
    final history = snapshot.data;
    final loading =
        history == null && snapshot.connectionState != ConnectionState.done;
    final busy = controller.iconOperationBusy || controller.guardRunning;
    final hasHistory = history != null &&
        (history.entries.isNotEmpty || history.lastCheckedAt != null);

    final String lastCheckedLabel;
    if (loading) {
      lastCheckedLabel = '上次巡检：读取中…';
    } else if (history == null && snapshot.hasError) {
      lastCheckedLabel = '上次巡检：读取失败';
    } else if (history?.lastCheckedAt == null) {
      lastCheckedLabel = '上次巡检：尚未巡检';
    } else {
      lastCheckedLabel =
          '上次巡检：${formatGuardTimestamp(history!.lastCheckedAt!.toInt())}';
    }

    final String summarySubtitle;
    if (history != null && history.lastCheckedAt != null) {
      summarySubtitle =
          '最近检查 ${history.lastCheckedCount} 个受保护图标 · 共 ${history.entries.length} 条记录';
    } else if (history != null) {
      summarySubtitle = '当前记录受保护图标 ${history.lastCheckedCount} 项';
    } else {
      summarySubtitle = '自动与手动巡检结果会持久化记录在此';
    }

    final Widget body;
    if (loading) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text('正在读取巡检记录…', style: theme.caption(color: theme.faint)),
      );
    } else if (history == null && snapshot.hasError) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text('无法读取巡检日志', style: theme.caption(color: theme.faint)),
      );
    } else if (history == null || history.entries.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text(
          '开启自动恢复或点击「立即巡检」后，巡检结果会记录在这里',
          style: theme.caption(color: theme.faint),
        ),
      );
    } else {
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          itemCount: history.entries.length,
          separatorBuilder: (_, __) => Container(
            height: 1,
            color: theme.hairline,
            margin: const EdgeInsets.symmetric(vertical: 10),
          ),
          itemBuilder: (context, index) =>
              _buildGuardLogEntry(theme, history.entries[index]),
        ),
      );
    }

    return _section(theme, '巡检日志', [
      _responsiveActionRow(
        theme,
        title: lastCheckedLabel,
        subtitle: summarySubtitle,
        icon: ToolGlyphKind.fileText,
        actions: Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.end,
          children: [
            iconAction(
              theme,
              controller.guardRunning ? '巡检中…' : '立即巡检',
              busy ? null : _runManualGuard,
            ),
            iconAction(
              theme,
              '清空记录',
              (busy || !hasHistory) ? null : _clearGuardHistory,
            ),
          ],
        ),
      ),
      Container(
        height: 1,
        color: theme.hairline,
        margin: const EdgeInsets.symmetric(horizontal: 18),
      ),
      body,
    ]);
  }

  Widget _buildGuardLogEntry(YpmTheme theme, GuardLogEntryDto entry) {
    final dangerInk =
        theme.dark ? const Color(0xFFFF8A98) : const Color(0xFFDC2626);
    final isQuiet = entry.restored == 0 && entry.failed == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatGuardTimestamp(entry.timestamp.toInt()),
              style: theme.caption(color: theme.muted),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: entry.manual ? theme.accentSoft : theme.raised,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                entry.manual ? '手动' : '自动',
                style: theme.caption(
                  color: entry.manual ? theme.accentColor : theme.muted,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            if (isQuiet)
              Text(
                entry.checked > 0 ? '全部正常 · 检查 ${entry.checked} 项' : '全部正常',
                style: theme.caption(color: theme.faint),
              )
            else ...[
              if (entry.restored > 0)
                Text(
                  '补回 ${entry.restored}',
                  style: theme.caption(
                    color: theme.accentColor,
                    weight: FontWeight.w600,
                  ),
                ),
              if (entry.failed > 0)
                Text(
                  '失败 ${entry.failed}',
                  style: theme.caption(
                    color: dangerInk,
                    weight: FontWeight.w600,
                  ),
                ),
              if (entry.checked > 0)
                Text(
                  '检查 ${entry.checked} 项',
                  style: theme.caption(color: theme.faint),
                ),
            ],
          ],
        ),
        if (entry.details.isNotEmpty) ...[
          const SizedBox(height: 5),
          for (final detail in entry.details)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '· $detail',
                style: theme.caption(color: theme.faint),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildDesktopLayoutSection(
    YpmTheme theme,
    AsyncSnapshot<List<DesktopLayoutSummary>> snapshot,
  ) {
    final layouts = snapshot.data;
    final loading =
        layouts == null && snapshot.connectionState != ConnectionState.done;

    final Widget listBody;
    if (loading) {
      listBody = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text('正在读取桌面布局快照…', style: theme.caption(color: theme.faint)),
      );
    } else if (layouts == null && snapshot.hasError) {
      listBody = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text('无法读取桌面布局快照', style: theme.caption(color: theme.faint)),
      );
    } else if (layouts == null || layouts.isEmpty) {
      listBody = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Text(
          '暂未保存桌面布局快照，点击「保存当前布局」后可随时一键复原',
          style: theme.caption(color: theme.faint),
        ),
      );
    } else if (layouts.length > 4) {
      listBody = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: layouts.length,
          separatorBuilder: (_, __) => Container(
            height: 1,
            color: theme.hairline,
            margin: const EdgeInsets.symmetric(horizontal: 18),
          ),
          itemBuilder: (context, index) =>
              _buildDesktopLayoutRow(theme, layouts[index]),
        ),
      );
    } else {
      listBody = Column(
        children: [
          for (var i = 0; i < layouts.length; i++) ...[
            _buildDesktopLayoutRow(theme, layouts[i]),
            if (i + 1 < layouts.length)
              Container(
                height: 1,
                color: theme.hairline,
                margin: const EdgeInsets.symmetric(horizontal: 18),
              ),
          ],
        ],
      );
    }

    return _section(theme, '桌面图标布局', [
      _responsiveActionRow(
        theme,
        title: '保存桌面图标位置快照',
        subtitle: '保存当前桌面图标位置，外接屏插拔或游戏改分辨率打乱后一键复原',
        icon: ToolGlyphKind.layoutGrid,
        actions: iconAction(
          theme,
          '保存当前布局',
          controller.iconOperationBusy ? null : _saveCurrentDesktopLayout,
        ),
      ),
      Container(
        height: 1,
        color: theme.hairline,
        margin: const EdgeInsets.symmetric(horizontal: 18),
      ),
      listBody,
    ]);
  }

  Widget _buildDesktopLayoutRow(YpmTheme theme, DesktopLayoutSummary preset) {
    final busy = controller.iconOperationBusy;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 360;
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preset.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.rowTitle(),
              ),
              const SizedBox(height: 3),
              Text(
                '${preset.resolution} · ${preset.itemCount} 个图标 · ${preset.savedAt}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.caption(color: theme.faint),
              ),
            ],
          );
          final actions = Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.end,
            children: [
              iconAction(
                theme,
                '恢复',
                busy ? null : () => _restoreDesktopLayout(preset),
              ),
              iconAction(
                theme,
                '删除',
                busy ? null : () => _deleteDesktopLayout(preset),
                danger: true,
              ),
            ],
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 12),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _responsiveActionRow(
    YpmTheme theme, {
    required String title,
    required String subtitle,
    required ToolGlyphKind icon,
    required Widget actions,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked = constraints.maxWidth < 430;
          final header = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: ToolGlyph(
                  icon,
                  size: 19,
                  color: theme.muted,
                  strokeWidth: 1.75,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.rowTitle()),
                    const SizedBox(height: 3),
                    Text(subtitle, style: theme.caption(color: theme.faint)),
                  ],
                ),
              ),
            ],
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: header),
              const SizedBox(width: 12),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _section(
    YpmTheme theme,
    String title,
    List<Widget> rows,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 10),
            child: Text(title, style: theme.sectionTitle()),
          ),
          MaterialPanel(
            shape: theme.groupedCardShape(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
        ],
      );

  Widget _overlaySwitch(
      YpmTheme theme, AsyncSnapshot<OverlayStatus> snapshot, bool arrow) {
    final status = snapshot.data;
    if (status == null) {
      return Text(snapshot.hasError ? '读取失败' : '读取中…', style: theme.caption());
    }
    final hidden = arrow ? status.arrow : status.shield;
    final external = arrow ? status.externalArrow : status.externalShield;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (external) ...[
          Text('外部设置', style: theme.caption()),
          const SizedBox(width: 8),
        ],
        FluidToggle(
          value: hidden,
          label: arrow ? '隐藏快捷方式小箭头' : '隐藏管理员盾牌',
          onTap: controller.iconOperationBusy
              ? null
              : () async {
                  if (external &&
                      !await confirmIcons(
                        context,
                        '由 DeskMint 接管角标',
                        'DeskMint 会保存当前外部配置。关闭此开关时，会还原这份配置。',
                      )) {
                    return;
                  }
                  if (mounted) await _toggleOverlay(arrow, !hidden);
                },
        ),
      ],
    );
  }

  Widget _switchPill(
    YpmTheme theme, {
    required bool active,
    required String label,
    VoidCallback? onTap,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onTap == null) ...[
          Text(label, style: theme.caption()),
          const SizedBox(width: 8),
        ],
        FluidToggle(value: active, label: label, onTap: onTap),
      ],
    );
  }

  Widget _row(
    YpmTheme theme,
    String title, {
    required ToolGlyphKind icon,
    String? subtitle,
    Widget? control,
    bool last = false,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              ToolGlyph(icon, size: 19, color: theme.muted, strokeWidth: 1.75),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.rowTitle()),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: theme.caption(color: theme.faint),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              control ?? Text('待接入', style: theme.caption(color: theme.faint)),
            ],
          ),
        ),
        if (!last)
          Container(
            height: 1,
            color: theme.hairline,
            margin: const EdgeInsets.only(left: 53, right: 18),
          ),
      ],
    );
  }
}

class _LayoutNameDialogBody extends StatefulWidget {
  final BuildContext route;
  final YpmTheme theme;
  final String initialName;

  const _LayoutNameDialogBody({
    required this.route,
    required this.theme,
    required this.initialName,
  });

  @override
  State<_LayoutNameDialogBody> createState() => _LayoutNameDialogBodyState();
}

class _LayoutNameDialogBodyState extends State<_LayoutNameDialogBody> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.pop(widget.route, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final canSave = _controller.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('为当前桌面图标排列命名，方便后续区分不同显示器或分辨率场景。', style: theme.caption()),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: ShapeDecoration(
            color: theme.raised,
            shape: theme.cardShape(radius: YpmTheme.controlRadius),
          ),
          child: EditableText(
            controller: _controller,
            focusNode: _focus,
            autofocus: true,
            style: theme.body(),
            cursorColor: theme.accentColor,
            backgroundCursorColor: theme.ground,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              iconAction(theme, '取消', () => Navigator.pop(widget.route)),
              iconAction(
                theme,
                '保存',
                canSave ? _submit : null,
                primary: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

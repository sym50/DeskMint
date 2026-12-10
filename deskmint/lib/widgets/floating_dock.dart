import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../theme/ypm_theme.dart';
import 'icon_badge.dart';
import 'icon_dialogs.dart';
import 'liquid_glass.dart';
import 'tap.dart';

class FloatingDock extends StatelessWidget {
  final AppController controller;
  const FloatingDock({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final sel = controller.selected;
    final desktopItems = controller.batchMode
        ? controller.shortcuts.where((item) =>
            item.folder == '桌面' &&
            item.shortcutPath != null &&
            controller.batchSelectedIds.contains(item.id))
        : [
            if (sel != null && sel.folder == '桌面' && sel.shortcutPath != null)
              sel
          ];

    final reducedMotion =
        controller.reduceMotion || MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      height: 58,
      child: RepaintBoundary(
        child: LiquidGlassSurface(
          level: theme.liquidGlass,
          shape: StadiumBorder(side: BorderSide(color: theme.lineStrong)),
          floating: true,
          reducedMotion: reducedMotion,
          padding: const EdgeInsets.only(left: 12, right: 10),
          child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 515;
        return Row(
          children: [
            if (!compact && !controller.batchMode && sel != null) ...[
              IconBadge(
                item: sel,
                size: 36,
                editing: true,
                stylePreset: sel.stylePreset,
                smartTrim: sel.smartTrim,
                shadow: controller.softShadowEnabled,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                controller.batchMode
                    ? '已选 ${controller.batchSelectedIds.length} 项'
                    : sel?.name ?? '',
                style: theme.cardTitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (desktopItems.isNotEmpty) ...[
              startMenuSyncAction(
                  theme,
                  controller.syncStartMenu,
                  controller.iconOperationBusy
                      ? null
                      : controller.setSyncStartMenu,
                  compact: compact,
                  onMissing: () => controller.showToast(
                      sel != null && !controller.batchMode
                          ? controller.startMenuUnavailableMessage(sel)
                          : '所选桌面快捷方式没有可同步的开始菜单项')),
              const SizedBox(width: 8),
            ],
            Tap(
              radius: 99,
              keepContrast: true,
              normalBg: theme.accentColor,
              hoverBg: theme.accentColor.withValues(alpha: 0.88),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onTap: controller.iconOperationBusy
                  ? null
                  : () async {
                      final batch = controller.batchMode;
                      await controller.commitIcons(
                          batch: batch,
                          confirm: (rows) => confirmIconChanges(context, rows));
                    },
              child: Text(
                controller.batchMode ? '批量应用' : '应用图标',
                style: theme.buttonLabel(
                  emphasized: true,
                  color: theme.accentInk,
                ),
              ),
            ),
          ],
        );
      }),
        ),
      ),
    );
  }
}

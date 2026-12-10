import '../widgets/bottom_navigation_inset.dart';
import '../widgets/tool_glyph.dart';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../theme/ypm_theme.dart';
import '../widgets/icon_badge.dart';
import '../widgets/icon_dialogs.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/prism_card.dart';
import '../widgets/shortcut_grid.dart';
import '../widgets/tap.dart';

class LibraryPage extends StatefulWidget {
  final AppController controller;
  final int searchRequest;
  const LibraryPage(
      {super.key, required this.controller, this.searchRequest = 0});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final TextEditingController _searchCtrl;
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.controller.searchQuery);
    _searchOpen = _searchCtrl.text.isNotEmpty;
    if (widget.searchRequest != widget.controller.librarySearchHandled) {
      _focusSearch();
    }
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchRequest != widget.searchRequest) _focusSearch();
  }

  void _focusSearch() {
    if (!_searchOpen) setState(() => _searchOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.controller.activePage == NavPage.library &&
          widget.controller.editingId == null) {
        final request = widget.searchRequest;
        if (request == widget.controller.librarySearchHandled) return;
        if (_scroll.hasClients && _scroll.offset > 0) {
          _scroll.jumpTo(0);
          _focusSearch();
          return;
        }
        widget.controller.librarySearchHandled = request;
        _searchFocus.requestFocus();
        _searchCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _searchCtrl.text.length,
        );
      }
    });
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    _searchCtrl.clear();
    setState(() => _searchOpen = false);
    widget.controller.setSearch('');
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final ctrl = widget.controller;
    final items = ctrl.filteredShortcuts;
    const folders = shortcutLocations;

    return DropTarget(
      onDragDone: (detail) async {
        for (final f in detail.files) {
          if (await FileSystemEntity.isDirectory(f.path) && mounted) {
            ctrl.addDroppedFolder(f.path);
            return;
          }
        }
      },
      child: CustomScrollView(
        key: const PageStorageKey<String>('library-scroll'),
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: YpmTheme.pageHeaderPadding,
            sliver: SliverList.list(
              children: [
                Builder(builder: (context) {
                  final barHeight = YpmTheme.toolButtonSize(context);
                  final duration = ctrl.reduceMotion ||
                          MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180);
                  final searching = _searchOpen && !ctrl.onlyMissingTargets;
                  return ConstrainedBox(
                    constraints: BoxConstraints(minHeight: barHeight),
                    child: AnimatedSwitcher(
                      duration: duration,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        alignment: Alignment.centerLeft,
                        children: <Widget>[
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      ),
                      child: searching
                          ? SizedBox(
                              key: const ValueKey('search'),
                              height: barHeight,
                              child: LiquidGlassSurface(
                                level: theme.liquidGlass,
                                shape: StadiumBorder(
                                    side: BorderSide(color: theme.lineStrong)),
                                floating: true,
                                reducedMotion: duration == Duration.zero,
                                padding:
                                    const EdgeInsets.only(left: 14, right: 6),
                                child: Row(
                                  children: [
                                    ToolGlyph(ToolGlyphKind.search,
                                        size: 17, color: theme.muted),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Stack(
                                        alignment: Alignment.centerLeft,
                                        children: [
                                          if (_searchCtrl.text.isEmpty)
                                            Text('搜索应用…',
                                                style: theme.body(
                                                    color: theme.faint)),
                                          EditableText(
                                            controller: _searchCtrl,
                                            focusNode: _searchFocus,
                                            style: theme.body(),
                                            cursorColor: theme.accentColor,
                                            backgroundCursorColor: theme.raised,
                                            onChanged: (value) {
                                              setState(() {});
                                              ctrl.setSearch(value);
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    wrapGlassTooltip(
                                      context,
                                      theme,
                                      '关闭搜索',
                                      Semantics(
                                        label: '关闭搜索',
                                        button: true,
                                        child: Tap(
                                          radius: 99,
                                          hoverBg: theme.hover,
                                          onTap: _closeSearch,
                                          child: SizedBox.square(
                                            dimension: 28,
                                            child: Center(
                                              child: ToolGlyph(
                                                ToolGlyphKind.close,
                                                size: 16,
                                                color: theme.muted,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Row(
                              key: const ValueKey('header'),
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        '图标库',
                                        style: theme.pageTitle(),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${items.length}',
                                        style: theme.cardTitle(
                                            color: theme.faint),
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  children: [
                                    LiquidGlassToolbarGroup(
                                      actions: [
                                        LiquidGlassToolbarAction(
                                          label: '一键恢复',
                                          icon: ToolGlyphKind.history,
                                          onTap: ctrl.iconOperationBusy
                                              ? null
                                              : () => restoreIcons(
                                                  context, ctrl,
                                                  reapply: true),
                                        ),
                                        LiquidGlassToolbarAction(
                                          label: '刷新',
                                          icon: ToolGlyphKind.sync,
                                          onTap: ctrl.shortcutLoading
                                              ? null
                                              : ctrl.refreshShortcuts,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 8),
                                    LiquidGlassCircleButton(
                                      label: '搜索应用',
                                      icon: ToolGlyphKind.search,
                                      onTap: ctrl.focusLibrarySearch,
                                    ),
                                    if (ctrl.batchMode) ...[
                                      const SizedBox(width: 8),
                                      LiquidGlassCircleButton(
                                        label:
                                            '完成（${ctrl.batchSelectedIds.length}）',
                                        icon: ToolGlyphKind.check,
                                        active: true,
                                        onTap: ctrl.toggleBatchMode,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                    ),
                  );
                }),
                const SizedBox(height: YpmTheme.pageHeadingGap),
                Align(
                  alignment: Alignment.centerLeft,
                  child: LocationFilter(
                    locations: folders,
                    selected:
                        ctrl.onlyMissingTargets ? '全部' : ctrl.folderFilter,
                    onSelected:
                        ctrl.onlyMissingTargets ? null : ctrl.setFolderFilter,
                  ),
                ),
                if (ctrl.onlyMissingTargets) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child:
                        iconAction(theme, '返回常规列表', ctrl.toggleMissingFilter),
                  ),
                ],
                const SizedBox(height: 14),
                if (ctrl.shortcutLoading ||
                    ctrl.shortcutScanFailed ||
                    items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      ctrl.shortcutLoading
                          ? '正在扫描 Windows 快捷方式…'
                          : ctrl.shortcutScanFailed
                              ? '扫描失败，点「刷新」重试'
                              : ctrl.onlyMissingTargets
                                  ? '没有检测到失效快捷方式'
                                  : '没有符合条件的快捷方式',
                      style: theme.body(color: theme.muted),
                    ),
                  ),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                YpmTheme.pageHorizontalPadding,
                0,
                YpmTheme.pageHorizontalPadding,
                28 + BottomNavigationInset.of(context)),
            sliver: ShortcutGrid(
              minimumColumns: 2,
              count: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return DropTarget(
                  key: ValueKey(item.id),
                  onDragDone: (detail) async {
                    if (detail.files.isEmpty) return;
                    final path = detail.files.first.path;
                    if (await FileSystemEntity.isFile(path) && mounted) {
                      ctrl.applyDroppedIcon(item.id, path);
                    }
                  },
                  child: LayoutBuilder(builder: (context, constraints) {
                    final compact = constraints.maxWidth < 195;
                    return PrismRimCard(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 10 : 12,
                        vertical: compact ? 8 : 10,
                      ),
                      selected: ctrl.batchMode &&
                          ctrl.batchSelectedIds.contains(item.id),
                      onTap: () => ctrl.batchMode
                          ? ctrl.toggleBatchItem(item.id)
                          : ctrl.openEditor(item.id),
                      child: Row(
                        children: [
                          IconBadge(
                            item: item,
                            size: compact ? 38 : 44,
                            stylePreset: item.stylePreset,
                            smartTrim: item.smartTrim,
                            shadow: ctrl.softShadowEnabled,
                          ),
                          SizedBox(width: compact ? 9 : 11),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.cardTitle(),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.status == ShortcutStatus.broken ||
                                          ctrl.missingTargets.contains(
                                              item.shortcutPath?.toLowerCase())
                                      ? '${item.folder} · 已失效'
                                      : item.folder,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.caption(color: theme.faint),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

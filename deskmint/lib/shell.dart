import 'dart:ui' as ui;

import 'widgets/bottom_navigation_inset.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'models/shortcut_item.dart';
import 'pages/guard_page.dart';
import 'pages/library_page.dart';
import 'pages/icon_pack_page.dart';
import 'pages/other_pages.dart';
import 'pages/studio_page.dart';
import 'theme/ypm_theme.dart';
import 'widgets/floating_dock.dart';
import 'widgets/icon_dialogs.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/nav_icons.dart';
import 'widgets/tap.dart';
import 'widgets/workspace_transition.dart';
import 'widgets/custom_background.dart';

class DeskMintShell extends StatefulWidget {
  final AppController controller;

  const DeskMintShell({super.key, required this.controller});

  @override
  State<DeskMintShell> createState() => _DeskMintShellState();
}

class _DeskMintShellState extends State<DeskMintShell> {
  final _libraryStorage = PageStorageBucket();
  AppController get controller => widget.controller;

  final _history = <(NavPage, String?)>[];
  int _historyIndex = 0;
  bool _restoringLocation = false;
  late NavPage _lastPage = controller.activePage;
  late bool _lastEditing = controller.editingId != null;
  double _transitionDirection = 1;

  (NavPage, String?) get _location =>
      (controller.activePage, controller.editingId);

  @override
  void initState() {
    super.initState();
    _history.add(_location);
    controller.addListener(_recordLocation);
  }

  @override
  void dispose() {
    controller.removeListener(_recordLocation);
    super.dispose();
  }

  void _recordLocation() {
    final editing = controller.editingId != null;
    if (editing != _lastEditing) {
      _transitionDirection = editing ? 1 : -1;
    } else if (controller.activePage != _lastPage) {
      _transitionDirection =
          controller.activePage.index >= _lastPage.index ? 1 : -1;
    }
    _lastPage = controller.activePage;
    _lastEditing = editing;
    if (_restoringLocation || _history[_historyIndex] == _location) return;
    _history.removeRange(_historyIndex + 1, _history.length);
    _history.add(_location);
    _historyIndex = _history.length - 1;
  }

  void _navigateHistory(int direction) {
    if (controller.iconOperationBusy ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    for (var next = _historyIndex + direction;
        next >= 0 && next < _history.length;
        next += direction) {
      final (page, id) = _history[next];
      if (id != null &&
          id != controller.standaloneIcon.id &&
          !controller.shortcuts.any((item) => item.id == id)) {
        continue;
      }
      _restoringLocation = true;
      try {
        _historyIndex = next;
        if (controller.activePage != page) controller.setPage(page);
        if (id != null) {
          if (controller.editingId != id) controller.openEditor(id);
        } else if (controller.editingId != null) {
          controller.closeEditor();
        }
      } finally {
        _restoringLocation = false;
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = YpmThemeScope.of(context);
        if (controller.pendingAdminPrompt) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!controller.pendingAdminPrompt || !context.mounted) return;
            controller.dismissAdminPrompt();
            final confirmed = await confirmIcons(
              context,
              '需要管理员权限',
              '修改公共桌面或开始菜单等系统目录快捷方式需要管理员权限。\n是否立即以管理员身份重启 DeskMint？',
            );
            if (confirmed) {
              await controller.restartElevated();
            }
          });
        }
        final editing = controller.editingId != null;
        final pageId = editing ? 'studio' : controller.activePage.name;
        final pageKey =
            (controller.activePage, editing ? controller.editingId : null);

        return Listener(
            onPointerDown: (event) {
              if (event.kind != PointerDeviceKind.mouse) return;
              if (event.buttons == kBackMouseButton) _navigateHistory(-1);
              if (event.buttons == kForwardMouseButton) _navigateHistory(1);
            },
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  if (controller.editingId != null) {
                    controller.closeEditor();
                  } else if (controller.batchMode) {
                    controller.toggleBatchMode();
                  }
                },
                const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                    controller.undo,
                const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                    controller.redo,
                const SingleActivator(LogicalKeyboardKey.keyD, control: true):
                    controller.toggleDark,
                const SingleActivator(LogicalKeyboardKey.keyF, control: true):
                    () => controller.focusLibrarySearch(),
              },
              child: Focus(
                autofocus: true,
                child: Container(
                  color: theme.ground,
                  child: Stack(
                    children: [
                      if (controller.shouldShowBackground(pageId))
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: IgnorePointer(
                              child: CustomBackground(
                                controller: controller,
                                pageId: pageId,
                              ),
                            ),
                          ),
                        ),
                      LayoutBuilder(builder: (context, constraints) {
                        final narrow = constraints.maxWidth <= 600;
                        final showNavigation = narrow && !editing;
                        final duration = controller.reduceMotion ||
                                MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 240);
                        final railWidth = controller.roundedRail ? 76.0 : 68.0;
                        final floating =
                            showNavigation && controller.roundedRail;
                        final overlayNav = showNavigation &&
                            (floating ||
                                controller.liquidGlass !=
                                    LiquidGlassLevel.none);
                        final inset = overlayNav
                            ? ((floating ? 66 : 58) +
                                MediaQuery.textScalerOf(context).scale(11))
                            : 0.0;
                        return Column(children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Row(
                                  children: [
                                    TweenAnimationBuilder<double>(
                                      tween: Tween(end: narrow ? 0 : railWidth),
                                      duration: duration,
                                      curve: Curves.easeOutCubic,
                                      child: _NavigationRail(
                                          controller: controller),
                                      builder: (context, width, child) =>
                                          SizedBox(
                                        width: width,
                                        child: ClipRect(
                                            child: OverflowBox(
                                          alignment: Alignment.centerRight,
                                          minWidth: railWidth,
                                          maxWidth: railWidth,
                                          child: IgnorePointer(
                                              ignoring: narrow, child: child),
                                        )),
                                      ),
                                    ),
                                    Expanded(
                                      child: Stack(
                                        children: [
                                          Positioned.fill(
                                            bottom: 0,
                                            child: RepaintBoundary(
                                              child: BottomNavigationInset(
                                                height: (controller.showDock
                                                        ? 78.0
                                                        : 0.0) +
                                                    inset,
                                                child: WorkspaceTransition(
                                                  page: pageKey,
                                                  fadeOnly:
                                                      controller.fadeWorkspace,
                                                  avoidOpacityLayer:
                                                      controller.liquidGlass !=
                                                          LiquidGlassLevel.none,
                                                  direction:
                                                      _transitionDirection,
                                                  reducedMotion: controller
                                                          .reduceMotion ||
                                                      MediaQuery
                                                          .disableAnimationsOf(
                                                              context),
                                                  child: editing
                                                      ? StudioPage(
                                                          controller:
                                                              controller)
                                                      : switch (controller
                                                          .activePage) {
                                                          NavPage.library =>
                                                            PageStorage(
                                                              bucket:
                                                                  _libraryStorage,
                                                              child:
                                                                  LibraryPage(
                                                                controller:
                                                                    controller,
                                                                searchRequest:
                                                                    controller
                                                                        .librarySearchRequest,
                                                              ),
                                                            ),
                                                          NavPage.iconPack =>
                                                            IconPackPage(
                                                              controller:
                                                                  controller,
                                                            ),
                                                          NavPage.guard =>
                                                            GuardPage(
                                                              controller:
                                                                  controller,
                                                            ),
                                                          NavPage.settings =>
                                                            SettingsPage(
                                                              controller:
                                                                  controller,
                                                            ),
                                                        },
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (controller.showDock)
                                            Positioned(
                                              left: 20,
                                              right: 20,
                                              bottom: 14 + inset,
                                              child: FloatingDock(
                                                  controller: controller),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(end: overlayNav ? 0.0 : 1.0),
                                    duration: duration,
                                    curve: Curves.easeOutCubic,
                                    child: overlayNav
                                        ? _BottomNavigation(
                                            controller: controller)
                                        : null,
                                    builder: (context, progress, child) {
                                      if (progress == 1 || child == null) {
                                        return const SizedBox.shrink();
                                      }
                                      final avoidNavOpacity =
                                          controller.liquidGlass !=
                                              LiquidGlassLevel.none;
                                      return IgnorePointer(
                                        ignoring: !overlayNav,
                                        child: FractionalTranslation(
                                          translation: Offset(0, progress),
                                          child: avoidNavOpacity
                                              ? child
                                              : Opacity(
                                                  opacity: 1 - progress,
                                                  child: child,
                                                ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (showNavigation && !overlayNav)
                            _BottomNavigation(controller: controller),
                        ]);
                      }),
                    ],
                  ),
                ),
              ),
            ));
      },
    );
  }
}

class _BottomNavigation extends StatefulWidget {
  const _BottomNavigation({required this.controller});

  final AppController controller;

  @override
  State<_BottomNavigation> createState() => _BottomNavigationState();
}

class _BottomNavigationState extends State<_BottomNavigation>
    with SingleTickerProviderStateMixin {
  AppController get controller => widget.controller;
  double? _pointerX;
  double? _dragX;
  double _dragDeltaX = 0.0;
  bool _pressed = false;
  late NavPage _lastPage = controller.activePage;
  late final AnimationController _lensCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (controller.activePage != _lastPage) {
      _lastPage = controller.activePage;
      final animate = !controller.reduceMotion &&
          !(mounted && MediaQuery.disableAnimationsOf(context));
      if (animate) {
        _lensCtrl.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    _lensCtrl.dispose();
    super.dispose();
  }

  void _triggerPulse(bool animate) {
    if (!animate) {
      _lensCtrl.value = 1;
      return;
    }
    _lensCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final floating = controller.roundedRail;
    final items = _NavigationRail._items;
    final selected =
        items.indexWhere((item) => item.$1 == controller.activePage);
    final reducedMotion =
        controller.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final animate = !reducedMotion;
    final ShapeBorder barShape = floating
        ? StadiumBorder(side: BorderSide(color: theme.lineStrong))
        : Border(top: BorderSide(color: theme.line));
    return Align(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: floating ? 345 : double.infinity),
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _lensCtrl,
            builder: (context, _) {
              final pulse = _lensCtrl.isAnimating
                  ? (1.0 - Curves.easeOutCubic.transform(_lensCtrl.value))
                  : 0.0;
              final lensActivity =
                  animate ? ((_pressed || _dragX != null) ? 1.0 : pulse) : 0.0;
              final Color? navTintOverride;
              if (controller.hasCustomBackground) {
                final navOpacity = controller.effectiveBackgroundNavOpacity;
                if (controller.liquidGlass == LiquidGlassLevel.none) {
                  navTintOverride =
                      (theme.dark ? theme.raised : theme.sidebarBg)
                          .withValues(alpha: navOpacity);
                } else {
                  final isUltra =
                      controller.liquidGlass == LiquidGlassLevel.ultra;
                  final baseTint = isUltra
                      ? (theme.dark
                          ? const Color(0xFF1A1C24)
                          : const Color(0xFFFAFBFD))
                      : (theme.dark ? theme.surface : const Color(0xFFFFFFFF));
                  navTintOverride = baseTint.withValues(
                    alpha: (navOpacity * (isUltra ? 0.86 : 0.92))
                        .clamp(0.16, 0.96),
                  );
                }
              } else {
                navTintOverride = null;
              }
              final useTactileBar = floating &&
                  animate &&
                  controller.liquidGlass != LiquidGlassLevel.none;
              return wrapLiquidStretch(
                enabled: useTactileBar,
                interactionScale: 1.015,
                stretch: 0.14,
                resistance: 0.22,
                child: LiquidGlassSurface(
                  level: controller.liquidGlass,
                  shape: barShape,
                  floating: floating,
                  reducedMotion: reducedMotion,
                  highlight: lensActivity * 0.45,
                  tintOverride: navTintOverride,
                  margin:
                      floating ? const EdgeInsets.fromLTRB(12, 0, 12, 10) : null,
                  padding: floating ? const EdgeInsets.all(4) : EdgeInsets.zero,
                  child: wrapLiquidGlow(
                    enabled: useTactileBar,
                    glowColor: theme.accentColor
                        .withValues(alpha: theme.dark ? 0.24 : 0.20),
                    glowRadius: 0.95,
                    child: LayoutBuilder(builder: (context, constraints) {
                      final tabWidth = constraints.maxWidth / items.length;
                      final activeX = _dragX ?? _pointerX;
                      final pointer = animate ? activeX : null;
                      final hoverIndex = pointer == null
                          ? selected
                          : (pointer / tabWidth)
                              .floor()
                              .clamp(0, items.length - 1);
                      final hoverOffset = pointer == null
                          ? 0.0
                          : (pointer - (hoverIndex + .5) * tabWidth) * .18;
                      final highlightLeft = _dragX != null && animate
                          ? (_dragX! - (tabWidth - 6) / 2)
                              .clamp(2.0, constraints.maxWidth - tabWidth + 4)
                          : (hoverIndex * tabWidth + 3 + hoverOffset)
                              .clamp(1.0, (items.length - 1) * tabWidth + 5);
                      return MouseRegion(
                        onHover: (event) =>
                            setState(() => _pointerX = event.localPosition.dx),
                        onExit: (_) => setState(() {
                          _pointerX = null;
                          if (_dragX == null) _pressed = false;
                        }),
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragStart: (details) => setState(() {
                            _dragX = details.localPosition.dx;
                            _dragDeltaX = 0.0;
                            _pressed = true;
                          }),
                          onHorizontalDragUpdate: (details) => setState(() {
                            _dragX = details.localPosition.dx
                                .clamp(0.0, constraints.maxWidth);
                            _dragDeltaX =
                                (_dragDeltaX * 0.55 + details.delta.dx * 0.45)
                                    .clamp(-18.0, 18.0);
                          }),
                          onHorizontalDragEnd: (_) {
                            final idx = _dragX == null
                                ? selected
                                : (_dragX! / tabWidth)
                                    .floor()
                                    .clamp(0, items.length - 1);
                            setState(() {
                              _dragX = null;
                              _dragDeltaX = 0.0;
                              _pressed = false;
                            });
                            _triggerPulse(animate);
                            if (items[idx].$1 != controller.activePage) {
                              controller.setPage(items[idx].$1);
                            }
                          },
                          onHorizontalDragCancel: () => setState(() {
                            _dragX = null;
                            _dragDeltaX = 0.0;
                            _pressed = false;
                          }),
                          child: Stack(clipBehavior: Clip.none, children: [
                            AnimatedPositioned(
                              duration: !animate || _dragX != null
                                  ? Duration.zero
                                  : Duration(
                                      milliseconds:
                                          pointer == null ? 240 : 140),
                              curve: const Cubic(.22, 1.12, .42, 1),
                              top: 1,
                              bottom: 1,
                              width: tabWidth - 6,
                              left: highlightLeft,
                              child: IgnorePointer(
                                child: LiquidLensPill(
                                  level: controller.liquidGlass,
                                  activity: lensActivity,
                                  animate: animate,
                                  stretchOffset: animate && _dragX != null
                                      ? Offset(
                                          (_dragDeltaX * 0.45)
                                              .clamp(-9.0, 9.0),
                                          0,
                                        )
                                      : Offset.zero,
                                ),
                              ),
                            ),
                            Row(children: [
                              for (var i = 0; i < items.length; i++)
                                Expanded(
                                  child: Builder(builder: (context) {
                                    final (page, icon, label) = items[i];
                                    final activeTab =
                                        controller.activePage == page;
                                    final emphasized = _dragX != null
                                        ? i == hoverIndex
                                        : activeTab;
                                    return Semantics(
                                      selected: activeTab,
                                      button: true,
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTapDown: (_) =>
                                              setState(() => _pressed = true),
                                          onTapUp: (_) =>
                                              setState(() => _pressed = false),
                                          onTapCancel: () =>
                                              setState(() => _pressed = false),
                                          onTap: () {
                                            _triggerPulse(animate);
                                            controller.setPage(page);
                                          },
                                          child: Transform.scale(
                                            scale: animate && emphasized
                                                ? 1.0 + 0.055 * lensActivity
                                                : 1.0,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 8),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  AnimatedRailIcon(
                                                    kind: icon,
                                                    filled: activeTab,
                                                    color: emphasized
                                                        ? theme.accentColor
                                                        : theme.muted,
                                                    size: 20,
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(label,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme.text(
                                                          size: 11,
                                                          height: 1.2,
                                                          weight: emphasized
                                                              ? FontWeight.w600
                                                              : FontWeight.w500,
                                                          color: emphasized
                                                              ? theme.accentColor
                                                              : theme.muted)),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                            ]),
                          ]),
                        ),
                      );
                    }),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavigationRail extends StatefulWidget {
  final AppController controller;
  const _NavigationRail({required this.controller});

  static const _items = <(NavPage, RailIconKind, String)>[
    (NavPage.library, RailIconKind.library, '图标库'),
    (NavPage.iconPack, RailIconKind.importPack, '图标包'),
    (NavPage.guard, RailIconKind.guard, '守护'),
    (NavPage.settings, RailIconKind.settings, '设置'),
  ];

  @override
  State<_NavigationRail> createState() => _NavigationRailState();
}

class _NavigationRailState extends State<_NavigationRail> {
  static const double _itemSize = 42.0;
  static const double _itemGap = 10.0;
  static const double _stride = _itemSize + _itemGap;

  AppController get controller => widget.controller;
  double? _pointerY;
  int? _lastHoverIndex;
  bool _pressed = false;

  int? _hitIndex(double? y) {
    if (y == null) return null;
    return (y / _stride).floor().clamp(0, _NavigationRail._items.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final items = _NavigationRail._items;
    final reducedMotion =
        controller.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final animate = !reducedMotion;
    final useBlur = controller.sidebarBlur && !reducedMotion;
    final ShapeBorder shape = controller.roundedRail
        ? theme.cardShape(radius: YpmTheme.cardRadius)
        : Border(right: BorderSide(color: theme.line));

    final selectedIndex =
        items.indexWhere((item) => item.$1 == controller.activePage);
    final hoverIndex = _hitIndex(_pointerY);
    final showHover = hoverIndex != null && hoverIndex != selectedIndex;
    final fallbackHover =
        (_lastHoverIndex != null && _lastHoverIndex! < items.length)
            ? _lastHoverIndex!
            : (selectedIndex >= 0 ? selectedIndex : 0);
    final activeHoverIdx = showHover ? hoverIndex : fallbackHover;
    final trackHeight =
        items.length * _itemSize + (items.length - 1) * _itemGap;

    var hoverTop = activeHoverIdx * _stride;
    if (showHover && animate && _pointerY != null) {
      final center = activeHoverIdx * _stride + _itemSize / 2;
      final offset = ((_pointerY! - center) * 0.14).clamp(-4.0, 4.0);
      hoverTop =
          (hoverTop + offset).clamp(0.0, trackHeight - _itemSize);
    }

    final hasGlass = theme.liquidGlass != LiquidGlassLevel.none;
    final baseRailAlpha = useBlur ? (theme.dark ? 0.72 : 0.78) : 0.94;
    final railAlpha = controller.hasCustomBackground
        ? (useBlur
            ? (controller.effectiveBackgroundNavOpacity * 0.88)
                .clamp(0.18, 0.96)
            : controller.effectiveBackgroundNavOpacity)
        : baseRailAlpha;

    final content = Container(
      width: 68,
      decoration: ShapeDecoration(
        color: theme.sidebarBg.withValues(alpha: railAlpha),
        shape: shape,
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset(
              'assets/deskmint_icon.png',
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                color: theme.accentColor,
                child: Text(
                  'DM',
                  style: theme.text(
                    size: 13,
                    weight: FontWeight.w800,
                    color: theme.accentInk,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: MouseRegion(
                onHover: (event) {
                  final y = event.localPosition.dy;
                  final idx = _hitIndex(y);
                  setState(() {
                    _pointerY = y;
                    if (idx != null && idx != selectedIndex) {
                      _lastHoverIndex = idx;
                    }
                  });
                },
                onExit: (_) => setState(() {
                  _pointerY = null;
                  _pressed = false;
                }),
                child: SizedBox(
                  width: 68,
                  height: trackHeight,
                  child: Stack(
                    children: [
                      // Magnetic translucent hover squircle
                      AnimatedPositioned(
                        duration: animate
                            ? const Duration(milliseconds: 145)
                            : Duration.zero,
                        curve: const Cubic(.22, 1.12, .42, 1),
                        left: 13,
                        top: hoverTop,
                        width: _itemSize,
                        height: _itemSize,
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: showHover ? 1.0 : 0.0,
                            duration: animate
                                ? const Duration(milliseconds: 130)
                                : Duration.zero,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: theme.ink.withValues(
                                    alpha: theme.dark ? 0.11 : 0.08),
                                shape: theme.squircle(
                                  14,
                                  borderColor: hasGlass
                                      ? const Color(0xFFFFFFFF).withValues(
                                          alpha: theme.dark ? 0.14 : 0.45)
                                      : null,
                                  borderWidth: 0.85,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Spring-sliding active selection squircle
                      if (selectedIndex >= 0)
                        AnimatedPositioned(
                          duration: animate
                              ? const Duration(milliseconds: 240)
                              : Duration.zero,
                          curve: const Cubic(.22, 1.12, .42, 1),
                          left: 13,
                          top: selectedIndex * _stride,
                          width: _itemSize,
                          height: _itemSize,
                          child: IgnorePointer(
                            child: AnimatedScale(
                              scale: animate && _pressed ? 1.07 : 1.0,
                              duration: animate
                                  ? const Duration(milliseconds: 130)
                                  : Duration.zero,
                              curve: const Cubic(.22, 1.12, .42, 1),
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  gradient: hasGlass
                                      ? LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Color.lerp(
                                              theme.accentSoft,
                                              const Color(0xFFFFFFFF),
                                              theme.dark ? 0.10 : 0.25,
                                            )!,
                                            theme.accentSoft,
                                          ],
                                        )
                                      : null,
                                  color: hasGlass ? null : theme.accentSoft,
                                  shape: theme.squircle(
                                    14,
                                    borderColor: hasGlass
                                        ? theme.accentColor.withValues(
                                            alpha: theme.dark ? 0.34 : 0.28)
                                        : null,
                                    borderWidth: 0.9,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Spring-sliding left edge accent bar (never clipped)
                      if (selectedIndex >= 0)
                        AnimatedPositioned(
                          duration: animate
                              ? const Duration(milliseconds: 240)
                              : Duration.zero,
                          curve: const Cubic(.22, 1.12, .42, 1),
                          left: 3,
                          top: selectedIndex * _stride + 10,
                          width: 3.5,
                          height: 22,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.accentColor,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ),
                      // Interactive rail icon buttons (horizontally centered with squircles)
                      Positioned(
                        left: 13,
                        top: 0,
                        width: _itemSize,
                        child: Column(
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              if (i > 0) const SizedBox(height: _itemGap),
                              _RailButton(
                                iconKind: items[i].$2,
                                tooltip: items[i].$3,
                                active: controller.activePage == items[i].$1,
                                managedHighlight: true,
                                onPressChanged: (down) =>
                                    setState(() => _pressed = down),
                                onTap: () => controller.setPage(items[i].$1),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _RailButton(
            iconKind: controller.dark ? RailIconKind.moon : RailIconKind.sun,
            tooltip: controller.dark ? '浅色' : '深色',
            active: false,
            onTap: controller.toggleDark,
          ),
        ],
      ),
    );
    return Padding(
      padding: controller.roundedRail
          ? const EdgeInsets.fromLTRB(8, 8, 0, 8)
          : EdgeInsets.zero,
      child: useBlur
          ? ClipPath(
              clipper: ShapeBorderClipper(
                shape: shape,
                textDirection: Directionality.maybeOf(context),
              ),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: 16,
                  sigmaY: 16,
                  tileMode: ui.TileMode.clamp,
                ),
                child: content,
              ),
            )
          : content,
    );
  }
}

class _RailButton extends StatefulWidget {
  final RailIconKind iconKind;
  final String tooltip;
  final bool active;
  final bool managedHighlight;
  final ValueChanged<bool>? onPressChanged;
  final VoidCallback onTap;

  const _RailButton({
    required this.iconKind,
    required this.tooltip,
    required this.active,
    this.managedHighlight = false,
    this.onPressChanged,
    required this.onTap,
  });

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hovered = false;
  bool _pressed = false;

  void _setPressed(bool down) {
    if (_pressed == down) return;
    setState(() => _pressed = down);
    widget.onPressChanged?.call(down);
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final reducedMotion = theme.scene == VisualScenePreset.silentEco ||
        MediaQuery.disableAnimationsOf(context);
    final iconContent = AnimatedScale(
      scale: reducedMotion
          ? 1.0
          : (_pressed ? 1.08 : (_hovered ? 1.04 : 1.0)),
      duration:
          reducedMotion ? Duration.zero : const Duration(milliseconds: 130),
      curve: const Cubic(.22, 1.12, .42, 1),
      child: SizedBox(
        width: 42,
        height: 42,
        child: Center(
          child: AnimatedRailIcon(
            kind: widget.iconKind,
            filled: widget.active,
            color: widget.active
                ? theme.accentColor
                : (_hovered ? theme.ink : theme.muted),
            size: 20,
          ),
        ),
      ),
    );

    final button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) {
        setState(() => _hovered = false);
        _setPressed(false);
      },
      child: widget.managedHighlight
          ? Semantics(
              selected: widget.active,
              button: true,
              label: widget.tooltip,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => _setPressed(true),
                onTapUp: (_) => _setPressed(false),
                onTapCancel: () => _setPressed(false),
                onTap: widget.onTap,
                child: iconContent,
              ),
            )
          : Tap(
              radius: 14,
              normalBg: const Color(0x00000000),
              hoverBg: theme.hover,
              onTap: widget.onTap,
              child: iconContent,
            ),
    );
    return wrapGlassTooltip(context, theme, widget.tooltip, button);
  }
}

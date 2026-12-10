import '../widgets/bottom_navigation_inset.dart';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../models/shortcut_item.dart';
import '../services/skeuo_pack.dart';
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';
import '../theme/ypm_theme.dart';
import '../widgets/icon_badge.dart';
import '../widgets/icon_dialogs.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/prism_card.dart';
import '../widgets/shortcut_grid.dart';
import '../widgets/tap.dart';
import '../widgets/tool_glyph.dart';
import 'package:flutter/gestures.dart';

class IconPackPage extends StatefulWidget {
  const IconPackPage({super.key, required this.controller});
  final AppController controller;

  @override
  State<IconPackPage> createState() => _IconPackPageState();
}

class _IconPackPageState extends State<IconPackPage> {
  Future<SkeuoPack>? _pack;
  bool _selecting = false;
  String _location = '桌面';
  final _overrides = <String, SkeuoIcon>{};

  @override
  void initState() {
    super.initState();
    final profile = Platform.environment['USERPROFILE'];
    if (profile != null) {
      final path = '$profile${Platform.pathSeparator}Desktop'
          '${Platform.pathSeparator}锤子图标包';
      if (Directory(path).existsSync()) _pack = SkeuoPack.load(path);
    }
  }

  Future<void> _showMore(BuildContext buttonContext) async {
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final button = buttonContext.findRenderObject()! as RenderBox;
    final anchor =
        button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
    final theme = YpmThemeScope.of(context);
    final reduceMotion = widget.controller.reduceMotion ||
        MediaQuery.disableAnimationsOf(context);
    const menuWidth = 168.0;
    final choice = await showGeneralDialog<int>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭更多操作',
      barrierColor: const Color(0x00000000),
      transitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 210),
      pageBuilder: (route, animation, _) {
        final size = overlay.size;
        final top = (anchor.bottom + 8).clamp(8.0, size.height - 168);
        final right =
            (size.width - anchor.right).clamp(8.0, size.width - menuWidth - 8);
        final menuHover =
            theme.ink.withValues(alpha: theme.dark ? 0.10 : 0.06);
        final hasGlass = theme.liquidGlass != LiquidGlassLevel.none;
        final menuShape = theme.squircle(
          18,
          borderColor: theme.lineStrong,
        );
        final menuShadows = [
          BoxShadow(
            color: Color(theme.dark ? 0x38000000 : 0x18000000),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ];
        final fadeCurve = reduceMotion
            ? null
            : CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              );
        final menuContent = Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (index, label, icon) in [
              (0, '选择图标包', ToolGlyphKind.package),
              (1, '按文件名导入', ToolGlyphKind.download),
              (2, '独立制作', ToolGlyphKind.palette),
            ])
              Tap(
                radius: 12,
                scaleOnInteraction: false,
                hoverBg: menuHover,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                onTap: () => Navigator.pop(route, index),
                child: Row(children: [
                  ToolGlyph(
                    icon,
                    color: theme.ink.withValues(alpha: 0.84),
                    size: 17,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.text(
                        size: 13.5,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ),
                ]),
              ),
          ]),
        );
        final menuBody = fadeCurve != null && hasGlass
            ? FadeTransition(opacity: fadeCurve, child: menuContent)
            : menuContent;
        final Widget menuSurface;
        if (hasGlass) {
          final frostColor = (theme.dark
                  ? theme.raised
                  : const Color(0xFFFFFFFF))
              .withValues(alpha: theme.dark ? 0.90 : 0.94);
          final blurSigma = reduceMotion ? 6.0 : 10.0;
          menuSurface = CustomPaint(
            painter: _MenuOuterShadowPainter(
              shape: menuShape,
              shadows: menuShadows,
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: menuShape),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: blurSigma,
                  sigmaY: blurSigma,
                  tileMode: ui.TileMode.clamp,
                ),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: frostColor,
                    shape: menuShape,
                  ),
                  child: menuBody,
                ),
              ),
            ),
          );
        } else {
          menuSurface = DecoratedBox(
            decoration: ShapeDecoration(
              color: theme.surface,
              shape: menuShape,
              shadows: menuShadows,
            ),
            child: ClipPath(
              clipper: ShapeBorderClipper(shape: menuShape),
              child: menuBody,
            ),
          );
        }
        final menuCard = YpmThemeScope(
          theme: theme,
          child: menuSurface,
        );
        final Widget animatedCard;
        if (fadeCurve == null) {
          animatedCard = menuCard;
        } else {
          final scaled = ScaleTransition(
            alignment: Alignment.topRight,
            scale: Tween<double>(begin: 0.88, end: 1.0).animate(
              CurvedAnimation(
                parent: animation,
                curve: const Cubic(0.22, 1.08, 0.36, 1.0),
                reverseCurve: Curves.easeInCubic,
              ),
            ),
            child: menuCard,
          );
          animatedCard = hasGlass
              ? scaled
              : FadeTransition(opacity: fadeCurve, child: scaled);
        }
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.mouse &&
                event.buttons == kBackMouseButton) {
              Navigator.pop(route);
            }
          },
          child: Stack(children: [
            Positioned(
              top: top,
              right: right,
              width: menuWidth,
              child: animatedCard,
            ),
          ]),
        );
      },
    );
    if (!mounted || _selecting || widget.controller.iconOperationBusy) return;
    switch (choice) {
      case 0:
        await _choosePack();
      case 1:
        await importIconPack(context, widget.controller, location: _location);
      case 2:
        widget.controller.openStandaloneStudio();
    }
  }

  Future<void> _choosePack() async {
    final path = await getDirectoryPath(confirmButtonText: '使用此图标包');
    if (!mounted || path == null) return;
    setState(() {
      _overrides.clear();
      _pack = SkeuoPack.load(path);
    });
  }

  Future<void> _open(
      ShortcutItem item, SkeuoPack pack, SkeuoIcon? match) async {
    if (_selecting || widget.controller.iconOperationBusy) return;
    setState(() => _selecting = true);
    final controller = widget.controller;
    try {
      var candidate = match;
      candidate ??= await _search(pack, item.name);
      if (!mounted || candidate == null) return;
      final current = (await item.studioArtwork)?.current;
      while (mounted && candidate != null) {
        final selected = candidate;
        final png = await _prepare(selected.file);
        if (!mounted) return;
        var syncStartMenu = false;
        final action =
            await iconDialog<String>(context, item.name, (route, theme) {
          Widget tile(String caption, Uint8List? bytes) => Expanded(
                child: Column(children: [
                  if (bytes == null || bytes.isEmpty)
                    const SizedBox.square(dimension: 104)
                  else
                    ComposedIcon(
                        png: bytes,
                        size: 104,
                        checkerboard: !controller.hideCheckerboard),
                  const SizedBox(height: 6),
                  Text(caption, style: theme.caption()),
                ]),
              );
          return StatefulBuilder(
              builder: (_, update) => Column(children: [
                    Row(children: [
                      tile('当前图标', current ?? item.previewPng),
                      tile('替换预览', png)
                    ]),
                    const SizedBox(height: 8),
                    Text(selected.id, style: theme.caption()),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (item.folder == '桌面')
                        startMenuSyncAction(theme, syncStartMenu,
                            (value) => update(() => syncStartMenu = value)),
                      iconAction(theme, '取消', () => Navigator.pop(route)),
                      iconAction(
                          theme, '换一张', () => Navigator.pop(route, 'choose')),
                      iconAction(
                          theme, '查看变更', () => Navigator.pop(route, 'apply')),
                    ]),
                  ]));
        });
        if (!mounted || action == null) return;
        if (action == 'choose') {
          candidate = await _search(pack, item.name);
          continue;
        }
        await controller.runIconOperation(() async {
          await ShortcutLibrary.initialize();
          final requests = [IconWrite(shortcut: item.shortcutPath!, png: png)];
          final report = await controller.writeIconRequests(requests,
              sync: syncStartMenu,
              confirm: (rows) => confirmIconChanges(context, rows));
          if (report == null) return;
          if (mounted && report.succeeded > 0) {
            setState(() => _overrides[item.id] = selected);
          }
          await controller.finishIconOperation(report, '应用');
        });
        return;
      }
    } catch (_) {
      if (mounted) controller.showToast('无法读取图标，请换一张重试');
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  Future<SkeuoIcon?> _search(
          SkeuoPack pack, String name) =>
      iconDialog<SkeuoIcon>(
          context,
          '搜索图标',
          (route, theme) =>
              _SkeuoSearch(pack: pack, initial: name, route: route));

  Future<Uint8List> _prepare(File file) async {
    if (await file.length() > 4 * 1024 * 1024) {
      throw const FormatException('图标过大');
    }
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(),
        targetWidth: 512, allowUpscaling: false);
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final source = Size(image.width.toDouble(), image.height.toDouble());
        const output = Size.square(512);
        final fit = applyBoxFit(BoxFit.contain, source, output).destination;
        canvas.drawImageRect(
            image,
            Offset.zero & source,
            Rect.fromCenter(
                center: output.center(Offset.zero),
                width: fit.width,
                height: fit.height),
            Paint()..filterQuality = FilterQuality.high);
        final picture = recorder.endRecording();
        try {
          final rendered = await picture.toImage(512, 512);
          try {
            final bytes =
                (await rendered.toByteData(format: ui.ImageByteFormat.png))!;
            return bytes.buffer
                .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
          } finally {
            rendered.dispose();
          }
        } finally {
          picture.dispose();
        }
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return FutureBuilder<SkeuoPack>(
      future: _pack,
      builder: (context, snapshot) {
        final pack = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        final items = [
          if (pack != null)
            for (final item in widget.controller.shortcuts)
              if (item.shortcutPath != null &&
                  (_location == '全部' || item.folder == _location) &&
                  item.status != ShortcutStatus.broken)
                (item, _overrides[item.id] ?? pack.match(item.name)),
        ]..sort(
            (a, b) => (a.$2 == null ? 1 : 0).compareTo(b.$2 == null ? 1 : 0));
        final matched = items.where((entry) => entry.$2 != null).length;
        final inlineStatus = snapshot.hasError
            ? '读取失败'
            : _pack == null
                ? '未选择'
                : pack == null
                    ? '读取中…'
                    : items.isEmpty
                        ? '0'
                        : '$matched / ${items.length}';
        final status = snapshot.hasError
            ? '无法读取图标包，请重新选择'
            : _pack == null
                ? '选择本地图标包文件夹'
                : pack == null
                    ? '正在读取图标包…'
                    : items.isEmpty
                        ? '此位置没有可用的快捷方式'
                        : '$matched / ${items.length} 已匹配';
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: YpmTheme.pageHeaderPadding,
            sliver: SliverToBoxAdapter(
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(minHeight: YpmTheme.toolButtonSize(context)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('导入图标包', style: theme.pageTitle()),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              inlineStatus,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.cardTitle(color: theme.faint),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Builder(
                      builder: (buttonContext) => LiquidGlassCircleButton(
                        label: '更多操作',
                        icon: ToolGlyphKind.moreVertical,
                        onTap: _selecting || widget.controller.iconOperationBusy
                            ? null
                            : () => _showMore(buttonContext),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
                YpmTheme.pageHorizontalPadding,
                YpmTheme.pageHeadingGap,
                YpmTheme.pageHorizontalPadding,
                14),
            sliver: SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: LocationFilter(
                  locations: shortcutLocations,
                  selected: _location,
                  onSelected: _selecting || widget.controller.iconOperationBusy
                      ? null
                      : (location) => setState(() => _location = location),
                ),
              ),
            ),
          ),
          if (pack == null || items.isEmpty || snapshot.hasError)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                  YpmTheme.pageHorizontalPadding,
                  0,
                  YpmTheme.pageHorizontalPadding,
                  12),
              sliver: SliverToBoxAdapter(
                child: Text(status, style: theme.body(color: theme.muted)),
              ),
            ),
          if (pack != null)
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
                    final (item, candidate) = items[index];
                    return LayoutBuilder(builder: (context, constraints) {
                      final compact = constraints.maxWidth < 195;
                      final iconSize = compact ? 38.0 : 44.0;
                      return PrismRimCard(
                        key: ValueKey(item.id),
                        padding: EdgeInsets.symmetric(
                          horizontal: compact ? 10 : 12,
                          vertical: compact ? 8 : 10,
                        ),
                        onTap: () => _open(item, pack, candidate),
                        child: Row(children: [
                          if (candidate == null)
                            IconBadge(
                              item: item,
                              size: iconSize,
                              stylePreset: item.stylePreset,
                              smartTrim: item.smartTrim,
                              shadow: widget.controller.softShadowEnabled,
                            )
                          else
                            Image.file(candidate.file,
                                width: iconSize,
                                height: iconSize,
                                fit: BoxFit.contain,
                                cacheWidth: 96,
                                gaplessPlayback: true,
                                errorBuilder: (_, __, ___) => IconBadge(
                                      item: item,
                                      size: iconSize,
                                      stylePreset: item.stylePreset,
                                      smartTrim: item.smartTrim,
                                      shadow:
                                          widget.controller.softShadowEnabled,
                                    )),
                          SizedBox(width: compact ? 9 : 11),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                Text(item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.cardTitle()),
                                const SizedBox(height: 2),
                                Text(
                                    '${item.folder} · ${candidate?.id ?? '未匹配 · 点击选图'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.caption(color: theme.faint)),
                              ])),
                        ]),
                      );
                    });
                  }),
            ),
        ]);
      },
    );
  }
}

class _SkeuoSearch extends StatefulWidget {
  const _SkeuoSearch(
      {required this.pack, required this.initial, required this.route});
  final SkeuoPack pack;
  final String initial;
  final BuildContext route;
  @override
  State<_SkeuoSearch> createState() => _SkeuoSearchState();
}

class _SkeuoSearchState extends State<_SkeuoSearch> {
  late final _text = TextEditingController(text: widget.initial);
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final results = widget.pack.search(_text.text).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: ShapeDecoration(
            color: theme.raised,
            shape: theme.cardShape(radius: YpmTheme.controlRadius),
          ),
          child: EditableText(
            controller: _text,
            focusNode: _focus,
            autofocus: true,
            style: theme.body(),
            cursorColor: theme.accentColor,
            backgroundCursorColor: theme.raised,
            onChanged: (_) => setState(() {}),
          )),
      const SizedBox(height: 10),
      SizedBox(
          height: 220,
          child: results.isEmpty
              ? Center(child: Text('试试应用名或包名', style: theme.caption()))
              : ListView.separated(
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final icon = results[i];
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: iconAction(theme, '${icon.name} · ${icon.id}',
                          () => Navigator.pop(widget.route, icon)),
                    );
                  })),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerRight,
        child: iconAction(theme, '取消', () => Navigator.pop(widget.route)),
      ),
    ]);
  }
}

class _MenuOuterShadowPainter extends CustomPainter {
  const _MenuOuterShadowPainter({
    required this.shape,
    required this.shadows,
  });

  final ShapeBorder shape;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (shadows.isEmpty || size.isEmpty) return;
    final rect = Offset.zero & size;
    final shapePath = shape.getOuterPath(rect);
    final outsideClip = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect.inflate(40))
      ..addPath(shapePath, Offset.zero);
    canvas.save();
    canvas.clipPath(outsideClip);
    for (final s in shadows) {
      canvas.drawPath(shapePath.shift(s.offset), s.toPaint());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MenuOuterShadowPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.shadows != shadows;
}

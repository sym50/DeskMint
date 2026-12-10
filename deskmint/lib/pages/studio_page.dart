import 'dart:async';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import '../models/shortcut_item.dart';
import '../services/icon_shape.dart' show StudioStylePreset;
import '../src/rust/shortcut_scan.dart' show StudioArtwork;
import '../theme/ypm_theme.dart';
import '../widgets/bottom_navigation_inset.dart';
import '../widgets/icon_badge.dart';
import '../widgets/action_glyph.dart';
import '../widgets/icon_dialogs.dart';
import '../widgets/itunes_icon_picker.dart';
import '../widgets/tap.dart';
import '../widgets/material_panel.dart';

class StudioPage extends StatelessWidget {
  final AppController controller;
  const StudioPage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final sel = controller.selected;
    if (sel == null) return const SizedBox.shrink();
    const sources = ['iTunes', '本地图片', '提取 EXE'];
    final activeSourceTab =
        controller.sourceTab == '在线图标' ? 'iTunes' : controller.sourceTab;

    return ListView(
      padding: YpmTheme.pageHeaderPadding.copyWith(
        bottom: 24 + BottomNavigationInset.of(context),
      ),
      children: [
        Row(
          children: [
            pageBackButton(theme, controller.closeEditor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(sel.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.pageTitle()),
            ),
            iconAction(theme, '撤销',
                controller.undoStack.isEmpty ? null : controller.undo),
            const SizedBox(width: 8),
            iconAction(theme, '重做',
                controller.redoStack.isEmpty ? null : controller.redo),
          ],
        ),
        const SizedBox(height: YpmTheme.pageHeadingGap),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 660;
            final preview = MaterialPanel(
              padding: YpmTheme.panelPadding,
              shape: theme.cardShape(),
              child: DropTarget(
                onDragDone: (detail) {
                  if (detail.files.length == 1) {
                    controller.applyDroppedIcon(
                        sel.id, detail.files.single.path);
                  }
                },
                child: Column(children: [
                  FutureBuilder<StudioArtwork>(
                    key: ValueKey(sel.id),
                    future: sel.studioArtwork,
                    builder: (context, snapshot) {
                      final data = snapshot.data;
                      final loading = sel.shortcutPath != null &&
                          snapshot.connectionState != ConnectionState.done;
                      final source = sel.artworkBytes ??
                          (sel.shortcutPath == null
                              ? sel.previewPng
                              : data?.original);
                      return _StudioPreview(
                        before: data?.current.isNotEmpty == true
                            ? data!.current
                            : sel.previewPng,
                        compare: sel.shortcutPath != null,
                        preservePlate: false,
                        source: source,
                        unavailable: sel.shortcutPath != null &&
                                (source == null || source.isEmpty)
                            ? (loading ? '正在读取原始图标…' : '无法读取原始图标')
                            : null,
                        glyph: sel.glyph,
                        start: sel.bgStart,
                        end: sel.bgEnd,
                        angle: sel.angle,
                        glassLightIntensity: sel.glassLightIntensity,
                        scale: sel.scale,
                        radius: sel.radius,
                        fill: sel.fill,
                        original: sel.useOriginalArtwork,
                        stylePreset: sel.stylePreset,
                        smartTrim: sel.smartTrim,
                        shadow: controller.softShadowEnabled,
                        checkerboard: !controller.hideCheckerboard,
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      iconAction(
                          theme,
                          '导出 PNG',
                          controller.iconOperationBusy
                              ? null
                              : () => exportIcon(controller, sel, ico: false)),
                      iconAction(
                          theme,
                          '导出 ICO',
                          controller.iconOperationBusy
                              ? null
                              : () => exportIcon(controller, sel, ico: true)),
                      if (sel.shortcutPath case final path?
                          when !sel.isEdgeWebApp) ...[
                        iconAction(
                            theme,
                            controller.isExcluded(path) ? '取消排除' : '排除图标',
                            controller.iconOperationBusy
                                ? null
                                : () => controller.toggleExcluded(path)),
                        iconAction(
                            theme,
                            '还原图标',
                            controller.iconOperationBusy
                                ? null
                                : () => restoreSingleIcon(
                                    context, controller, path)),
                      ],
                    ],
                  ),
                  if (sel.isEdgeWebApp) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Edge 网页应用：应用后将在开始菜单创建自定义快捷方式，不修改系统应用包',
                      textAlign: TextAlign.center,
                      style: theme.caption(color: theme.faint),
                    ),
                  ],
                ]),
              ),
            );

            final controls = MaterialPanel(
              padding: YpmTheme.panelPadding,
              shape: theme.cardShape(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('换图来源', style: theme.fieldLabel()),
                  const SizedBox(height: 8),
                  _SourceSelector(
                    sources: sources,
                    selected: activeSourceTab,
                    reducedMotion: controller.reduceMotion,
                    onSelected: (source) {
                      controller.setSourceTab(source);
                      if (source == '提取 EXE') {
                        pickResourceArtwork(context, controller, sel.id);
                      } else if (source == '本地图片') {
                        pickLocalArtwork(controller, sel.id);
                      }
                    },
                  ),
                  if (activeSourceTab == 'iTunes') ...[
                    const SizedBox(height: 12),
                    ITunesIconPicker(
                      key: ValueKey(sel.id),
                      initialQuery: sel.name,
                      selectedArtwork: sel.artworkBytes,
                      onSelect: (bytes) =>
                          controller.previewItunesArtwork(sel.id, bytes),
                    ),
                  ],
                  Container(
                    height: 1,
                    color: theme.line,
                    margin: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  Text('风格预设', style: theme.fieldLabel()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in const [
                        StudioStylePreset.classic,
                        StudioStylePreset.liquidGlass,
                      ])
                        _StylePresetChip(
                          preset: preset,
                          selected: preset == StudioStylePreset.classic
                              ? (sel.stylePreset == StudioStylePreset.classic ||
                                  sel.stylePreset == StudioStylePreset.dark)
                              : sel.stylePreset == preset,
                          onTap: () => controller.setStylePreset(preset),
                        ),
                    ],
                  ),
                  if (sel.stylePreset != StudioStylePreset.original) ...[
                    const SizedBox(height: 6),
                    Text(
                      sel.stylePreset.description,
                      style: theme.caption(color: theme.faint),
                    ),
                  ],
                  if (!sel.useOriginalArtwork) ...[
                    Container(
                      height: 1,
                      color: theme.line,
                      margin: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    if (sel.stylePreset == StudioStylePreset.classic ||
                        sel.stylePreset == StudioStylePreset.dark) ...[
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        iconAction(theme, '渐变颜色',
                            () => editGradient(context, controller, sel)),
                        iconAction(
                            theme,
                            '交换颜色',
                            () => controller.updateSelected(
                                bgStart: sel.bgEnd,
                                bgEnd: sel.bgStart,
                                recordUndo: true)),
                        iconAction(theme, '取色',
                            () => pickArtworkColor(context, controller, sel)),
                      ]),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('渐变方向', style: theme.fieldLabel()),
                          Text('${sel.angle.round()}°', style: theme.caption()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      YpmSlider(
                        value: sel.angle,
                        min: 0,
                        max: 360,
                        detents: const [0, 45, 90, 180, 270, 360],
                        onChangeStart: controller.pushUndo,
                        onChanged: (value) =>
                            controller.updateSelected(angle: value),
                      ),
                      const SizedBox(height: 16),
                      Text('底板配色', style: theme.fieldLabel()),
                      const SizedBox(height: 10),
                      Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final preset in [
                              ...AppController.presets,
                              ...controller.portableStyles
                                  .map(StudioPreset.portable),
                            ])
                              _BasePresetChip(
                                label: preset.name,
                                selected: preset.name == '暗黑'
                                    ? sel.stylePreset == StudioStylePreset.dark
                                    : (sel.stylePreset ==
                                            StudioStylePreset.classic &&
                                        sel.bgStart == preset.bgStart &&
                                        sel.bgEnd == preset.bgEnd),
                                onTap: () => controller.applyPreset(preset),
                              ),
                          ]),
                      const SizedBox(height: 16),
                    ] else if (sel.stylePreset ==
                        StudioStylePreset.liquidGlass) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('光线折射角度', style: theme.fieldLabel()),
                          Text('${sel.angle.round()}°', style: theme.caption()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      YpmSlider(
                        value: sel.angle,
                        min: 0,
                        max: 360,
                        detents: const [0, 45, 90, 135, 180, 225, 270, 315, 360],
                        onChangeStart: controller.pushUndo,
                        onChanged: (value) =>
                            controller.updateSelected(angle: value),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('光照强度', style: theme.fieldLabel()),
                          Text('${(sel.glassLightIntensity * 100).round()}%',
                              style: theme.caption()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      YpmSlider(
                        value: sel.glassLightIntensity * 100,
                        min: 0,
                        max: 100,
                        detents: const [0, 35, 65, 100],
                        onChangeStart: controller.pushUndo,
                        onChanged: (value) => controller.updateSelected(
                            glassLightIntensity: value / 100.0),
                      ),
                      const SizedBox(height: 16),
                      Text('玻璃色调', style: theme.fieldLabel()),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (label, start, end) in const [
                            ('清透', Color(0xFFF8FAFC), Color(0xFFE2E8F0)),
                            ('冰蓝', Color(0xFFDBEAFE), Color(0xFF93C5FD)),
                            ('烟灰', Color(0xFF64748B), Color(0xFF334155)),
                            ('深邃', Color(0xFF1E2028), Color(0xFF0E1016)),
                          ])
                            iconAction(
                              theme,
                              label,
                              () => controller.updateSelected(
                                bgStart: start,
                                bgEnd: end,
                                recordUndo: true,
                              ),
                            ),
                          iconAction(theme, '玻璃着色',
                              () => editGradient(context, controller, sel)),
                          iconAction(theme, '取色',
                              () => pickArtworkColor(context, controller, sel)),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('圆角', style: theme.fieldLabel()),
                        Text('${sel.radius.round()}%', style: theme.caption()),
                      ],
                    ),
                    const SizedBox(height: 6),
                    YpmSlider(
                      value: sel.radius,
                      min: 0,
                      max: 50,
                      detents: const [0, 18, 24, 28, 50],
                      onChangeStart: controller.pushUndo,
                      onChanged: (v) => controller.updateSelected(radius: v),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('缩放', style: theme.fieldLabel()),
                        _ScaleInput(
                            value: sel.scale,
                            onCommit: (value) {
                              if (value != sel.scale) {
                                controller.updateSelected(
                                    scale: value, recordUndo: true);
                              }
                            }),
                      ],
                    ),
                    const SizedBox(height: 6),
                    YpmSlider(
                      value: sel.scale,
                      min: minIconScale,
                      max: maxIconScale,
                      detents: const [76, 100, 120],
                      onChangeStart: controller.pushUndo,
                      onChanged: (v) => controller.updateSelected(scale: v),
                    ),
                    const SizedBox(height: 14),
                    _SourceSelector(
                      sources: const ['等比', '铺满'],
                      selected: sel.fill ? '铺满' : '等比',
                      reducedMotion: controller.reduceMotion,
                      onSelected: (mode) {
                        final fillMode = mode == '铺满';
                        if (sel.fill != fillMode) {
                          controller.updateSelected(
                              fill: fillMode,
                              scale: fillMode ? 100 : null,
                              recordUndo: true);
                        }
                      },
                    ),
                  ],
                ],
              ),
            );

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 10, child: preview),
                  const SizedBox(width: 18),
                  Expanded(flex: 12, child: controls),
                ],
              );
            }
            return Column(
                children: [preview, const SizedBox(height: 16), controls]);
          },
        ),
      ],
    );
  }
}

class _SourceSelector extends StatefulWidget {
  const _SourceSelector({
    required this.sources,
    required this.selected,
    required this.reducedMotion,
    required this.onSelected,
  });

  final List<String> sources;
  final String selected;
  final bool reducedMotion;
  final ValueChanged<String> onSelected;

  @override
  State<_SourceSelector> createState() => _SourceSelectorState();
}

class _SourceSelectorState extends State<_SourceSelector> {
  int? _hovered;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final reducedMotion =
        widget.reducedMotion || MediaQuery.disableAnimationsOf(context);
    final selected = widget.sources.indexOf(widget.selected);
    final selectedIndex = selected < 0 ? 0 : selected;
    final highlight = _hovered ?? selectedIndex;
    final style = theme.buttonLabel(emphasized: true);

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: theme.ground.withValues(alpha: theme.panelOpacity),
        shape: StadiumBorder(side: BorderSide(color: theme.line)),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final segmentWidth = constraints.maxWidth / widget.sources.length;
        return MouseRegion(
          onExit: (_) => setState(() => _hovered = null),
          child: Stack(children: [
            AnimatedPositioned(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: 0,
              bottom: 0,
              left: highlight * segmentWidth,
              width: segmentWidth,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: theme.raised.withValues(alpha: theme.panelOpacity),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
            Row(children: [
              for (final (index, source) in widget.sources.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: index == selectedIndex,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _hovered = index),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onSelected(source),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Center(
                              child: Text(
                            source,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: index == selectedIndex
                                ? style.copyWith(fontWeight: FontWeight.w700)
                                : style.copyWith(color: theme.muted),
                          )),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        );
      }),
    );
  }
}

class _ScaleInput extends StatefulWidget {
  const _ScaleInput({required this.value, required this.onCommit});
  final double value;
  final ValueChanged<double> onCommit;

  @override
  State<_ScaleInput> createState() => _ScaleInputState();
}

class _ScaleInputState extends State<_ScaleInput> {
  late final _text =
      TextEditingController(text: widget.value.round().toString());
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(covariant _ScaleInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) {
      _text.text = widget.value.round().toString();
    }
  }

  void _commit() {
    final parsed =
        double.tryParse(_text.text.trim().replaceFirst(RegExp(r'%$'), ''));
    final value = parsed == null || !parsed.isFinite
        ? widget.value
        : parsed.clamp(minIconScale, maxIconScale).toDouble();
    _text.text = value.round().toString();
    // A slider value may be fractional even though the input displays whole percentages.
    if (value.round() != widget.value.round()) {
      widget.onCommit(value.roundToDouble());
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Semantics(
        label: '自定义缩放百分比，50 到 120',
        child: Container(
          width: 42 + MediaQuery.textScalerOf(context).scale(10),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
              color: theme.raised,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.line)),
          child: EditableText(
            controller: _text,
            focusNode: _focus,
            style: theme.buttonLabel(),
            cursorColor: theme.accentColor,
            backgroundCursorColor: theme.raised,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            onSubmitted: (_) => _commit(),
          ),
        ),
      ),
      const SizedBox(width: 4),
      Text('%', style: theme.caption()),
    ]);
  }
}

class _BasePresetChip extends StatelessWidget {
  const _BasePresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Tap(
        radius: 99,
        keepContrast: selected,
        normalBg: selected ? theme.accentColor : theme.raised,
        hoverBg: selected
            ? theme.accentColor.withValues(alpha: 0.88)
            : theme.hover,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        onTap: onTap,
        child: Text(
          label,
          style: theme.buttonLabel(
            color: selected ? theme.accentInk : theme.ink,
            emphasized: selected,
          ),
        ),
      ),
    );
  }
}

class _StylePresetChip extends StatelessWidget {
  const _StylePresetChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final StudioStylePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: preset.label,
      child: Tap(
        radius: 99,
        keepContrast: selected,
        normalBg: selected ? theme.accentColor : theme.raised,
        hoverBg: selected
            ? theme.accentColor.withValues(alpha: 0.88)
            : theme.hover,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        onTap: onTap,
        child: Text(
          preset.label,
          style: theme.buttonLabel(
            color: selected ? theme.accentInk : theme.ink,
            emphasized: selected,
          ),
        ),
      ),
    );
  }
}

class _StudioPreview extends StatefulWidget {
  const _StudioPreview({
    required this.before,
    required this.compare,
    required this.preservePlate,
    required this.unavailable,
    required this.source,
    required this.glyph,
    required this.start,
    required this.end,
    required this.angle,
    this.glassLightIntensity = 0.65,
    required this.scale,
    required this.radius,
    required this.fill,
    required this.original,
    required this.stylePreset,
    required this.smartTrim,
    required this.shadow,
    required this.checkerboard,
  });

  final Uint8List? source;
  final Uint8List? before;
  final bool compare;
  final bool preservePlate;
  final String? unavailable;
  final IconGlyph glyph;
  final Color start;
  final Color end;
  final double angle;
  final double glassLightIntensity;
  final double scale;
  final double radius;
  final bool fill;
  final bool original;
  final StudioStylePreset stylePreset;
  final bool smartTrim;
  final bool shadow;
  final bool checkerboard;

  Object get design => (
        source,
        glyph,
        start,
        end,
        angle,
        glassLightIntensity,
        scale,
        radius,
        fill,
        original,
        stylePreset,
        smartTrim,
        shadow,
        preservePlate,
        unavailable
      );

  @override
  State<_StudioPreview> createState() => _StudioPreviewState();
}

class _StudioPreviewState extends State<_StudioPreview> {
  Uint8List? _png;
  String? _error;
  Timer? _timer;
  bool _rendering = false;

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void didUpdateWidget(covariant _StudioPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.design != widget.design) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 55), _render);
  }

  Future<void> _render() async {
    if (_rendering || !mounted || widget.unavailable != null) return;
    _rendering = true;
    final current = widget;
    try {
      final png = await renderDesign(
        source: current.source,
        glyph: current.glyph,
        start: current.start,
        end: current.end,
        angle: current.angle,
        glassLightIntensity: current.glassLightIntensity,
        scale: current.scale,
        radius: current.radius,
        fill: current.fill,
        original: current.original,
        shadow: current.shadow,
        preservePlate: current.preservePlate,
        stylePreset: current.stylePreset,
        smartTrim: current.smartTrim,
      );
      if (mounted && current.design == widget.design) {
        setState(() {
          _png = png;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && current.design == widget.design) {
        setState(() {
          _png = null;
          _error = '$error';
        });
      }
    } finally {
      _rendering = false;
      if (mounted && current.design != widget.design) _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final png = widget.unavailable == null ? _png : null;
    final theme = YpmThemeScope.of(context);
    if (widget.compare) {
      return LayoutBuilder(builder: (context, constraints) {
        final side =
            ((constraints.maxWidth - 36) / 2).clamp(0.0, 132.0).toDouble();
        Widget tile(String label, Uint8List? bytes, String message) =>
            Column(children: [
              SizedBox.square(
                  dimension: side,
                  child: bytes == null
                      ? Center(
                          child: Text(message,
                              textAlign: TextAlign.center,
                              style: theme.caption()))
                      : ComposedIcon(
                          png: bytes,
                          size: side,
                          checkerboard: widget.checkerboard)),
              const SizedBox(height: 8),
              Text(label, style: theme.caption()),
            ]);
        return Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            tile('当前图标', widget.before, '无当前图标'),
            SizedBox(
                width: 36,
                child: Center(
                    child: ActionGlyph(ActionGlyphKind.forward,
                        color: theme.muted, size: 16))),
            tile('改后预览', png, widget.unavailable ?? _error ?? '正在生成预览…'),
          ]),
        ]);
      });
    }
    if (png == null) {
      return SizedBox(
          height: 152,
          child: Center(
              child: Text(
            _error ?? '正在生成预览…',
            style: theme.caption(),
          )));
    }
    return ComposedIcon(png: png, size: 152, checkerboard: widget.checkerboard);
  }
}

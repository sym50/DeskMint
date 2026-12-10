import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../models/background_settings.dart';
import '../models/shortcut_item.dart';
import '../services/config_service.dart';
import '../theme/ypm_theme.dart';
import 'fluid_controls.dart';
import 'icon_dialogs.dart';
import 'liquid_glass.dart';
import 'material_panel.dart';
import 'tap.dart';
import 'tool_glyph.dart';

const _supportedImageExtensions = <String>{
  'png',
  'jpg',
  'jpeg',
  'webp',
  'bmp',
};

Directory _backgroundDirectory() => Directory(
      '${DeskMintConfigService.configFile.parent.path}${Platform.pathSeparator}background',
    );

bool _isSamePath(String a, String b) {
  if (a.isEmpty || b.isEmpty) return false;
  if (Platform.isWindows) {
    return a.replaceAll('/', '\\').toLowerCase() ==
        b.replaceAll('/', '\\').toLowerCase();
  }
  return a == b;
}

class CustomBackground extends StatelessWidget {
  const CustomBackground({
    super.key,
    required this.controller,
    this.pageId,
    this.previewMode = false,
  });

  final AppController controller;
  final String? pageId;
  final bool previewMode;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    if (!controller.hasCustomBackground) {
      return ColoredBox(color: theme.ground);
    }
    if (!previewMode &&
        pageId != null &&
        !controller.shouldShowBackground(pageId!)) {
      return ColoredBox(color: theme.ground);
    }
    return _BackgroundLayer(
      path: controller.backgroundImagePath,
      fit: controller.backgroundFit,
      x: controller.backgroundX,
      y: controller.backgroundY,
      effect: controller.backgroundEffect,
      veil: controller.backgroundVeil,
      blur: controller.backgroundBlur,
      topScrim: controller.effectiveBackgroundTopScrim,
      contentVeil: previewMode ? 0.0 : controller.effectiveBackgroundContentVeil,
      previewMode: previewMode,
      cacheWidth: 1920,
      topScrimHeight: 110,
    );
  }
}

class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({
    required this.path,
    required this.fit,
    required this.x,
    required this.y,
    required this.effect,
    required this.veil,
    required this.blur,
    required this.topScrim,
    required this.contentVeil,
    required this.previewMode,
    required this.cacheWidth,
    required this.topScrimHeight,
    this.placeholderOnly = false,
  });

  final String path;
  final String fit;
  final double x;
  final double y;
  final BackgroundEffectPreset effect;
  final double veil;
  final double blur;
  final double topScrim;
  final double contentVeil;
  final bool previewMode;
  final int cacheWidth;
  final double topScrimHeight;
  final bool placeholderOnly;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    Widget wallpaper;
    if (placeholderOnly || path.isEmpty) {
      wallpaper = _PlaceholderBackdrop(theme: theme);
    } else {
      wallpaper = Image.file(
        File(path),
        fit: switch (fit) {
          'contain' => BoxFit.contain,
          'fill' => BoxFit.fill,
          _ => BoxFit.cover,
        },
        alignment: Alignment(x, y),
        cacheWidth: cacheWidth,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    if (blur > 0.1) {
      wallpaper = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: ui.TileMode.clamp,
        ),
        child: wallpaper,
      );
    }

    final clampedVeil = veil.clamp(0.0, 0.95);
    final clampedContentVeil = contentVeil.clamp(0.0, 0.95);
    final clampedTopScrim = topScrim.clamp(0.0, 0.95);

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: theme.ground),
          wallpaper,
          if (clampedVeil > 0.001)
            ColoredBox(color: theme.ground.withValues(alpha: clampedVeil)),
          if (effect == BackgroundEffectPreset.fade)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.ground.withValues(alpha: theme.dark ? 0.10 : 0.12),
                    Color.lerp(theme.ground, theme.accentColor,
                            theme.dark ? 0.08 : 0.05)!
                        .withValues(alpha: theme.dark ? 0.22 : 0.24),
                    theme.ground.withValues(alpha: theme.dark ? 0.42 : 0.44),
                  ],
                  stops: const [0.0, 0.48, 1.0],
                ),
              ),
            ),
          if (effect.topFade)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    theme.ground.withValues(alpha: 0.0),
                    theme.ground.withValues(alpha: 0.04),
                    theme.ground.withValues(alpha: 0.56),
                    theme.ground.withValues(alpha: 0.93),
                    theme.ground,
                  ],
                  stops: const [0.0, 0.30, 0.48, 0.66, 0.78],
                ),
              ),
            ),
          if (!previewMode && clampedContentVeil > 0.001)
            ColoredBox(
              color: theme.ground.withValues(alpha: clampedContentVeil),
            ),
          if (clampedTopScrim > 0.001 && topScrimHeight > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: topScrimHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      theme.ground.withValues(alpha: clampedTopScrim),
                      theme.ground.withValues(alpha: clampedTopScrim * 0.42),
                      theme.ground.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.52, 1.0],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlaceholderBackdrop extends StatelessWidget {
  const _PlaceholderBackdrop({required this.theme});

  final YpmTheme theme;

  @override
  Widget build(BuildContext context) {
    final topColor = Color.lerp(
      theme.accentColor,
      theme.dark ? const Color(0xFF1D2234) : const Color(0xFFDCEBFF),
      theme.dark ? 0.38 : 0.45,
    )!;
    final midColor = Color.lerp(
      theme.accentColor,
      theme.dark ? const Color(0xFF3A2952) : const Color(0xFFF3E4FF),
      theme.dark ? 0.58 : 0.62,
    )!;
    final bottomColor = Color.lerp(
      theme.ground,
      theme.accentColor,
      theme.dark ? 0.22 : 0.14,
    )!;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [topColor, midColor, bottomColor],
              stops: const [0.0, 0.52, 1.0],
            ),
          ),
        ),
        Positioned(
          top: -18,
          right: -12,
          width: 58,
          height: 58,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.accentColor.withValues(alpha: theme.dark ? 0.34 : 0.28),
            ),
          ),
        ),
        Positioned(
          bottom: 18,
          left: -14,
          width: 50,
          height: 50,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (theme.dark
                      ? const Color(0xFFFFFFFF)
                      : theme.accentColor)
                  .withValues(alpha: theme.dark ? 0.14 : 0.18),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> editCustomBackground(
  BuildContext context,
  AppController controller,
) {
  final reducedMotion =
      controller.reduceMotion || MediaQuery.disableAnimationsOf(context);
  final duration =
      reducedMotion ? Duration.zero : const Duration(milliseconds: 240);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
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
        child: CustomBackgroundPage(controller: controller),
      ),
      transitionsBuilder: (_, animation, __, child) => SlideTransition(
        position: animation
            .drive(CurveTween(curve: Curves.easeOutCubic))
            .drive(Tween(begin: const Offset(1, 0), end: Offset.zero)),
        child: child,
      ),
    ),
  );
}

class _GalleryEntry {
  const _GalleryEntry({
    required this.path,
    required this.managed,
  });

  final String path;
  final bool managed;
}

class CustomBackgroundPage extends StatefulWidget {
  const CustomBackgroundPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<CustomBackgroundPage> createState() => _CustomBackgroundPageState();
}

class _CustomBackgroundPageState extends State<CustomBackgroundPage> {
  AppController get controller => widget.controller;

  List<_GalleryEntry> _gallery = const [];
  double _imageAspect = 1.5;
  String _aspectLoadedPath = '';

  @override
  void initState() {
    super.initState();
    controller.addListener(_onControllerChanged);
    unawaited(_refreshGallery());
    unawaited(_loadImageAspect(controller.backgroundImagePath));
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    final activePath = controller.backgroundImagePath;
    if (activePath != _aspectLoadedPath) {
      unawaited(_loadImageAspect(activePath));
    }
  }

  Future<List<_GalleryEntry>> _scanGalleryEntries() async {
    final entries = <_GalleryEntry>[];
    final dir = _backgroundDirectory();
    try {
      if (await dir.exists()) {
        final files = <(File, DateTime)>[];
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! File) continue;
          final name = entity.path.split(RegExp(r'[\\/]+')).last;
          final dot = name.lastIndexOf('.');
          if (dot < 0 || dot == name.length - 1) continue;
          final ext = name.substring(dot + 1).toLowerCase();
          if (!_supportedImageExtensions.contains(ext)) continue;
          DateTime modified;
          try {
            modified = await entity.lastModified();
          } catch (_) {
            modified = DateTime.fromMillisecondsSinceEpoch(0);
          }
          files.add((entity, modified));
        }
        files.sort((a, b) => b.$2.compareTo(a.$2));
        for (final (file, _) in files) {
          entries.add(_GalleryEntry(path: file.path, managed: true));
        }
      }
    } catch (_) {}

    final activePath = controller.backgroundImagePath.trim();
    if (activePath.isNotEmpty &&
        !entries.any((e) => _isSamePath(e.path, activePath))) {
      try {
        if (await File(activePath).exists()) {
          entries.insert(0, _GalleryEntry(path: activePath, managed: false));
        }
      } catch (_) {}
    }
    return entries;
  }

  Future<void> _refreshGallery() async {
    final entries = await _scanGalleryEntries();
    if (!mounted) return;
    setState(() => _gallery = entries);
  }

  Future<void> _loadImageAspect(String path) async {
    _aspectLoadedPath = path;
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      if (mounted) setState(() => _imageAspect = 1.5);
      return;
    }
    try {
      final file = File(trimmed);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width > 0 && descriptor.height > 0 && mounted) {
            final ratio = descriptor.width / descriptor.height;
            if (ratio.isFinite && ratio > 0) {
              setState(() => _imageAspect = ratio);
            }
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (_) {}
  }

  Future<String?> _importNewWallpaper() async {
    final picked = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: '背景图片',
        extensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
      ),
    ]);
    if (picked == null) return null;
    final length = await picked.length();
    if (length > 24 * 1024 * 1024) {
      throw const FormatException('图片超过 24 MB 限制');
    }
    final bytes = await picked.readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        if (descriptor.width <= 0 ||
            descriptor.height <= 0 ||
            descriptor.width * descriptor.height > 40000000) {
          throw const FormatException('图片尺寸无效或过大');
        }
        final codec = await descriptor.instantiateCodec(
          targetWidth: descriptor.width.clamp(1, 1920),
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            if (mounted) {
              setState(
                () => _imageAspect = descriptor.width / descriptor.height,
              );
            }
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }

    final dir = _backgroundDirectory();
    await dir.create(recursive: true);
    final rawName = Uri.file(picked.path, windows: Platform.isWindows)
        .pathSegments
        .last;
    final dot = rawName.lastIndexOf('.');
    final ext = dot >= 0 ? rawName.substring(dot + 1).toLowerCase() : '';
    final safeExt = _supportedImageExtensions.contains(ext) ? ext : 'png';
    final targetPath =
        '${dir.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}.$safeExt';
    final copied = await File(picked.path).copy(targetPath);
    controller.setBackgroundImage(copied.path);
    DeskMintConfigService.saveNow(controller);
    await _refreshGallery();
    return copied.path;
  }

  Future<void> _deleteManagedWallpaper(_GalleryEntry entry) async {
    if (!entry.managed) return;
    if (_isSamePath(entry.path, controller.backgroundImagePath)) {
      controller.removeBackgroundImage();
      DeskMintConfigService.saveNow(controller);
    }
    try {
      final file = File(entry.path);
      await FileImage(file).evict();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
    await _refreshGallery();
  }

  Future<void> _openGalleryDialog() async {
    await _refreshGallery();
    if (!mounted) return;
    var entries = List<_GalleryEntry>.from(_gallery);
    var busy = false;
    String? error;

    await iconDialog<void>(
      context,
      '壁纸图库',
      (route, theme) => StatefulBuilder(
        builder: (dialogContext, setModalState) => AnimatedBuilder(
          animation: controller,
          builder: (_, __) {
            final currentTheme = controller.theme;
            return YpmThemeScope(
              theme: currentTheme,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entries.isEmpty
                              ? '还没有保存的壁纸'
                              : '已保存 ${entries.length} 张壁纸，点击即可切换',
                          style: currentTheme.caption(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      iconAction(
                        currentTheme,
                        busy ? '导入中…' : '添加图片',
                        busy
                            ? null
                            : () async {
                                setModalState(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  await _importNewWallpaper();
                                  entries = await _scanGalleryEntries();
                                } catch (_) {
                                  error = '无法读取图片，请选择小于 24 MB 的有效图片。';
                                } finally {
                                  if (dialogContext.mounted) {
                                    setModalState(() => busy = false);
                                  }
                                }
                              },
                        primary: true,
                        leading: ToolGlyph(
                          ToolGlyphKind.plus,
                          size: 14,
                          color: busy
                              ? currentTheme.faint
                              : currentTheme.accentInk,
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: currentTheme.caption(
                        color: currentTheme.dark
                            ? const Color(0xFFFF8A85)
                            : const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (entries.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 28,
                      ),
                      decoration: ShapeDecoration(
                        color: currentTheme.raised.withValues(alpha: 0.65),
                        shape: currentTheme.cardShape(radius: 16),
                      ),
                      child: Column(
                        children: [
                          ToolGlyph(
                            ToolGlyphKind.image,
                            size: 28,
                            color: currentTheme.muted,
                            strokeWidth: 1.6,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '点击右上角“添加图片”导入你的第一张壁纸',
                            textAlign: TextAlign.center,
                            style: currentTheme.caption(),
                          ),
                        ],
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final entry in entries)
                              _GalleryTile(
                                entry: entry,
                                selected: _isSamePath(
                                  entry.path,
                                  controller.backgroundImagePath,
                                ),
                                busy: busy,
                                onSelect: () {
                                  controller.setBackgroundImage(entry.path);
                                  DeskMintConfigService.saveNow(controller);
                                },
                                onDelete: entry.managed
                                    ? () async {
                                        setModalState(() => busy = true);
                                        await _deleteManagedWallpaper(entry);
                                        entries = await _scanGalleryEntries();
                                        if (dialogContext.mounted) {
                                          setModalState(() => busy = false);
                                        }
                                      }
                                    : null,
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
      dismissWithBackMouse: true,
    );
  }

  Future<void> _openScopeDialog() async {
    await iconDialog<void>(
      context,
      '显示页面',
      (route, theme) => AnimatedBuilder(
        animation: controller,
        builder: (_, __) {
          final currentTheme = controller.theme;
          return YpmThemeScope(
            theme: currentTheme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '选择要显示个性背景的页面，取消勾选的页面将保持纯色底色。',
                  style: currentTheme.caption(),
                ),
                const SizedBox(height: 12),
                for (final (id, label) in BackgroundScope.all) ...[
                  Builder(
                    builder: (_) {
                      final enabled = controller.backgroundPages.contains(id);
                      return Tap(
                        radius: YpmTheme.controlRadius,
                        hoverBg: currentTheme.hover,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        onTap: () =>
                            controller.setBackgroundPageEnabled(id, !enabled),
                        child: Row(
                          children: [
                            SquircleCheckbox(
                              checked: enabled,
                              activeColor: currentTheme.accentColor,
                              checkColor: currentTheme.accentInk,
                              borderColor: currentTheme.faint,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(label, style: currentTheme.rowTitle()),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: iconAction(
                    currentTheme,
                    '完成',
                    () => Navigator.pop(route),
                    primary: true,
                  ),
                ),
              ],
            ),
          );
        },
      ),
      dismissWithBackMouse: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = controller.theme;
        final hasBg = controller.hasCustomBackground;
        final topScrimAuto = controller.backgroundTopScrim == null;
        final topScrimEff = controller.effectiveBackgroundTopScrim;
        final panelOpacity = controller.backgroundPanelOpacity.clamp(0.2, 1.0);
        final navFollowCard = controller.backgroundNavOpacity == null;
        final navEff =
            (controller.backgroundNavOpacity ?? panelOpacity).clamp(0.2, 1.0);
        final contentVeilAuto = controller.backgroundContentVeil == null;
        final contentVeilEff = controller.effectiveBackgroundContentVeil;

        return YpmThemeScope(
          theme: theme,
          child: ColoredBox(
            color: theme.ground,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (hasBg)
                  RepaintBoundary(
                    child: IgnorePointer(
                      child: CustomBackground(
                        controller: controller,
                        previewMode: true,
                      ),
                    ),
                  ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: ListView(
                      padding: YpmTheme.pageHeaderPadding.copyWith(bottom: 40),
                      children: [
                        Row(
                          children: [
                            pageBackButton(theme, () => Navigator.pop(context)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                '个性背景',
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
                            ),
                          ],
                        ),
                        const SizedBox(height: YpmTheme.pageHeadingGap),
                        _section(
                          theme: theme,
                          hasBackground: hasBg,
                          title: '图片',
                          first: true,
                          rows: [
                            Tap(
                              leading: ToolGlyph(
                                ToolGlyphKind.image,
                                size: 19,
                                color: theme.muted,
                                strokeWidth: 1.75,
                              ),
                              hoverBg: theme.hover,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              onTap: _openGalleryDialog,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 38),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text('图库', style: theme.rowTitle()),
                                          if (hasBg)
                                            Text(
                                              wallpaperProfileKey(
                                                controller.backgroundImagePath,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.caption(),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    _StackedThumbnails(
                                      entries: _gallery,
                                      activePath:
                                          controller.backgroundImagePath,
                                      theme: theme,
                                    ),
                                    const SizedBox(width: 8),
                                    ToolGlyph(
                                      ToolGlyphKind.chevronRight,
                                      size: 16,
                                      color: theme.muted,
                                      strokeWidth: 1.75,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Tap(
                              hoverBg: theme.hover,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              onTap: () => controller.setBackgroundPerWallpaper(
                                !controller.backgroundPerWallpaper,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 36),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: ExcludeSemantics(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '独立保存个性设置',
                                              style: theme.rowTitle(),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '单独记忆每张壁纸的调整与效果',
                                              style: theme.caption(),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    FluidToggle(
                                      label: '独立保存个性设置',
                                      value: controller.backgroundPerWallpaper,
                                      onTap: () =>
                                          controller.setBackgroundPerWallpaper(
                                        !controller.backgroundPerWallpaper,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        _section(
                          theme: theme,
                          hasBackground: hasBg,
                          title: '效果',
                          rows: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                child: Row(
                                  children: [
                                    for (var i = 0;
                                        i <
                                            BackgroundEffectPreset
                                                .values.length;
                                        i++) ...[
                                      if (i > 0) const SizedBox(width: 10),
                                      _EffectPresetCard(
                                        preset:
                                            BackgroundEffectPreset.values[i],
                                        selected: controller.backgroundEffect ==
                                            BackgroundEffectPreset.values[i],
                                        imagePath:
                                            controller.backgroundImagePath,
                                        fit: controller.backgroundFit,
                                        x: controller.backgroundX,
                                        y: controller.backgroundY,
                                        luminance: controller
                                            .backgroundSampledLuminance,
                                        onTap: () =>
                                            controller.applyBackgroundEffect(
                                          BackgroundEffectPreset.values[i],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (hasBg)
                          _section(
                            theme: theme,
                            hasBackground: hasBg,
                            title: '取景',
                            rows: [
                              _FramingSection(
                                controller: controller,
                                imageAspect: _imageAspect,
                              ),
                            ],
                          ),
                        _section(
                          theme: theme,
                          hasBackground: hasBg,
                          title: '画面调节',
                          rows: [
                            _SliderRow(
                              label: '壁纸遮罩',
                              value: controller.backgroundVeil.clamp(0.0, 0.9),
                              min: 0.0,
                              max: 0.9,
                              readout:
                                  '${(controller.backgroundVeil * 100).round()}%',
                              onChanged: controller.setBackgroundVeil,
                            ),
                            _SliderRow(
                              label: '顶部遮罩',
                              value: topScrimEff,
                              min: 0.0,
                              max: 0.9,
                              readout: topScrimAuto
                                  ? '自动 · ${(topScrimEff * 100).round()}%'
                                  : '${(topScrimEff * 100).round()}%',
                              resetLabel: topScrimAuto ? null : '恢复自动',
                              onReset: topScrimAuto
                                  ? null
                                  : () => controller.setBackgroundTopScrim(null),
                              onChanged: controller.setBackgroundTopScrim,
                            ),
                            _SliderRow(
                              label: '模糊',
                              value:
                                  controller.backgroundBlur.clamp(0.0, 28.0),
                              min: 0.0,
                              max: 28.0,
                              readout: '${controller.backgroundBlur.round()}',
                              onChanged: controller.setBackgroundBlur,
                            ),
                          ],
                        ),
                        _section(
                          theme: theme,
                          hasBackground: hasBg,
                          title: '不透明度',
                          rows: [
                            _SliderRow(
                              label: '卡片',
                              value: panelOpacity,
                              min: 0.2,
                              max: 1.0,
                              readout: '${(panelOpacity * 100).round()}%',
                              onChanged: controller.setBackgroundPanelOpacity,
                            ),
                            _SliderRow(
                              label: '底部导航栏',
                              value: navEff,
                              min: 0.2,
                              max: 1.0,
                              readout: navFollowCard
                                  ? '跟随卡片 · ${(navEff * 100).round()}%'
                                  : '${(navEff * 100).round()}%',
                              resetLabel: navFollowCard ? null : '跟随卡片',
                              onReset: navFollowCard
                                  ? null
                                  : () =>
                                      controller.setBackgroundNavOpacity(null),
                              onChanged: controller.setBackgroundNavOpacity,
                            ),
                          ],
                        ),
                        _section(
                          theme: theme,
                          hasBackground: hasBg,
                          title: '应用范围',
                          rows: [
                            Tap(
                              leading: ToolGlyph(
                                ToolGlyphKind.layers,
                                size: 19,
                                color: theme.muted,
                                strokeWidth: 1.75,
                              ),
                              hoverBg: theme.hover,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 12,
                              ),
                              onTap: _openScopeDialog,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 34),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '显示页面',
                                        style: theme.rowTitle(),
                                      ),
                                    ),
                                    Text(
                                      '${controller.backgroundPages.length}/${BackgroundScope.all.length}',
                                      style: theme.body(color: theme.muted),
                                    ),
                                    const SizedBox(width: 8),
                                    ToolGlyph(
                                      ToolGlyphKind.chevronRight,
                                      size: 16,
                                      color: theme.muted,
                                      strokeWidth: 1.75,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            _SliderRow(
                              label: '页面遮罩',
                              subtitle: '增强内容页面的可读性',
                              value: contentVeilEff,
                              min: 0.0,
                              max: 0.9,
                              readout: contentVeilAuto
                                  ? '自动 · ${(contentVeilEff * 100).round()}%'
                                  : '${(contentVeilEff * 100).round()}%',
                              resetLabel: contentVeilAuto ? null : '恢复自动',
                              onReset: contentVeilAuto
                                  ? null
                                  : () =>
                                      controller.setBackgroundContentVeil(null),
                              onChanged: controller.setBackgroundContentVeil,
                            ),
                          ],
                        ),
                        const SizedBox(height: YpmTheme.sectionGap),
                        _BackgroundCard(
                          theme: theme,
                          child: Tap(
                            leading: ToolGlyph(
                              ToolGlyphKind.palette,
                              size: 19,
                              color: theme.muted,
                              strokeWidth: 1.75,
                            ),
                            hoverBg: theme.hover,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            onTap: () => controller.setBackgroundAdaptiveColor(
                              !controller.backgroundAdaptiveColor,
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 36),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ExcludeSemantics(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '自适应底色',
                                            style: theme.rowTitle(),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '根据壁纸颜色自动调整底色',
                                            style: theme.caption(),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  FluidToggle(
                                    label: '自适应底色',
                                    value: controller.backgroundAdaptiveColor,
                                    onTap: () =>
                                        controller.setBackgroundAdaptiveColor(
                                      !controller.backgroundAdaptiveColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (hasBg) ...[
                          const SizedBox(height: YpmTheme.sectionGap),
                          _RemoveWallpaperButton(
                            theme: theme,
                            onTap: () {
                              controller.removeBackgroundImage();
                              DeskMintConfigService.saveNow(controller);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _section({
    required YpmTheme theme,
    required bool hasBackground,
    required String title,
    required List<Widget> rows,
    bool first = false,
  }) {
    final label = hasBackground
        ? Align(
            alignment: Alignment.centerLeft,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: theme.surface.withValues(alpha: theme.dark ? 0.68 : 0.80),
                shape: StadiumBorder(side: BorderSide(color: theme.line)),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
                child: Text(title, style: theme.sectionTitle()),
              ),
            ),
          )
        : Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Text(title, style: theme.sectionTitle()),
          );

    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : YpmTheme.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: label,
          ),
          _BackgroundCard(
            theme: theme,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: 1,
                      color: theme.hairline,
                      margin: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundCard extends StatelessWidget {
  const _BackgroundCard({
    required this.theme,
    required this.child,
  });

  final YpmTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = theme.groupedCardShape();
    return ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: MaterialPanel(
        shape: shape,
        child: child,
      ),
    );
  }
}

class _StackedThumbnails extends StatelessWidget {
  const _StackedThumbnails({
    required this.entries,
    required this.activePath,
    required this.theme,
  });

  final List<_GalleryEntry> entries;
  final String activePath;
  final YpmTheme theme;

  @override
  Widget build(BuildContext context) {
    final paths = <String>[];
    if (activePath.isNotEmpty) paths.add(activePath);
    for (final entry in entries) {
      if (!paths.any((p) => _isSamePath(p, entry.path))) {
        paths.add(entry.path);
      }
      if (paths.length >= 3) break;
    }

    if (paths.isEmpty) {
      return Text('未选择', style: theme.body(color: theme.muted));
    }

    const thumbSize = 28.0;
    const overlap = 11.0;
    final totalWidth = thumbSize + (paths.length - 1) * (thumbSize - overlap);
    return SizedBox(
      width: totalWidth,
      height: thumbSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = paths.length - 1; i >= 0; i--)
            Positioned(
              right: i * (thumbSize - overlap),
              top: 0,
              width: thumbSize,
              height: thumbSize,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: i == 0 ? theme.accentColor : theme.surface,
                    width: i == 0 ? 1.5 : 1.5,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6.5),
                    child: Image.file(
                      File(paths[i]),
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) =>
                          ColoredBox(color: theme.raised),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GalleryTile extends StatefulWidget {
  const _GalleryTile({
    required this.entry,
    required this.selected,
    required this.busy,
    required this.onSelect,
    this.onDelete,
  });

  final _GalleryEntry entry;
  final bool selected;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback? onDelete;

  @override
  State<_GalleryTile> createState() => _GalleryTileState();
}

class _GalleryTileState extends State<_GalleryTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    return MouseRegion(
      cursor: widget.busy ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.busy ? null : widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 112,
          height: 82,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.selected
                  ? theme.accentColor
                  : (_hovered ? theme.lineStrong : theme.line),
              width: widget.selected ? 2.2 : 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: theme.raised),
                Image.file(
                  File(widget.entry.path),
                  fit: BoxFit.cover,
                  cacheWidth: 280,
                  gaplessPlayback: true,
                  errorBuilder: (_, __, ___) => Center(
                    child: ToolGlyph(
                      ToolGlyphKind.image,
                      size: 20,
                      color: theme.muted,
                    ),
                  ),
                ),
                if (widget.selected)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: theme.accentColor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: ToolGlyph(
                          ToolGlyphKind.check,
                          size: 13,
                          color: theme.accentInk,
                          strokeWidth: 2.3,
                        ),
                      ),
                    ),
                  ),
                if (widget.onDelete != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Semantics(
                      button: true,
                      label: '删除壁纸',
                      child: MouseRegion(
                        cursor: widget.busy
                            ? MouseCursor.defer
                            : SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: widget.busy ? null : widget.onDelete,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: const Color(0xB8000000),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0x38FFFFFF),
                                width: 0.8,
                              ),
                            ),
                            child: const Center(
                              child: ToolGlyph(
                                ToolGlyphKind.trash,
                                size: 12,
                                color: Color(0xFFFFFFFF),
                                strokeWidth: 1.9,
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
        ),
      ),
    );
  }
}

class _EffectPresetCard extends StatefulWidget {
  const _EffectPresetCard({
    required this.preset,
    required this.selected,
    required this.imagePath,
    required this.fit,
    required this.x,
    required this.y,
    required this.luminance,
    required this.onTap,
  });

  final BackgroundEffectPreset preset;
  final bool selected;
  final String imagePath;
  final String fit;
  final double x;
  final double y;
  final double luminance;
  final VoidCallback onTap;

  @override
  State<_EffectPresetCard> createState() => _EffectPresetCardState();
}

class _EffectPresetCardState extends State<_EffectPresetCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final preset = widget.preset;
    final previewBlur = (preset.blurSigma * 0.35).clamp(0.0, 9.0);
    final topScrim = autoTopScrimFor(widget.luminance, theme.dark);
    final mockBarColor = theme.surface.withValues(alpha: preset.panelOpacity);
    final mockLineColor = theme.ink.withValues(alpha: 0.24);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: preset.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: SizedBox(
            width: 80,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 80,
                  height: 112,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: widget.selected
                          ? theme.accentColor
                          : (_hovered ? theme.lineStrong : theme.line),
                      width: widget.selected ? 2.2 : 1.0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _BackgroundLayer(
                          path: widget.imagePath,
                          fit: widget.fit,
                          x: widget.x,
                          y: widget.y,
                          effect: preset,
                          veil: preset.veil,
                          blur: previewBlur,
                          topScrim: topScrim,
                          contentVeil: 0.0,
                          previewMode: true,
                          cacheWidth: 240,
                          topScrimHeight: 26,
                          placeholderOnly: widget.imagePath.isEmpty,
                        ),
                        // Tiny mockup chrome bars
                        Padding(
                          padding: const EdgeInsets.fromLTRB(7, 10, 7, 7),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  width: 24,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: theme.ink.withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Container(
                                height: 22,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: mockBarColor,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: theme.line,
                                    width: 0.5,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 3,
                                      decoration: BoxDecoration(
                                        color: mockLineColor,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      width: 18,
                                      height: 2.5,
                                      decoration: BoxDecoration(
                                        color: mockLineColor.withValues(
                                          alpha: 0.55,
                                        ),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                height: 14,
                                decoration: BoxDecoration(
                                  color: mockBarColor,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: theme.line,
                                    width: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Center(
                                child: Container(
                                  width: 42,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: mockBarColor,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: theme.lineStrong,
                                      width: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  preset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.caption(
                    color: widget.selected ? theme.accentColor : theme.muted,
                    weight:
                        widget.selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FramingSection extends StatelessWidget {
  const _FramingSection({
    required this.controller,
    required this.imageAspect,
  });

  final AppController controller;
  final double imageAspect;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final windowSize = MediaQuery.sizeOf(context);
    final ratio = (windowSize.width / windowSize.height).clamp(0.70, 1.38);
    final viewportHeight = ratio < 1.0 ? 210.0 : 172.0;
    final viewportWidth = (viewportHeight * ratio).clamp(146.0, 238.0);
    final canDrag = controller.backgroundFit == 'cover';
    final isOffset = controller.backgroundX.abs() > 0.01 ||
        controller.backgroundY.abs() > 0.01;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        children: [
          Center(
            child: SizedBox(
              width: viewportWidth,
              height: viewportHeight,
              child: MouseRegion(
                cursor: canDrag
                    ? SystemMouseCursors.grab
                    : MouseCursor.defer,
                child: GestureDetector(
                  onPanUpdate: !canDrag
                      ? null
                      : (event) {
                          final overflowX =
                              (viewportHeight * imageAspect - viewportWidth)
                                  .clamp(0.0, double.infinity);
                          final overflowY =
                              (viewportWidth / imageAspect - viewportHeight)
                                  .clamp(0.0, double.infinity);
                          final nx = (controller.backgroundX -
                                  2 *
                                      event.delta.dx /
                                      (overflowX > 1
                                          ? overflowX
                                          : viewportWidth))
                              .clamp(-1.0, 1.0);
                          final ny = (controller.backgroundY -
                                  2 *
                                      event.delta.dy /
                                      (overflowY > 1
                                          ? overflowY
                                          : viewportHeight))
                              .clamp(-1.0, 1.0);
                          controller.setBackgroundFraming(nx, ny);
                        },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: theme.lineStrong, width: 1.2),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(1.5),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16.5),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _BackgroundLayer(
                              path: controller.backgroundImagePath,
                              fit: controller.backgroundFit,
                              x: controller.backgroundX,
                              y: controller.backgroundY,
                              effect: controller.backgroundEffect,
                              veil: controller.backgroundVeil * 0.5,
                              blur: (controller.backgroundBlur * 0.25)
                                  .clamp(0.0, 6.0),
                              topScrim: 0.0,
                              contentVeil: 0.0,
                              previewMode: true,
                              cacheWidth: 640,
                              topScrimHeight: 0,
                            ),
                            // Subtle viewfinder corner guides
                            IgnorePointer(
                              child: CustomPaint(
                                painter: _ViewfinderPainter(
                                  color: const Color(0xAAFFFFFF),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Text(
                canDrag ? '拖动选框调整取景' : '切换为“铺满裁切”可拖动调整取景',
                style: theme.caption(),
              ),
              if (isOffset)
                Tap(
                  radius: 99,
                  normalBg: theme.raised,
                  hoverBg: theme.hover,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  onTap: () => controller.setBackgroundFraming(0.0, 0.0),
                  child: Text(
                    '居中重置',
                    style: theme.caption(
                      color: theme.accentColor,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, label) in const [
                ('cover', '铺满裁切'),
                ('contain', '完整显示'),
                ('fill', '拉伸填充'),
              ])
                Semantics(
                  button: true,
                  selected: controller.backgroundFit == value,
                  child: Tap(
                    radius: 99,
                    keepContrast: controller.backgroundFit == value,
                    normalBg: controller.backgroundFit == value
                        ? theme.accentColor
                        : theme.raised,
                    hoverBg: controller.backgroundFit == value
                        ? theme.accentColor.withValues(alpha: 0.88)
                        : theme.hover,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    onTap: () => controller.setBackgroundFit(value),
                    child: Text(
                      label,
                      style: theme.caption(
                        color: controller.backgroundFit == value
                            ? theme.accentInk
                            : theme.ink,
                        weight: controller.backgroundFit == value
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    const inset = 12.0;
    const leg = 14.0;

    // Top-left
    canvas.drawLine(
      const Offset(inset, inset + leg),
      const Offset(inset, inset),
      paint,
    );
    canvas.drawLine(
      const Offset(inset, inset),
      const Offset(inset + leg, inset),
      paint,
    );
    // Top-right
    canvas.drawLine(
      Offset(size.width - inset - leg, inset),
      Offset(size.width - inset, inset),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - inset, inset),
      Offset(size.width - inset, inset + leg),
      paint,
    );
    // Bottom-left
    canvas.drawLine(
      Offset(inset, size.height - inset - leg),
      Offset(inset, size.height - inset),
      paint,
    );
    canvas.drawLine(
      Offset(inset, size.height - inset),
      Offset(inset + leg, size.height - inset),
      paint,
    );
    // Bottom-right
    canvas.drawLine(
      Offset(size.width - inset - leg, size.height - inset),
      Offset(size.width - inset, size.height - inset),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - inset, size.height - inset - leg),
      Offset(size.width - inset, size.height - inset),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ViewfinderPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.readout,
    required this.onChanged,
    this.subtitle,
    this.resetLabel,
    this.onReset,
  });

  final String label;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final String readout;
  final String? resetLabel;
  final VoidCallback? onReset;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = YpmThemeScope.of(context);
    final readoutWidget = onReset != null
        ? wrapGlassTooltip(
            context,
            theme,
            '点击${resetLabel ?? '恢复自动'}',
            Semantics(
              button: true,
              label: '$label $readout ${resetLabel ?? '恢复自动'}',
              child: Tap(
                radius: 99,
                normalBg: theme.accentSoft,
                hoverBg: theme.accentColor.withValues(alpha: 0.24),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                onTap: onReset,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      readout,
                      style: theme.caption(
                        color: theme.accentColor,
                        weight: FontWeight.w600,
                      ),
                    ),
                    if (resetLabel != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        '· $resetLabel',
                        style: theme.caption(
                          color: theme.accentColor,
                          weight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        : Text(
            readout,
            style: theme.caption(color: theme.muted, weight: FontWeight.w600),
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.rowTitle()),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: theme.caption()),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              readoutWidget,
            ],
          ),
          const SizedBox(height: 8),
          YpmSlider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _RemoveWallpaperButton extends StatelessWidget {
  const _RemoveWallpaperButton({
    required this.theme,
    required this.onTap,
  });

  final YpmTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dangerColor =
        theme.dark ? const Color(0xFFFF8A85) : const Color(0xFFDC2626);
    final shape = StadiumBorder(
      side: BorderSide(color: dangerColor.withValues(alpha: 0.28)),
    );
    return Center(
      child: Semantics(
        button: true,
        label: '移除壁纸',
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape),
          child: MaterialPanel(
            shape: shape,
            child: Tap(
              radius: 99,
              hoverBg: dangerColor.withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onTap: onTap,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ToolGlyph(
                    ToolGlyphKind.trash,
                    size: 16,
                    color: dangerColor,
                    strokeWidth: 1.85,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '移除壁纸',
                    style: theme.buttonLabel(
                      color: dangerColor,
                      emphasized: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

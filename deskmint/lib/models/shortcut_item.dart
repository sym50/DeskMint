import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter/widgets.dart';

import 'background_settings.dart';
import '../services/config_service.dart';
import '../services/icon_shape.dart';
import '../services/shortcut_library.dart';
import '../src/rust/icon_actions.dart';
import '../src/rust/shortcut_scan.dart';
import '../widgets/icon_badge.dart' show renderIcon;
import '../theme/ypm_theme.dart';
import '../utils/search_matcher.dart';

const minIconScale = 50.0;
const maxIconScale = 120.0;

enum ShortcutStatus { custom, systemDefault, broken }

enum NavPage { library, iconPack, guard, settings }

const shortcutLocations = ['桌面', '开始菜单', '任务栏', '全部'];

bool isInternetShortcutPath(String path) =>
    path.trim().toLowerCase().endsWith('.url');

bool isEdgeWebAppPath(String path) =>
    path.trim().toLowerCase().startsWith('edge-pwa://');

bool isSupportedShortcutPath(String path) {
  final lower = path.trim().toLowerCase();
  return lower.endsWith('.lnk') ||
      lower.endsWith('.url') ||
      lower.startsWith('edge-pwa://');
}

typedef IconChange = ({
  String location,
  String action,
  String name,
  String? path
});

enum IconGlyph {
  code,
  music,
  terminal,
  doc,
  bolt,
  shield,
  spark,
  camera,
  folder
}

class StudioPreset {
  final String name;
  final Color bgStart;
  final Color bgEnd;
  final double angle;
  final double radius;
  final double scale;

  const StudioPreset({
    required this.name,
    required this.bgStart,
    required this.bgEnd,
    this.angle = 135,
    required this.radius,
    this.scale = 76,
  });

  factory StudioPreset.portable(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    final base = data['base'] as String;
    final parts = base.split(':');
    Color parseColor(String hex) =>
        Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
    final first = base.startsWith('linear:') || base.startsWith('custom:')
        ? parseColor(parts[1])
        : const Color(0xFFFFFFFF);
    return StudioPreset(
      name: data['name'] as String,
      bgStart: first,
      bgEnd: base.startsWith('linear:') ? parseColor(parts[2]) : first,
      angle:
          base.startsWith('linear:') ? (90 - double.parse(parts[3])) % 360 : 90,
      scale: ((data['glyph_scale'] as num) * 100)
          .clamp(minIconScale, maxIconScale)
          .toDouble(),
      radius: ((data['icon_radius'] as num) * 100).clamp(0.0, 50.0).toDouble(),
    );
  }

  static String encode(String name, ShortcutItem item) {
    String hex(Color color) => color.toARGB32().toRadixString(16).substring(2);
    return jsonEncode({
      'name': name,
      'base':
          'linear:#${hex(item.bgStart)}:#${hex(item.bgEnd)}:${(90 - item.angle) % 360}',
      'glyph_scale': item.scale / 100,
      'icon_radius': item.radius / 100,
      'base_size': 1,
      'base_exponent': 5.2,
    });
  }
}

class ShortcutItem {
  final String id;
  final String name;
  final String folder;
  final String? shortcutPath;
  final String? launchIdentity;
  final String? folderPath;
  final Uint8List? previewPng;
  Future<StudioArtwork>? _studioArtwork;
  Uint8List? artworkBytes;
  ShortcutStatus status;
  IconGlyph glyph;
  Color bgStart;
  Color bgEnd;
  double angle;
  double glassLightIntensity;
  double radius;
  double scale;
  bool fill;
  bool useOriginalArtwork;
  StudioStylePreset stylePreset;
  bool smartTrim;
  bool autoEdgeFitted = false;
  bool manuallyEdited = false;

  ShortcutItem({
    required this.id,
    required this.name,
    required this.folder,
    this.shortcutPath,
    this.launchIdentity,
    this.folderPath,
    this.previewPng,
    required this.status,
    required this.glyph,
    required this.bgStart,
    required this.bgEnd,
    this.angle = 135,
    this.glassLightIntensity = 0.65,
    this.radius = 24,
    this.scale = 76,
    this.fill = false,
    bool useOriginalArtwork = false,
    StudioStylePreset stylePreset = StudioStylePreset.classic,
    this.smartTrim = false,
  })  : stylePreset =
            useOriginalArtwork ? StudioStylePreset.original : stylePreset,
        useOriginalArtwork =
            useOriginalArtwork || stylePreset == StudioStylePreset.original;

  bool get isInternetShortcut =>
      shortcutPath != null && isInternetShortcutPath(shortcutPath!);

  bool get isEdgeWebApp =>
      shortcutPath != null && isEdgeWebAppPath(shortcutPath!);

  Future<StudioArtwork>? get studioArtwork => shortcutPath == null
      ? null
      : _studioArtwork ??= _loadStudioArtwork(shortcutPath!);

  Future<StudioArtwork> _loadStudioArtwork(String path) async {
    await ShortcutLibrary.initialize();
    return readStudioArtwork(path: path);
  }

  void reloadStudioArtwork() => _studioArtwork = null;

  Map<String, dynamic> snapshotState() => {
        'glyph': glyph,
        'artworkBytes': artworkBytes,
        'bgStart': bgStart,
        'bgEnd': bgEnd,
        'radius': radius,
        'angle': angle,
        'glassLightIntensity': glassLightIntensity,
        'scale': scale,
        'fill': fill,
        'useOriginalArtwork': useOriginalArtwork,
        'stylePreset': stylePreset,
        'smartTrim': smartTrim,
      };

  void restoreState(Map<String, dynamic> s) {
    glyph = s['glyph'] as IconGlyph;
    artworkBytes = s['artworkBytes'] as Uint8List?;
    bgStart = s['bgStart'] as Color;
    bgEnd = s['bgEnd'] as Color;
    radius = s['radius'] as double;
    angle = s['angle'] as double? ?? angle;
    glassLightIntensity =
        (s['glassLightIntensity'] as double? ?? 0.65).clamp(0.0, 1.0).toDouble();
    scale = s['scale'] as double;
    fill = s['fill'] as bool? ?? false;
    final restoredPreset = s['stylePreset'] as StudioStylePreset?;
    final restoredOriginal = s['useOriginalArtwork'] as bool?;
    if (restoredPreset != null) {
      stylePreset = restoredPreset;
      useOriginalArtwork = restoredPreset == StudioStylePreset.original;
    } else {
      final orig = restoredOriginal ?? false;
      useOriginalArtwork = orig;
      stylePreset =
          orig ? StudioStylePreset.original : StudioStylePreset.classic;
    }
    smartTrim = s['smartTrim'] as bool? ?? false;
  }
}

class AppController extends ChangeNotifier {
  static const int maxCustomAccentSwatches = 12;

  PrismPalette palette = PrismPalette.obsidianDark;
  YpmAccent accent = YpmAccent.sky;
  int? customAccentArgb;
  bool useDynamicWallpaperAccent = false;
  List<int> customAccentSwatches = [];
  AccentStyle accentStyle = AccentStyle.vibrant;
  LiquidGlassLevel liquidGlass = LiquidGlassLevel.ultra;
  bool sidebarBlur = true;
  bool fadeWorkspace = false;
  bool roundedRail = false;
  double themeTextScale = 1;
  bool followSystemTextScale = true;
  double systemTextScale = 1;

  void setAccentStyle(AccentStyle style) {
    if (accentStyle == style) return;
    accentStyle = style;
    notifyListeners();
  }

  void setLiquidGlass(LiquidGlassLevel level) {
    if (liquidGlass == level) return;
    liquidGlass = level;
    notifyListeners();
  }

  void toggleSidebarBlur() {
    sidebarBlur = !sidebarBlur;
    notifyListeners();
  }

  double get effectiveTextScale =>
      followSystemTextScale ? systemTextScale : themeTextScale;

  void setFollowSystemTextScale(bool follow) {
    if (followSystemTextScale == follow) return;
    followSystemTextScale = follow;
    notifyListeners();
  }

  void toggleFadeWorkspace() {
    fadeWorkspace = !fadeWorkspace;
    notifyListeners();
  }

  void toggleRoundedRail() {
    roundedRail = !roundedRail;
    notifyListeners();
  }

  void setThemeTextScale(double scale) {
    final rounded = (scale.clamp(.9, 1.2) * 100).round() / 100.0;
    if (themeTextScale == rounded) return;
    themeTextScale = rounded;
    notifyListeners();
  }

  bool softShadowEnabled = true;
  bool reduceMotion = false;
  AppearanceMode appearanceMode = AppearanceMode.dark;
  bool systemDark = true;
  bool pureBlack = false;

  void setAppearanceMode(AppearanceMode mode) {
    appearanceMode = mode;
    notifyListeners();
  }

  void togglePureBlack() {
    pureBlack = !pureBlack;
    notifyListeners();
  }

  int librarySearchRequest = 0;
  int librarySearchHandled = 0;
  String backgroundImagePath = '';
  String backgroundFit = 'cover';
  double backgroundX = 0;
  double backgroundY = 0;
  double backgroundVeil = .55;
  double backgroundPanelOpacity = 1;
  BackgroundEffectPreset backgroundEffect = BackgroundEffectPreset.clear;
  double backgroundBlur = 0.0;
  double? backgroundTopScrim;
  double? backgroundNavOpacity;
  double? backgroundContentVeil;
  bool backgroundAdaptiveColor = true;
  Color? backgroundAdaptiveTint;
  double backgroundSampledLuminance = 0.5;
  bool backgroundPerWallpaper = false;
  Set<String> backgroundPages = BackgroundScope.defaultIds.toSet();
  Map<String, BackgroundProfile> backgroundProfiles = {};
  int _backgroundSampleRevision = 0;

  bool get hasCustomBackground => backgroundImagePath.isNotEmpty;

  bool shouldShowBackground(String pageId) =>
      hasCustomBackground && backgroundPages.contains(pageId);

  double get effectiveBackgroundTopScrim =>
      (backgroundTopScrim ?? autoTopScrimFor(backgroundSampledLuminance, dark))
          .clamp(0.0, 0.9);

  double get effectiveBackgroundContentVeil => (backgroundContentVeil ??
          autoContentVeilFor(backgroundSampledLuminance, dark))
      .clamp(0.0, 0.9);

  double get effectiveBackgroundNavOpacity => hasCustomBackground
      ? (backgroundNavOpacity ?? backgroundPanelOpacity).clamp(0.2, 1.0)
      : 1.0;

  BackgroundProfile _snapshotBackgroundProfile() => BackgroundProfile(
        effect: backgroundEffect,
        fit: backgroundFit,
        x: backgroundX,
        y: backgroundY,
        veil: backgroundVeil,
        topScrim: backgroundTopScrim,
        blur: backgroundBlur,
        panelOpacity: backgroundPanelOpacity.clamp(0.2, 1.0),
        navOpacity: backgroundNavOpacity,
        contentVeil: backgroundContentVeil,
        adaptiveColor: backgroundAdaptiveColor,
      );

  void _restoreBackgroundProfile(BackgroundProfile profile) {
    backgroundEffect = profile.effect;
    backgroundFit = profile.fit;
    backgroundX = profile.x.clamp(-1.0, 1.0);
    backgroundY = profile.y.clamp(-1.0, 1.0);
    backgroundVeil = profile.veil.clamp(0.0, 0.9);
    backgroundTopScrim = profile.topScrim?.clamp(0.0, 0.9);
    backgroundBlur = profile.blur.clamp(0.0, 28.0);
    backgroundPanelOpacity = profile.panelOpacity.clamp(0.2, 1.0);
    backgroundNavOpacity = profile.navOpacity?.clamp(0.2, 1.0);
    backgroundContentVeil = profile.contentVeil?.clamp(0.0, 0.9);
    backgroundAdaptiveColor = profile.adaptiveColor;
  }

  void _saveActiveBackgroundProfileIfEnabled() {
    if (!backgroundPerWallpaper) return;
    final key = wallpaperProfileKey(backgroundImagePath);
    if (key.isEmpty) return;
    backgroundProfiles[key] = _snapshotBackgroundProfile();
  }

  void setBackground(String path, String fit, double x, double y, double veil,
      {double panelOpacity = 1}) {
    final pathChanged = backgroundImagePath != path;
    backgroundImagePath = path;
    backgroundFit = fit == 'contain' || fit == 'fill' ? fit : 'cover';
    backgroundX = x.isFinite ? x.clamp(-1.0, 1.0) : 0.0;
    backgroundY = y.isFinite ? y.clamp(-1.0, 1.0) : 0.0;
    backgroundVeil = veil.isFinite ? veil.clamp(0.0, 0.9) : 0.55;
    backgroundPanelOpacity =
        panelOpacity.isFinite ? panelOpacity.clamp(0.0, 1.0) : 1.0;
    if (path.isEmpty) {
      _backgroundSampleRevision++;
      backgroundAdaptiveTint = null;
      backgroundSampledLuminance = 0.5;
    } else {
      _saveActiveBackgroundProfileIfEnabled();
      if (pathChanged) {
        unawaited(refreshBackgroundMetrics());
      }
    }
    notifyListeners();
  }

  void applyBackgroundEffect(BackgroundEffectPreset preset) {
    backgroundEffect = preset;
    backgroundVeil = preset.veil;
    backgroundTopScrim = preset.topScrim;
    backgroundBlur = preset.blurSigma;
    backgroundPanelOpacity = preset.panelOpacity;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundImage(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      removeBackgroundImage();
      return;
    }
    final changed = backgroundImagePath != trimmed;
    if (changed && backgroundImagePath.isNotEmpty) {
      _saveActiveBackgroundProfileIfEnabled();
    }
    backgroundImagePath = trimmed;
    final key = wallpaperProfileKey(trimmed);
    final saved = backgroundPerWallpaper ? backgroundProfiles[key] : null;
    if (saved != null) {
      _restoreBackgroundProfile(saved);
    } else {
      if (changed) {
        backgroundX = 0.0;
        backgroundY = 0.0;
      }
      _saveActiveBackgroundProfileIfEnabled();
    }
    if (changed) {
      backgroundAdaptiveTint = null;
      backgroundSampledLuminance = 0.5;
    }
    notifyListeners();
    unawaited(refreshBackgroundMetrics());
  }

  void removeBackgroundImage() {
    if (backgroundImagePath.isEmpty &&
        backgroundAdaptiveTint == null &&
        backgroundSampledLuminance == 0.5) {
      return;
    }
    _saveActiveBackgroundProfileIfEnabled();
    _backgroundSampleRevision++;
    backgroundImagePath = '';
    backgroundAdaptiveTint = null;
    backgroundSampledLuminance = 0.5;
    notifyListeners();
  }

  void setBackgroundFit(String fit) {
    final normalized = fit == 'contain' || fit == 'fill' ? fit : 'cover';
    if (backgroundFit == normalized) return;
    backgroundFit = normalized;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundFraming(double x, double y) {
    final nx = x.isFinite ? x.clamp(-1.0, 1.0) : backgroundX;
    final ny = y.isFinite ? y.clamp(-1.0, 1.0) : backgroundY;
    if (backgroundX == nx && backgroundY == ny) return;
    backgroundX = nx;
    backgroundY = ny;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundVeil(double value) {
    if (!value.isFinite) return;
    final clamped = value.clamp(0.0, 0.9);
    if (backgroundVeil == clamped) return;
    backgroundVeil = clamped;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundTopScrim(double? value) {
    final next =
        value == null ? null : (value.isFinite ? value.clamp(0.0, 0.9) : null);
    if (backgroundTopScrim == next) return;
    backgroundTopScrim = next;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundBlur(double value) {
    if (!value.isFinite) return;
    final clamped = value.clamp(0.0, 28.0);
    if (backgroundBlur == clamped) return;
    backgroundBlur = clamped;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundPanelOpacity(double value) {
    if (!value.isFinite) return;
    final clamped = value.clamp(0.2, 1.0);
    if (backgroundPanelOpacity == clamped) return;
    backgroundPanelOpacity = clamped;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundNavOpacity(double? value) {
    final next =
        value == null ? null : (value.isFinite ? value.clamp(0.2, 1.0) : null);
    if (backgroundNavOpacity == next) return;
    backgroundNavOpacity = next;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundContentVeil(double? value) {
    final next =
        value == null ? null : (value.isFinite ? value.clamp(0.0, 0.9) : null);
    if (backgroundContentVeil == next) return;
    backgroundContentVeil = next;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
  }

  void setBackgroundAdaptiveColor(bool value) {
    if (backgroundAdaptiveColor == value) return;
    backgroundAdaptiveColor = value;
    _saveActiveBackgroundProfileIfEnabled();
    notifyListeners();
    if (value && hasCustomBackground && backgroundAdaptiveTint == null) {
      unawaited(refreshBackgroundMetrics());
    }
  }

  void setBackgroundPerWallpaper(bool value) {
    if (backgroundPerWallpaper == value) return;
    backgroundPerWallpaper = value;
    if (value) {
      _saveActiveBackgroundProfileIfEnabled();
    }
    notifyListeners();
  }

  void setBackgroundPageEnabled(String pageId, bool enabled) {
    if (!BackgroundScope.validIds.contains(pageId)) return;
    final changed =
        enabled ? backgroundPages.add(pageId) : backgroundPages.remove(pageId);
    if (!changed) return;
    notifyListeners();
  }

  Future<void> refreshBackgroundMetrics() async {
    final revision = ++_backgroundSampleRevision;
    final path = backgroundImagePath.trim();
    if (path.isEmpty) {
      if (!_disposed &&
          (backgroundAdaptiveTint != null ||
              backgroundSampledLuminance != 0.5)) {
        backgroundAdaptiveTint = null;
        backgroundSampledLuminance = 0.5;
        notifyListeners();
      }
      return;
    }
    final metrics = await sampleWallpaperMetrics(path);
    if (_disposed ||
        revision != _backgroundSampleRevision ||
        backgroundImagePath.trim() != path) {
      return;
    }
    if (metrics == null) return;
    final changed = backgroundAdaptiveTint != metrics.tint ||
        (backgroundSampledLuminance - metrics.luminance).abs() > 0.001;
    backgroundAdaptiveTint = metrics.tint;
    backgroundSampledLuminance = metrics.luminance;
    if (changed) notifyListeners();
  }

  String customFontFamily = '';
  String customFontFilePath = '';
  int fontRevision = 0;
  static final Set<String> _loadedCustomFontFamilies = <String>{};

  NavPage activePage = NavPage.library;
  String? editingId; // 非空时在图标库内直接进入极简编辑视图

  // 无痕自动核心开关
  bool removeShortcutArrow = true;
  bool removeUacShield = true;
  bool launchAtStartup = false;
  bool autoElevateOnStartup = true;
  bool isAdmin = false;
  bool pendingAdminPrompt = false;
  bool autoRestoreOnUpgrade = false;
  bool autoCleanBrokenShortcuts = false;
  bool followSystemThemeIcons = true;
  bool autoHotRefreshTaskbar = true;
  bool hideCheckerboard = false;
  List<String> portableStyles = [];
  final Set<String> excludedShortcuts = {};
  final Set<String> missingTargets = {};
  bool onlyMissingTargets = false;
  bool get hasTargetCheck => missingTargets.isNotEmpty || onlyMissingTargets;
  String searchQuery = '';
  String folderFilter = '桌面';
  bool batchMode = false;
  bool syncStartMenu = false;
  bool createMissingStartMenu = false;
  final Set<String> batchSelectedIds = <String>{};

  String sourceTab = 'iTunes';
  String? toastMessage;
  int guardHistoryRevision = 0;

  final List<Map<String, dynamic>> undoStack = [];
  final List<Map<String, dynamic>> redoStack = [];

  static const presets = <StudioPreset>[
    StudioPreset(
        name: '纯白',
        bgStart: Color(0xFFFFFFFF),
        bgEnd: Color(0xFFFFFFFF),
        radius: 24),
    StudioPreset(
        name: '柔白',
        bgStart: Color(0xFFF8FAFC),
        bgEnd: Color(0xFFE2E8F0),
        radius: 22),
    StudioPreset(
        name: '暗黑',
        bgStart: Color(0xFF23262F),
        bgEnd: Color(0xFF111318),
        radius: 24),
    StudioPreset(
        name: '纯黑',
        bgStart: Color(0xFF000000),
        bgEnd: Color(0xFF000000),
        radius: 24),
  ];

  final List<ShortcutItem> shortcuts = [];
  final ShortcutItem standaloneIcon = ShortcutItem(
      id: 'studio',
      name: '独立图标制作',
      folder: '',
      status: ShortcutStatus.systemDefault,
      glyph: IconGlyph.spark,
      bgStart: const Color(0xFF10B981),
      bgEnd: const Color(0xFF0D9488));
  final Map<String, String> _shortcutFolders = {};
  List<String> get shortcutFolders =>
      List.unmodifiable(_shortcutFolders.values);
  bool iconOperationBusy = false;
  bool _guardianBusy = false;
  bool get guardRunning => _guardianBusy;
  bool shortcutLoading = true;
  bool shortcutScanFailed = false;
  bool shortcutScanComplete = false;
  List<String> shortcutScanFailedDirs = const [];
  List<String> shortcutScannedRoots = const [];
  int _scanRevision = 0;
  bool _disposed = false;

  bool get dark => switch (appearanceMode) {
        AppearanceMode.system => systemDark,
        AppearanceMode.light => false,
        AppearanceMode.dark => true,
      };
  bool get showDock =>
      batchMode || editingId != null && editingId != standaloneIcon.id;

  Color? get effectiveCustomAccentColor {
    if (useDynamicWallpaperAccent &&
        hasCustomBackground &&
        backgroundAdaptiveTint != null) {
      return backgroundAdaptiveTint;
    }
    final argb = customAccentArgb;
    if (argb != null) {
      return Color(argb | 0xFF000000);
    }
    return null;
  }

  YpmTheme get theme => YpmTheme(
        palette: dark
            ? (palette.isDark ? palette : PrismPalette.obsidianDark)
            : (!palette.isDark ? palette : PrismPalette.daylightCrystal),
        pureBlack: pureBlack,
        panelOpacity:
            hasCustomBackground ? backgroundPanelOpacity.clamp(0.2, 1.0) : 1,
        navOpacity: effectiveBackgroundNavOpacity,
        adaptiveGroundTint: (hasCustomBackground && backgroundAdaptiveColor)
            ? backgroundAdaptiveTint
            : null,
        accent: accent,
        customAccentColor: effectiveCustomAccentColor,
        accentStyle: accentStyle,
        liquidGlass: liquidGlass,
        scene: reduceMotion
            ? VisualScenePreset.silentEco
            : VisualScenePreset.fullVisuals,
        fontFamily: customFontFamily.trim().isEmpty ? null : customFontFamily,
        fontRevision: fontRevision,
      );

  static String fontFamilyForFile(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final stem = name
        .replaceFirst(RegExp(r'\.[^.]+$'), '')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final safeStem = stem.isEmpty ? 'Custom' : stem;
    final hash = path.toLowerCase().hashCode.toUnsigned(32).toRadixString(16);
    return 'DeskMintFont_${safeStem}_$hash';
  }

  Future<bool> loadFontFile(String path, {bool persist = true}) async {
    final file = File(path);
    if (!await file.exists()) return false;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 32 * 1024 * 1024) return false;
    final family = fontFamilyForFile(path);
    if (!_loadedCustomFontFamilies.contains(family)) {
      final loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      _loadedCustomFontFamilies.add(family);
    }
    if (_disposed) return false;
    customFontFamily = family;
    customFontFilePath = path;
    fontRevision++;
    if (persist) {
      DeskMintConfigService.saveNow(this);
      showToast('已应用自定义字体文件');
    }
    notifyListeners();
    return true;
  }

  Future<void> restoreSavedFontFile() async {
    final path = customFontFilePath.trim();
    if (path.isEmpty) return;
    final expectedFamily = fontFamilyForFile(path);
    if (_loadedCustomFontFamilies.contains(expectedFamily) &&
        customFontFamily == expectedFamily) {
      return;
    }
    try {
      final ok = await loadFontFile(path, persist: false);
      if (!ok && !_disposed) {
        customFontFilePath = '';
        customFontFamily = '';
        fontRevision++;
        notifyListeners();
      }
    } catch (_) {
      if (!_disposed) {
        customFontFilePath = '';
        customFontFamily = '';
        fontRevision++;
        notifyListeners();
      }
    }
  }

  void setFontFamily(String family, {bool persist = true}) {
    final trimmed = family.trim();
    customFontFamily = trimmed;
    customFontFilePath = '';
    fontRevision++;
    if (persist) {
      DeskMintConfigService.saveNow(this);
    }
    notifyListeners();
    if (persist) {
      showToast(trimmed.isEmpty ? '已恢复默认字体' : '已切换字体为 $trimmed');
    }
  }

  void resetFont() => setFontFamily('');

  ShortcutItem? get selected {
    final id = editingId;
    if (id == standaloneIcon.id) return standaloneIcon;
    if (id == null) return shortcuts.firstOrNull;
    return shortcuts.where((item) => item.id == id).firstOrNull;
  }

  Future<IconReport> manageResidue(String action,
      {bool allowWhileLoading = false}) async {
    await ShortcutLibrary.initialize();
    final paths = shortcuts
        .map((item) => item.shortcutPath)
        .nonNulls
        .where((path) => !isEdgeWebAppPath(path))
        .toSet();
    final scanComplete = shortcutScanComplete &&
        !shortcutScanFailed &&
        (allowWhileLoading || !shortcutLoading);
    return recoverIcons(
      action: action,
      value: jsonEncode({
        'paths': paths.toList(),
        'scan_complete': scanComplete,
        'failed_dirs': shortcutScanFailedDirs,
        'scanned_roots': shortcutScannedRoots,
      }),
      excluded: [],
    );
  }

  Future<int> _recycleBrokenPaths() async {
    final candidates = shortcuts
        .map((item) => item.shortcutPath)
        .nonNulls
        .where((path) => !isEdgeWebAppPath(path) && !isExcluded(path))
        .toSet()
        .toList();
    if (candidates.isEmpty) return 0;
    await ShortcutLibrary.initialize();
    final missing = await missingShortcutTargets(paths: candidates);
    if (_disposed || missing.isEmpty) return 0;
    final report = await recoverIcons(
      action: 'recycle_missing',
      value: jsonEncode(missing),
      excluded: [],
    );
    return report.succeeded;
  }

  void toggleAutoCleanBroken() {
    autoCleanBrokenShortcuts = !autoCleanBrokenShortcuts;
    DeskMintConfigService.saveNow(this);
    notifyListeners();
    if (autoCleanBrokenShortcuts) {
      showToast('已开启自动清理失效快捷方式');
      unawaited(autoCleanBrokenNow());
    } else {
      showToast('已关闭自动清理失效快捷方式');
    }
  }

  Future<void> autoCleanBrokenNow() => runIconOperation(() async {
        if (!autoCleanBrokenShortcuts ||
            shortcutLoading ||
            shortcutScanFailed) {
          return;
        }
        final removed = await _recycleBrokenPaths();
        if (_disposed || removed == 0) return;
        await refreshShortcuts(allowAutoClean: false);
        if (!_disposed) {
          showToast('已自动清理 $removed 个失效快捷方式（可在回收站找回）');
        }
      });

  Future<void> refreshShortcuts({bool allowAutoClean = true}) async {
    final revision = ++_scanRevision;
    shortcutLoading = true;
    shortcutScanFailed = false;
    shortcutScanComplete = false;
    shortcutScanFailedDirs = const [];
    shortcutScannedRoots = const [];
    notifyListeners();

    try {
      final scan = await ShortcutLibrary.scanReport(shortcutFolders);
      if (_disposed || revision != _scanRevision) return;

      shortcutScanComplete = scan.complete && scan.failedDirs.isEmpty;
      shortcutScanFailedDirs = List.unmodifiable(scan.failedDirs);
      shortcutScannedRoots = List.unmodifiable(scan.scannedRoots);

      final previous = {for (final item in shortcuts) item.id: item};
      shortcuts.removeWhere((item) => item.shortcutPath != null);
      for (final entry in scan.shortcuts) {
        final id = '${entry.folder}:${entry.lnkPath.toLowerCase()}';
        final item = ShortcutItem(
          id: id,
          name: entry.name,
          folder: entry.folder,
          shortcutPath: entry.lnkPath,
          launchIdentity: entry.launchIdentity,
          previewPng: entry.previewPng.isEmpty ? null : entry.previewPng,
          status: entry.isBroken
              ? ShortcutStatus.broken
              : entry.isCustomized
                  ? ShortcutStatus.custom
                  : ShortcutStatus.systemDefault,
          glyph: IconGlyph.doc,
          bgStart: const Color(0xFFFFFFFF),
          bgEnd: const Color(0xFFFFFFFF),
        );
        final oldItem = previous[id];
        if (oldItem != null) item.restoreState(oldItem.snapshotState());
        shortcuts.add(item);
      }

      final ids = shortcuts.map((item) => item.id).toSet();
      batchSelectedIds.retainAll(ids);
      if (allowAutoClean && autoCleanBrokenShortcuts && !iconOperationBusy) {
        try {
          final removed = await _recycleBrokenPaths();
          if (_disposed || revision != _scanRevision) return;
          if (removed > 0) {
            showToast('已自动清理 $removed 个失效快捷方式（可在回收站找回）');
            await refreshShortcuts(allowAutoClean: false);
            return;
          }
        } catch (error) {
          debugPrint('DeskMint auto clean broken: $error');
        }
      }
      try {
        await manageResidue('residue_auto', allowWhileLoading: true);
      } catch (error) {
        debugPrint('DeskMint residue check: $error');
      }
      if (_disposed || revision != _scanRevision) return;

      missingTargets.removeWhere((path) =>
          !shortcuts.any((item) => item.shortcutPath?.toLowerCase() == path));
      if (editingId != null &&
          editingId != standaloneIcon.id &&
          !ids.contains(editingId)) {
        editingId = null;
        undoStack.clear();
        redoStack.clear();
      }
    } catch (error) {
      if (_disposed || revision != _scanRevision) return;
      debugPrint('DeskMint shortcut scan: $error');
      shortcutScanFailed = true;
      shortcutScanComplete = false;
    } finally {
      if (!_disposed && revision == _scanRevision) {
        shortcutLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  List<ShortcutItem> get filteredShortcuts => shortcuts.where((item) {
        if (onlyMissingTargets) {
          return missingTargets.contains(item.shortcutPath?.toLowerCase());
        }
        final matchFolder = folderFilter == '全部' || item.folder == folderFilter;
        final matchSearch = searchQuery.isEmpty ||
            SmartSearchMatcher.matches(item.name, searchQuery);
        return matchFolder && matchSearch;
      }).toList();

  void setPage(NavPage page) {
    activePage = page;
    if (page != NavPage.library) {
      editingId = null;
      undoStack.clear();
      redoStack.clear();
      batchMode = false;
      batchSelectedIds.clear();
    }
    notifyListeners();
  }

  void openEditor(String id) {
    editingId = id;
    syncStartMenu = false;
    final item = selected;
    item?.reloadStudioArtwork();
    undoStack.clear();
    redoStack.clear();
    notifyListeners();
    if (item != null &&
        item.shortcutPath != null &&
        !item.autoEdgeFitted &&
        !item.manuallyEdited &&
        item.artworkBytes == null) {
      unawaited(_autoFitInitialIcon(item));
    }
  }

  Future<void> _autoFitInitialIcon(ShortcutItem item) async {
    try {
      Uint8List? bytes;
      if (item.shortcutPath != null) {
        bytes = (await item.studioArtwork)?.original;
      }
      bytes = (bytes != null && bytes.isNotEmpty) ? bytes : item.previewPng;
      final fit = await computeAutoEdgeFit(bytes);
      if (_disposed || item.manuallyEdited) return;
      item.autoEdgeFitted = true;
      if (fit != null) {
        item
          ..scale = fit.scale
          ..radius = fit.radius
          ..fill = fit.fill;
        notifyListeners();
      }
    } catch (_) {}
  }

  void openStandaloneStudio() => openEditor(standaloneIcon.id);

  void closeEditor() {
    editingId = null;
    syncStartMenu = false;
    undoStack.clear();
    redoStack.clear();
    notifyListeners();
  }

  void focusLibrarySearch() {
    onlyMissingTargets = false;
    activePage = NavPage.library;
    librarySearchRequest++;
    closeEditor();
  }

  void setSyncStartMenu(bool enabled) {
    syncStartMenu = enabled;
    notifyListeners();
  }

  void toggleCreateMissingStartMenu() {
    createMissingStartMenu = !createMissingStartMenu;
    notifyListeners();
  }

  bool canCreateStartMenu(ShortcutItem item) =>
      createMissingStartMenu &&
      item.folder == '桌面' &&
      item.shortcutPath != null &&
      !item.isInternetShortcut &&
      !item.isEdgeWebApp &&
      item.launchIdentity != null &&
      !item.launchIdentity!.startsWith('app:');

  String startMenuUnavailableMessage(ShortcutItem item) =>
      item.launchIdentity?.startsWith('app:') == true
          ? '商店应用的开始菜单入口由 Windows 管理，无法通过快捷方式同步。'
          : '未找到对应项。可在设置中开启缺少时创建。';

  bool canSyncStartMenu(ShortcutItem item) =>
      startMenuPeers(item).isNotEmpty || canCreateStartMenu(item);

  Future<IconReport?> writeIconRequests(List<IconWrite> requests,
      {bool sync = false,
      required Future<bool> Function(List<IconChange>) confirm}) async {
    final requested = {for (final request in requests) request.shortcut};
    final sources = <String>[];
    final identities = <String>{};
    if (sync) {
      for (final item in shortcuts) {
        if (requested.contains(item.shortcutPath) &&
            canCreateStartMenu(item) &&
            startMenuPeers(item).isEmpty &&
            identities.add(item.launchIdentity!)) {
          sources.add(item.shortcutPath!);
        }
      }
      addStartMenuWrites(requests);
    }
    final byPath = {for (final item in shortcuts) item.shortcutPath: item};
    final copies = sources.isEmpty
        ? <StartMenuCopy>[]
        : await previewStartMenuCopies(
            sources: sources,
            occupied: requests.map((r) => r.shortcut).toList());
    final planned = requests.map((r) => r.shortcut).toSet();
    final created =
        copies.map((copy) => byPath[copy.source]?.launchIdentity).toSet();
    final rows = <IconChange>[
      for (final request in requests)
        (
          location: byPath[request.shortcut]?.folder ?? '其他',
          action: '更新',
          name: byPath[request.shortcut]?.name ??
              File(request.shortcut).uri.pathSegments.last,
          path: request.shortcut
        ),
      for (final copy in copies)
        (
          location: '开始菜单',
          action: '新建',
          name: File(copy.destination).uri.pathSegments.last,
          path: copy.destination
        ),
      for (final path in requested)
        if (byPath[path] case final ShortcutItem item)
          if (item.folder == '桌面') ...[
            if (sync &&
                (item.launchIdentity == null ||
                    !created.contains(item.launchIdentity)) &&
                !startMenuPeers(item)
                    .any((peer) => planned.contains(peer.shortcutPath)))
              (location: '开始菜单', action: '未匹配', name: item.name, path: null),
          ],
    ];
    if (_disposed || !await confirm(rows) || _disposed) return null;
    return applyIconPlan(
        request: ApplyPlanRequest(
            icons: requests,
            copies: copies,
            syncStartMenu: sync,
            refreshTaskbar: false,
            confirmed: true));
  }

  Iterable<ShortcutItem> startMenuPeers(ShortcutItem item) =>
      _linkedShortcuts(item, '开始菜单');

  Iterable<ShortcutItem> _linkedShortcuts(ShortcutItem item, String folder) {
    final identity = item.launchIdentity;
    if (item.folder != '桌面' || identity == null) return const [];
    return shortcuts.where((peer) =>
        peer.folder == folder &&
        peer.launchIdentity == identity &&
        peer.shortcutPath != null &&
        peer.status != ShortcutStatus.broken);
  }

  void addStartMenuWrites(List<IconWrite> requests) =>
      _addLinkedWrites(requests, startMenuPeers);

  void _addLinkedWrites(List<IconWrite> requests,
      Iterable<ShortcutItem> Function(ShortcutItem) peers) {
    String key(String path) => path.replaceAll('/', '\\').toLowerCase();
    final explicit = {
      for (final request in requests) key(request.shortcut): request
    };
    final linked = <String, IconWrite>{};
    final conflicts = <String>{};
    for (final item in shortcuts) {
      final request = explicit[key(item.shortcutPath ?? '')];
      if (request == null) continue;
      for (final peer in peers(item)) {
        final path = peer.shortcutPath!;
        final id = key(path);
        if (explicit.containsKey(id) || conflicts.contains(id)) continue;
        final previous = linked[id];
        if (previous != null && !listEquals(previous.png, request.png)) {
          linked.remove(id);
          conflicts.add(id);
        } else {
          linked[id] = IconWrite(shortcut: path, png: request.png);
        }
      }
    }
    requests.addAll(linked.values);
  }

  void toggleDark() {
    appearanceMode = dark ? AppearanceMode.light : AppearanceMode.dark;
    notifyListeners();
  }

  void setPalette(PrismPalette p) {
    palette = p;
    appearanceMode = p.isDark ? AppearanceMode.dark : AppearanceMode.light;
    notifyListeners();
  }

  void selectPresetAccent(YpmAccent value) {
    accent = value;
    customAccentArgb = null;
    useDynamicWallpaperAccent = false;
    notifyListeners();
  }

  void setAccent(YpmAccent a) => selectPresetAccent(a);

  void selectCustomAccent(Color color, {bool saveToSwatches = true}) {
    final argb = color.toARGB32() | 0xFF000000;
    customAccentArgb = argb;
    useDynamicWallpaperAccent = false;
    if (saveToSwatches && !customAccentSwatches.contains(argb)) {
      final updated = [...customAccentSwatches, argb];
      customAccentSwatches = updated.length > maxCustomAccentSwatches
          ? updated.sublist(updated.length - maxCustomAccentSwatches)
          : updated;
    }
    notifyListeners();
  }

  void removeCustomAccentSwatch(int argb) {
    final normalized = argb | 0xFF000000;
    final beforeLen = customAccentSwatches.length;
    customAccentSwatches = customAccentSwatches
        .where((c) => c != argb && (c | 0xFF000000) != normalized)
        .toList();
    var changed = customAccentSwatches.length != beforeLen;
    if (customAccentArgb != null &&
        (customAccentArgb == argb ||
            (customAccentArgb! | 0xFF000000) == normalized)) {
      customAccentArgb = null;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void selectDynamicWallpaperAccent() {
    useDynamicWallpaperAccent = true;
    customAccentArgb = null;
    notifyListeners();
    if (hasCustomBackground) {
      unawaited(refreshBackgroundMetrics());
    }
  }

  void resetThemeAccent() {
    useDynamicWallpaperAccent = false;
    customAccentArgb = null;
    accent = YpmAccent.sky;
    accentStyle = AccentStyle.vibrant;
    notifyListeners();
  }

  void toggleSoftShadow() {
    softShadowEnabled = !softShadowEnabled;
    notifyListeners();
  }

  void toggleReduceMotion() {
    reduceMotion = !reduceMotion;
    notifyListeners();
  }

  void restoreShortcutFolders(Iterable<String> paths, {bool replace = false}) {
    if (replace) {
      _shortcutFolders.clear();
      shortcuts.removeWhere((item) => item.id.startsWith('folder:'));
    }
    for (final path in paths) {
      _registerShortcutFolder(path);
    }
  }

  String? _registerShortcutFolder(String path) {
    final folder = Directory(path);
    if (!folder.isAbsolute) return null;
    final normalized = folder.uri.normalizePath();
    final key = normalized
        .toFilePath()
        .replaceAll(String.fromCharCode(92), '/')
        .replaceFirst(RegExp(r'/+$'), '')
        .toLowerCase();
    final id = 'folder:$key';
    if (_shortcutFolders.containsKey(id)) return id;
    _shortcutFolders[id] = folder.path;
    final name =
        normalized.pathSegments.where((part) => part.isNotEmpty).lastOrNull ??
            folder.path;
    shortcuts.insert(
      0,
      ShortcutItem(
        id: id,
        name: name.isEmpty ? folder.path : name,
        folder: '文件夹',
        folderPath: folder.path,
        status: ShortcutStatus.systemDefault,
        glyph: IconGlyph.folder,
        bgStart: const Color(0xFF10B981),
        bgEnd: const Color(0xFF0D9488),
        radius: 24,
      ),
    );
    return id;
  }

  void addDroppedFolder(String folderPath) {
    final previousCount = _shortcutFolders.length;
    final id = _registerShortcutFolder(folderPath);
    if (id == null) return;
    final added = _shortcutFolders.length != previousCount;
    if (added) DeskMintConfigService.saveNow(this);
    folderFilter = '全部';
    openEditor(id);
    if (added && _scanRevision > 0) refreshShortcuts();
  }

  void setSearch(String q) {
    searchQuery = q;
    notifyListeners();
  }

  void setFolderFilter(String folder) {
    folderFilter = folder;
    notifyListeners();
  }

  void applyDroppedIcon(String id, String filePath) {
    loadArtwork(id, () => readIconImage(path: filePath));
  }

  Future<void> loadArtwork(String id, Future<Uint8List> Function() read) async {
    await runIconOperation(() async {
      await ShortcutLibrary.initialize();
      final bytes = await read();
      if (_disposed ||
          bytes.isEmpty ||
          (id != standaloneIcon.id &&
              !shortcuts.any((item) => item.id == id))) {
        return;
      }
      if (editingId != id) openEditor(id);
      previewItunesArtwork(id, bytes);
    });
  }

  Future<void> runIconOperation(Future<void> Function() operation) async {
    if (iconOperationBusy || _disposed) return;
    iconOperationBusy = true;
    notifyListeners();
    try {
      await operation();
    } catch (error) {
      if (!_disposed) {
        final msg = '$error';
        if (msg.contains('需要管理员权限') && !isAdmin) {
          pendingAdminPrompt = true;
        }
        showToast(msg);
      }
    } finally {
      iconOperationBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> commitIcons(
          {bool batch = false,
          required Future<bool> Function(List<IconChange>) confirm}) =>
      runIconOperation(() async {
        final sync = syncStartMenu;
        final items = batch
            ? shortcuts
                .where((item) => batchSelectedIds.contains(item.id))
                .toList()
            : [if (editingId != null && selected != null) selected!];
        final folder = batch ? null : items.firstOrNull;
        if (folder != null && folder.folderPath != null) {
          if (!await confirm([
                (
                  location: '文件夹',
                  action: '更新',
                  name: folder.name,
                  path: folder.folderPath
                )
              ]) ||
              _disposed) {
            return;
          }
          await ShortcutLibrary.initialize();
          await writeFolderIcon(
              path: folder.folderPath!,
              png: await renderIcon(
                folder,
                shadow: softShadowEnabled,
                stylePreset: folder.stylePreset,
                smartTrim: folder.smartTrim,
              ));
          if (!_disposed) showToast('文件夹图标已应用');
          return;
        }
        final targets =
            items.where((item) => item.shortcutPath != null).toList();
        if (targets.isEmpty) {
          showToast('请选择要应用图标的 Windows 快捷方式');
          return;
        }
        await ShortcutLibrary.initialize();
        final requests = <IconWrite>[];
        final writtenItems = <ShortcutItem>[];
        var rounded = 0;
        var preserved = 0;
        for (final item in targets) {
          final smart = batch && item.artworkBytes == null;
          Uint8List? source;
          if (smart) {
            try {
              source = await readShortcutArtwork(path: item.shortcutPath!);
            } catch (_) {
              // An inaccessible or stale shortcut is left untouched.
            }
            final shape = await classifyIcon(source);
            if (_disposed) return;
            if (shape == IconShape.roundedPlate) {
              rounded++;
              continue;
            }
            if (shape == IconShape.preserve) {
              preserved++;
              continue;
            }
          }
          final preview = ShortcutItem(
            id: item.id,
            name: item.name,
            folder: item.folder,
            previewPng: source ?? item.previewPng,
            status: item.status,
            glyph: item.glyph,
            bgStart: item.bgStart,
            bgEnd: item.bgEnd,
            angle: item.angle,
          )..restoreState(item.snapshotState());
          if (smart) {
            preview.useOriginalArtwork = true;
            preview.stylePreset = StudioStylePreset.original;
          }
          final renderTarget = batch ? preview : item;
          requests.add(IconWrite(
              shortcut: item.shortcutPath!,
              png: await renderIcon(
                renderTarget,
                shadow: softShadowEnabled,
                stylePreset: renderTarget.stylePreset,
                smartTrim: renderTarget.smartTrim,
              )));
          writtenItems.add(item);
        }
        final report = requests.isEmpty
            ? const IconReport(
                succeeded: 0, skipped: 0, errors: [], writtenShortcuts: [])
            : await writeIconRequests(requests, sync: sync, confirm: confirm);
        if (report == null) return;
        if (_disposed) return;
        if (report.errors.isEmpty) {
          for (final item in writtenItems) {
            item.artworkBytes = null;
          }
        }
        if (report.errors.isEmpty) {
          if (batch) {
            batchMode = false;
            batchSelectedIds.clear();
          } else if (editingId == targets.single.id) {
            closeEditor();
          }
        }
        await finishIconOperation(report, '应用',
            rounded: rounded, preserved: preserved);
      });

  static String formatIconOperationSummary(
    IconReport report,
    String verb, {
    int rounded = 0,
    int preserved = 0,
  }) {
    final skipped = report.skipped + rounded + preserved;
    return '$verb成功 ${report.succeeded} 项，已跳过 $skipped 项'
        '${rounded == 0 ? '' : ' · 已有圆角 $rounded'}'
        '${preserved == 0 ? '' : ' · 保留原生或无法确认 $preserved'}'
        '${report.errors.isEmpty ? '' : '，失败 ${report.errors.length} 项 · ${report.errors.first}'}';
  }

  Future<void> finishIconOperation(IconReport report, String verb,
      {int rounded = 0, int preserved = 0}) async {
    if (_disposed) return;
    if (report.succeeded > 0) await refreshShortcuts();
    if (_disposed) return;
    if (report.errors.any((e) => e.contains('需要管理员权限')) && !isAdmin) {
      pendingAdminPrompt = true;
      notifyListeners();
    }
    showToast(formatIconOperationSummary(
      report,
      verb,
      rounded: rounded,
      preserved: preserved,
    ));
  }

  void enterBatchMode() {
    onlyMissingTargets = false;
    activePage = NavPage.library;
    editingId = null;
    undoStack.clear();
    redoStack.clear();
    batchMode = true;
    syncStartMenu = false;
    batchSelectedIds.clear();
    notifyListeners();
  }

  void toggleBatchMode() {
    batchMode = !batchMode;
    syncStartMenu = false;
    if (!batchMode) batchSelectedIds.clear();
    notifyListeners();
  }

  void toggleBatchItem(String id) {
    if (batchSelectedIds.contains(id)) {
      batchSelectedIds.remove(id);
    } else {
      batchSelectedIds.add(id);
    }
    notifyListeners();
  }

  void applyBatchPreset(StudioPreset p) {
    if (batchSelectedIds.isEmpty) {
      showToast('请先选择要套用风格的项目');
      return;
    }
    final targets = batchSelectedIds;
    for (final item in shortcuts) {
      if (targets.contains(item.id)) {
        item
          ..bgStart = p.bgStart
          ..bgEnd = p.bgEnd
          ..radius = p.radius;
      }
    }
    showToast('已更新 ${targets.length} 个项目的预览');
    batchMode = false;
    batchSelectedIds.clear();
    notifyListeners();
  }

  void pushUndo() {
    final item = selected;
    if (item == null) return;
    undoStack.add(item.snapshotState());
    if (undoStack.length > 20) undoStack.removeAt(0);
    redoStack.clear();
  }

  void applyPreset(StudioPreset p) {
    final item = selected;
    if (item == null) return;
    item.manuallyEdited = true;
    pushUndo();
    item
      ..bgStart = p.bgStart
      ..bgEnd = p.bgEnd
      ..radius = p.radius
      ..angle = p.angle
      ..scale = p.scale
      ..useOriginalArtwork = false
      ..stylePreset = p.name == '暗黑'
          ? StudioStylePreset.dark
          : StudioStylePreset.classic;
    notifyListeners();
  }

  void updateSelected({
    Color? bgStart,
    Color? bgEnd,
    double? radius,
    double? angle,
    double? glassLightIntensity,
    double? scale,
    bool? fill,
    IconGlyph? glyph,
    bool recordUndo = false,
  }) {
    final item = selected;
    if (item == null) return;
    item.manuallyEdited = true;
    if (recordUndo) pushUndo();
    if (bgStart != null) {
      item.bgStart = bgStart;
      if (item.stylePreset == StudioStylePreset.dark) {
        item.stylePreset = StudioStylePreset.classic;
      }
    }
    if (bgEnd != null) {
      item.bgEnd = bgEnd;
      if (item.stylePreset == StudioStylePreset.dark) {
        item.stylePreset = StudioStylePreset.classic;
      }
    }
    if (radius != null) item.radius = radius;
    if (angle != null) item.angle = angle;
    if (glassLightIntensity != null && glassLightIntensity.isFinite) {
      item.glassLightIntensity = glassLightIntensity.clamp(0.0, 1.0).toDouble();
    }
    if (scale != null && scale.isFinite) {
      item.scale = scale.clamp(minIconScale, maxIconScale).toDouble();
    }
    if (fill != null) item.fill = fill;
    if (glyph != null) item.glyph = glyph;
    notifyListeners();
  }

  void undo() {
    final item = selected;
    if (item == null || undoStack.isEmpty) return;
    redoStack.add(item.snapshotState());
    item.restoreState(undoStack.removeLast());
    notifyListeners();
  }

  void redo() {
    final item = selected;
    if (item == null || redoStack.isEmpty) return;
    undoStack.add(item.snapshotState());
    item.restoreState(redoStack.removeLast());
    notifyListeners();
  }

  void previewItunesArtwork(String shortcutId, Uint8List bytes) {
    final item = selected;
    if (editingId != shortcutId || item == null || bytes.isEmpty) return;
    pushUndo();
    item.artworkBytes = bytes;
    item.useOriginalArtwork = true;
    item.stylePreset = StudioStylePreset.original;
    notifyListeners();
  }

  void setOriginalArtwork(bool enabled) {
    final item = selected;
    if (item == null) return;
    final targetPreset = enabled
        ? StudioStylePreset.original
        : (item.stylePreset == StudioStylePreset.original
            ? StudioStylePreset.classic
            : item.stylePreset);
    if (item.useOriginalArtwork == enabled &&
        item.stylePreset == targetPreset) {
      return;
    }
    pushUndo();
    item.useOriginalArtwork = enabled;
    item.stylePreset = targetPreset;
    notifyListeners();
  }

  void setStylePreset(StudioStylePreset preset) {
    final item = selected;
    if (item == null) return;
    final orig = preset == StudioStylePreset.original;
    if (item.stylePreset == preset && item.useOriginalArtwork == orig) return;
    pushUndo();
    item.stylePreset = preset;
    item.useOriginalArtwork = orig;
    notifyListeners();
  }

  void toggleSmartTrim() {
    final item = selected;
    if (item == null) return;
    item.manuallyEdited = true;
    pushUndo();
    item.smartTrim = !item.smartTrim;
    notifyListeners();
  }

  void setSmartTrim(bool enabled) {
    final item = selected;
    if (item == null || item.smartTrim == enabled) return;
    pushUndo();
    item.smartTrim = enabled;
    notifyListeners();
  }

  void setSourceTab(String tab) {
    sourceTab = tab == '在线图标' ? 'iTunes' : tab;
    notifyListeners();
  }

  void toggleCheckerboard() {
    hideCheckerboard = !hideCheckerboard;
    notifyListeners();
  }

  void toggleMissingFilter() {
    onlyMissingTargets = !onlyMissingTargets;
    notifyListeners();
  }

  bool isExcluded(String path) => excludedShortcuts.any((entry) =>
      entry.replaceAll('/', '\\').toLowerCase() ==
      path.replaceAll('/', '\\').toLowerCase());

  void toggleExcluded(String path) {
    if (isExcluded(path)) {
      excludedShortcuts.removeWhere((entry) =>
          entry.replaceAll('/', '\\').toLowerCase() ==
          path.replaceAll('/', '\\').toLowerCase());
    } else {
      excludedShortcuts.add(path);
    }
    DeskMintConfigService.saveNow(this);
    notifyListeners();
  }

  Future<bool> checkTargets() async {
    var completed = false;
    await runIconOperation(() async {
      await ShortcutLibrary.initialize();
      final paths = shortcuts
          .map((item) => item.shortcutPath)
          .nonNulls
          .where((path) => !isEdgeWebAppPath(path))
          .toList();
      final missing = await missingShortcutTargets(paths: paths);
      if (_disposed) return;
      missingTargets
        ..clear()
        ..addAll(missing.map((path) => path.toLowerCase()));
      completed = true;
    });
    return completed;
  }

  void toggleAutoElevate() {
    autoElevateOnStartup = !autoElevateOnStartup;
    DeskMintConfigService.saveNow(this);
    notifyListeners();
    showToast(autoElevateOnStartup ? '下次启动将自动请求管理员权限' : '已关闭启动时自动提权');
  }

  void dismissAdminPrompt() {
    if (!pendingAdminPrompt) return;
    pendingAdminPrompt = false;
    notifyListeners();
  }

  Future<void> restartElevated() => runIconOperation(() async {
        await ShortcutLibrary.initialize();
        if (await administratorStatus()) {
          isAdmin = true;
          showToast('当前已使用管理员权限');
          return;
        }
        DeskMintConfigService.saveNow(this);
        await startAsAdministrator(executable: Platform.resolvedExecutable);
        exit(0);
      });

  Future<void> toggleLaunchAtStartup() => runIconOperation(() async {
        const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
        final enabled = !launchAtStartup;
        final result = await Process.run(
            'reg.exe',
            enabled
                ? [
                    'add',
                    key,
                    '/v',
                    'DeskMint',
                    '/t',
                    'REG_SZ',
                    '/d',
                    '"${Platform.resolvedExecutable}" --minimized',
                    '/f'
                  ]
                : ['delete', key, '/v', 'DeskMint', '/f']);
        if (result.exitCode != 0) {
          final existing =
              await Process.run('reg.exe', ['query', key, '/v', 'DeskMint']);
          if (enabled || existing.exitCode == 0) {
            throw StateError('无法更新开机启动：${result.stderr}');
          }
        }
        if (_disposed) return;
        launchAtStartup = enabled;
        DeskMintConfigService.saveNow(this);
        showToast(enabled ? '已开启登录时静默启动' : '已关闭登录时静默启动');
      });

  Future<void> readStartupStatus() async {
    final result = await Process.run('reg.exe', [
      'query',
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
      '/v',
      'DeskMint'
    ]);
    if (_disposed) return;
    launchAtStartup = result.exitCode == 0;
    notifyListeners();
  }

  void toggleUpgradeGuard() {
    autoRestoreOnUpgrade = !autoRestoreOnUpgrade;
    notifyListeners();
  }

  void notifyGuardHistoryChanged() {
    if (_disposed) return;
    guardHistoryRevision++;
    notifyListeners();
  }

  Future<void> runUpgradeGuard({bool manual = false}) async {
    if (_disposed ||
        (!manual && !autoRestoreOnUpgrade) ||
        iconOperationBusy ||
        _guardianBusy) {
      return;
    }
    _guardianBusy = true;
    if (manual) notifyListeners();
    try {
      await ShortcutLibrary.initialize();
      if (_disposed ||
          (!manual && !autoRestoreOnUpgrade) ||
          iconOperationBusy) {
        return;
      }
      final result = await recoverIcons(
        action: 'guard',
        value: manual ? 'manual' : '',
        excluded: excludedShortcuts.toList(),
      );
      if (_disposed) return;
      if (result.succeeded > 0) {
        await refreshShortcuts();
      }
      if (_disposed) return;
      guardHistoryRevision++;
      if (result.errors.isNotEmpty) {
        if (result.errors.any((e) => e.contains('需要管理员权限')) && !isAdmin) {
          pendingAdminPrompt = true;
        }
        if (manual) {
          final restoredPart =
              result.succeeded > 0 ? '已补回 ${result.succeeded} 个，' : '';
          showToast(
            '巡检完成，$restoredPart失败 ${result.errors.length} 项 · ${result.errors.first}',
          );
        }
      } else if (result.succeeded > 0) {
        showToast(
          manual
              ? '巡检已补回 ${result.succeeded} 个被重置的图标'
              : '守护已补回 ${result.succeeded} 个被重置的图标',
        );
      } else if (manual) {
        showToast('巡检完成，受保护图标均正常');
      }
      notifyListeners();
    } catch (error) {
      debugPrint('DeskMint icon guard: $error');
      if (manual && !_disposed) {
        showToast('巡检失败：$error');
      }
    } finally {
      _guardianBusy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void showToast(String msg) {
    toastMessage = msg;
    notifyListeners();
    Future.delayed(const Duration(seconds: 2), () {
      if (!_disposed && toastMessage == msg) {
        toastMessage = null;
        notifyListeners();
      }
    });
  }
}

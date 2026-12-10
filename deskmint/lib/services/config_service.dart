import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../models/background_settings.dart';
import '../models/shortcut_item.dart';
import '../theme/ypm_theme.dart';

/// 本地配置持久化
/// 配置文件路径：%LOCALAPPDATA%\DeskMint\config.json
class DeskMintConfigService {
  Timer? _saveDebounce;

  static File get configFile {
    final base =
        Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
    return File(
        '$base${Platform.pathSeparator}DeskMint${Platform.pathSeparator}config.json');
  }

  /// 启动时同步读取本地配置并恢复到 AppController
  static void loadInto(AppController controller,
      {File? source, bool replaceFolders = false}) {
    try {
      final file = source ?? configFile;
      if (!file.existsSync()) return;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map<String, dynamic>) return;

      final storedFolders = decoded['shortcutFolders'];
      final styles = decoded['style_presets'];
      if (styles is List) {
        controller.portableStyles =
            styles.whereType<Map>().map(jsonEncode).toList();
      }
      final excluded = decoded['excluded_shortcuts'];
      if (excluded is List) {
        controller.excludedShortcuts
          ..clear()
          ..addAll(excluded.whereType<String>());
      }
      if (storedFolders is List) {
        controller.restoreShortcutFolders(storedFolders.whereType<String>(),
            replace: replaceFolders);
      }

      final pName = decoded['palette'] as String?;
      if (pName != null) {
        for (final p in PrismPalette.values) {
          if (p.name == pName) controller.palette = p;
        }
      }

      final aName = decoded['accent'] as String?;
      if (aName != null) {
        for (final a in YpmAccent.values) {
          if (a.name == aName) controller.accent = a;
        }
      }

      final rawCustomAccent = decoded['customAccentArgb'];
      if (rawCustomAccent is int) {
        controller.customAccentArgb = rawCustomAccent | 0xFF000000;
      } else if (rawCustomAccent is num && rawCustomAccent.isFinite) {
        controller.customAccentArgb = rawCustomAccent.toInt() | 0xFF000000;
      } else if (rawCustomAccent is String) {
        controller.customAccentArgb = parseHexRgb(rawCustomAccent)?.toARGB32();
      } else {
        controller.customAccentArgb = null;
      }
      controller.useDynamicWallpaperAccent =
          decoded['useDynamicWallpaperAccent'] == true;
      if (decoded['customAccentSwatches'] is List) {
        final loaded = <int>[];
        for (final entry in decoded['customAccentSwatches'] as List) {
          int? argb;
          if (entry is int) {
            argb = entry | 0xFF000000;
          } else if (entry is num && entry.isFinite) {
            argb = entry.toInt() | 0xFF000000;
          } else if (entry is String) {
            argb = parseHexRgb(entry)?.toARGB32();
          }
          if (argb != null && !loaded.contains(argb)) {
            loaded.add(argb);
          }
        }
        controller.customAccentSwatches =
            loaded.length > AppController.maxCustomAccentSwatches
                ? loaded.sublist(
                    loaded.length - AppController.maxCustomAccentSwatches,
                  )
                : loaded;
      }

      final sName = decoded['accentStyle'] as String?;
      if (sName != null) {
        for (final s in AccentStyle.values) {
          if (s.name == sName) controller.accentStyle = s;
        }
      }
      final gName = decoded['liquidGlass'] as String?;
      if (gName != null) {
        for (final g in LiquidGlassLevel.values) {
          if (g.name == gName) controller.liquidGlass = g;
        }
      }
      if (decoded['sidebarBlur'] is bool) {
        controller.sidebarBlur = decoded['sidebarBlur'] as bool;
      }

      if (decoded['softShadowEnabled'] is bool) {
        controller.softShadowEnabled = decoded['softShadowEnabled'] as bool;
      }
      if (decoded['reduceMotion'] is bool) {
        controller.reduceMotion = decoded['reduceMotion'] as bool;
      }
      controller.appearanceMode = controller.palette.isDark
          ? AppearanceMode.dark
          : AppearanceMode.light;
      for (final mode in AppearanceMode.values) {
        if (decoded['appearanceMode'] == mode.name) {
          controller.appearanceMode = mode;
        }
      }
      controller.pureBlack = decoded['pureBlack'] == true;
      if (controller.accent == YpmAccent.mint) {
        controller.accent = YpmAccent.sky;
      }
      controller.fadeWorkspace = decoded['fadeWorkspace'] == true;
      controller.roundedRail = decoded['roundedRail'] == true;
      final textScale = decoded['themeTextScale'];
      controller.followSystemTextScale =
          decoded['followSystemTextScale'] as bool? ??
              (textScale == null || textScale == 1);
      if (textScale is num && textScale.isFinite) {
        controller.themeTextScale =
            (textScale.toDouble().clamp(.9, 1.2) * 100).round() / 100.0;
      }
      double readDouble(String key, double fallback, double min, double max) {
        final value = decoded[key];
        return value is num && value.isFinite
            ? value.toDouble().clamp(min, max)
            : fallback;
      }

      double? readNullableDouble(String key, double min, double max) {
        final value = decoded[key];
        return value is num && value.isFinite
            ? value.toDouble().clamp(min, max)
            : null;
      }

      if (decoded['backgroundImagePath'] case final String path) {
        controller.backgroundImagePath = path;
      }
      if (decoded.containsKey('backgroundFit')) {
        final fit = decoded['backgroundFit'];
        controller.backgroundFit =
            fit == 'contain' || fit == 'fill' ? fit as String : 'cover';
      }
      if (decoded.containsKey('backgroundX')) {
        controller.backgroundX = readDouble('backgroundX', 0, -1, 1);
      }
      if (decoded.containsKey('backgroundY')) {
        controller.backgroundY = readDouble('backgroundY', 0, -1, 1);
      }
      if (decoded.containsKey('backgroundVeil')) {
        controller.backgroundVeil = readDouble('backgroundVeil', .55, 0, .9);
      }
      if (decoded.containsKey('backgroundPanelOpacity')) {
        controller.backgroundPanelOpacity =
            readDouble('backgroundPanelOpacity', 1, .2, 1);
      }
      if (decoded['backgroundEffect'] is String) {
        controller.backgroundEffect = BackgroundEffectPreset.fromName(
          decoded['backgroundEffect'] as String,
        );
      }
      if (decoded.containsKey('backgroundBlur')) {
        controller.backgroundBlur = readDouble('backgroundBlur', 0, 0, 28);
      }
      if (decoded.containsKey('backgroundTopScrim')) {
        controller.backgroundTopScrim =
            readNullableDouble('backgroundTopScrim', 0, .9);
      }
      if (decoded.containsKey('backgroundNavOpacity')) {
        controller.backgroundNavOpacity =
            readNullableDouble('backgroundNavOpacity', .2, 1);
      }
      if (decoded.containsKey('backgroundContentVeil')) {
        controller.backgroundContentVeil =
            readNullableDouble('backgroundContentVeil', 0, .9);
      }
      if (decoded['backgroundAdaptiveColor'] is bool) {
        controller.backgroundAdaptiveColor =
            decoded['backgroundAdaptiveColor'] as bool;
      }
      if (decoded['backgroundPerWallpaper'] is bool) {
        controller.backgroundPerWallpaper =
            decoded['backgroundPerWallpaper'] as bool;
      }
      if (decoded['backgroundPages'] is List) {
        final valid = BackgroundScope.validIds;
        controller.backgroundPages = (decoded['backgroundPages'] as List)
            .whereType<String>()
            .where(valid.contains)
            .toSet();
      }
      if (decoded['backgroundProfiles'] is Map) {
        final loadedProfiles = <String, BackgroundProfile>{};
        for (final entry in (decoded['backgroundProfiles'] as Map).entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is String && key.isNotEmpty && value is Map) {
            try {
              loadedProfiles[key] = BackgroundProfile.fromJson(
                Map<String, dynamic>.from(value),
              );
            } catch (_) {}
          }
        }
        controller.backgroundProfiles = loadedProfiles;
      }
      if (controller.backgroundImagePath.isNotEmpty) {
        unawaited(controller.refreshBackgroundMetrics());
      }
      if (decoded['fontFamily'] is String) {
        controller.customFontFamily = (decoded['fontFamily'] as String).trim();
      }
      if (decoded['customFontFilePath'] is String) {
        controller.customFontFilePath =
            (decoded['customFontFilePath'] as String).trim();
      }
      if (decoded['removeShortcutArrow'] is bool) {
        controller.removeShortcutArrow = decoded['removeShortcutArrow'] as bool;
      }
      if (decoded['removeUacShield'] is bool) {
        controller.removeUacShield = decoded['removeUacShield'] as bool;
      }
      if (decoded['autoHotRefreshTaskbar'] is bool) {
        controller.autoHotRefreshTaskbar =
            decoded['autoHotRefreshTaskbar'] as bool;
      }
      if (decoded['launchAtStartup'] is bool) {
        controller.launchAtStartup = decoded['launchAtStartup'] as bool;
      }
      if (decoded['autoElevateOnStartup'] is bool) {
        controller.autoElevateOnStartup =
            decoded['autoElevateOnStartup'] as bool;
      }
      if (decoded['autoRestoreOnUpgrade'] is bool) {
        controller.autoRestoreOnUpgrade =
            decoded['autoRestoreOnUpgrade'] as bool;
      }
      if (decoded['autoCleanBrokenShortcuts'] is bool) {
        controller.autoCleanBrokenShortcuts =
            decoded['autoCleanBrokenShortcuts'] as bool;
      }
      if (decoded['followSystemThemeIcons'] is bool) {
        controller.followSystemThemeIcons =
            decoded['followSystemThemeIcons'] as bool;
      }
      if (decoded['createMissingStartMenu'] is bool) {
        controller.createMissingStartMenu =
            decoded['createMissingStartMenu'] as bool;
      }
      if (decoded['hideCheckerboard'] is bool) {
        controller.hideCheckerboard = decoded['hideCheckerboard'] as bool;
      }
    } catch (_) {}
  }

  /// 防抖保存（300ms 合并连续调节，避免高频写盘）
  void scheduleSave(AppController controller) {
    _saveDebounce?.cancel();
    _saveDebounce =
        Timer(const Duration(milliseconds: 300), () => saveNow(controller));
  }

  static void saveNow(AppController controller, {File? destination}) {
    try {
      final file = destination ?? configFile;
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      final payload = <String, dynamic>{
        'palette': controller.palette.name,
        'style_presets': controller.portableStyles.map(jsonDecode).toList(),
        'excluded_shortcuts': controller.excludedShortcuts.toList(),
        'shortcutFolders': controller.shortcutFolders,
        'accent': controller.accent.name,
        'customAccentArgb': controller.customAccentArgb,
        'useDynamicWallpaperAccent': controller.useDynamicWallpaperAccent,
        'customAccentSwatches': controller.customAccentSwatches,
        'accentStyle': controller.accentStyle.name,
        'liquidGlass': controller.liquidGlass.name,
        'sidebarBlur': controller.sidebarBlur,
        'softShadowEnabled': controller.softShadowEnabled,
        'reduceMotion': controller.reduceMotion,
        'appearanceMode': controller.appearanceMode.name,
        'pureBlack': controller.pureBlack,
        'fadeWorkspace': controller.fadeWorkspace,
        'roundedRail': controller.roundedRail,
        'themeTextScale': controller.themeTextScale,
        'followSystemTextScale': controller.followSystemTextScale,
        'backgroundImagePath': controller.backgroundImagePath,
        'backgroundFit': controller.backgroundFit,
        'backgroundX': controller.backgroundX,
        'backgroundY': controller.backgroundY,
        'backgroundVeil': controller.backgroundVeil,
        'backgroundPanelOpacity': controller.backgroundPanelOpacity,
        'backgroundEffect': controller.backgroundEffect.name,
        'backgroundBlur': controller.backgroundBlur,
        'backgroundTopScrim': controller.backgroundTopScrim,
        'backgroundNavOpacity': controller.backgroundNavOpacity,
        'backgroundContentVeil': controller.backgroundContentVeil,
        'backgroundAdaptiveColor': controller.backgroundAdaptiveColor,
        'backgroundPerWallpaper': controller.backgroundPerWallpaper,
        'backgroundPages': controller.backgroundPages.toList(),
        'backgroundProfiles': {
          for (final entry in controller.backgroundProfiles.entries)
            entry.key: entry.value.toJson(),
        },
        'fontFamily': controller.customFontFamily,
        'customFontFilePath': controller.customFontFilePath,
        'removeShortcutArrow': controller.removeShortcutArrow,
        'removeUacShield': controller.removeUacShield,
        'autoHotRefreshTaskbar': controller.autoHotRefreshTaskbar,
        'launchAtStartup': controller.launchAtStartup,
        'autoElevateOnStartup': controller.autoElevateOnStartup,
        'autoRestoreOnUpgrade': controller.autoRestoreOnUpgrade,
        'autoCleanBrokenShortcuts': controller.autoCleanBrokenShortcuts,
        'followSystemThemeIcons': controller.followSystemThemeIcons,
        'createMissingStartMenu': controller.createMissingStartMenu,
        'hideCheckerboard': controller.hideCheckerboard,
      };
      file.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(payload));
    } catch (_) {}
  }

  void dispose() {
    _saveDebounce?.cancel();
  }
}

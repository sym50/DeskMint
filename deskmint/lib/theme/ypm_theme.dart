import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum AppearanceMode {
  system('跟随系统'),
  light('浅色'),
  dark('深色');

  const AppearanceMode(this.label);
  final String label;
}

enum YpmAccent {
  lilac('紫色'),
  sky('蓝色'),
  mint('Mint 薄荷'),
  sun('金色'),
  rose('玫红'),
  flame('橙色'),
  teal('青色'),
  indigo('靛蓝'),
  red('大正红'),
  slate('灰蓝'),
  obsidian('极简黑'),
  emerald('翡翠绿'),
  crimson('绯红'),
  amber('琥珀'),
  violet('深紫'),
  olive('橄榄金');

  final String label;
  const YpmAccent(this.label);
}

typedef AccentTriTone = ({Color primary, Color secondary, Color tertiary});

/// Returns high-contrast foreground ink (`#09090B` or `#FFFFFF`) for [background].
Color contrastInkFor(Color background) =>
    background.computeLuminance() > 0.32
        ? const Color(0xFF09090B)
        : const Color(0xFFFFFFFF);

/// Formats [color] as an uppercase `#RRGGBB` hex string (e.g. `#00897B`).
String formatHexRgb(Color color) {
  final rgb = color.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Parses `#RRGGBB`, `RRGGBB`, `#RGB`, `RGB`, or `0xRRGGBB` into an opaque [Color].
Color? parseHexRgb(String input) {
  var raw = input.trim();
  if (raw.startsWith('#')) {
    raw = raw.substring(1);
  } else if (raw.startsWith('0x') || raw.startsWith('0X')) {
    raw = raw.substring(2);
  }
  if (raw.length == 3) {
    raw = '${raw[0]}${raw[0]}${raw[1]}${raw[1]}${raw[2]}${raw[2]}';
  }
  if (raw.length != 6) return null;
  final value = int.tryParse(raw, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

bool _isMonochromeColor(Color color) {
  final maxC = math.max(color.r, math.max(color.g, color.b));
  final minC = math.min(color.r, math.min(color.g, color.b));
  if (maxC - minC < 0.05) return true;
  return HSLColor.fromColor(color).saturation < 0.08;
}

Color _rawAccentFor(YpmAccent a, {required bool dark}) => switch ((a, dark)) {
      (YpmAccent.teal, true) => const Color(0xFF52D0D5),
      (YpmAccent.teal, false) => const Color(0xFF087981),
      (YpmAccent.indigo, true) => const Color(0xFFB1B9FF),
      (YpmAccent.indigo, false) => const Color(0xFF4947B6),
      (YpmAccent.red, true) => const Color(0xFFEE2737),
      (YpmAccent.red, false) => const Color(0xFFDC1C28),
      (YpmAccent.slate, true) => const Color(0xFFB2C3DF),
      (YpmAccent.slate, false) => const Color(0xFF495E7D),
      (YpmAccent.lilac, true) => const Color(0xFFD6B0FA),
      (YpmAccent.sky, true) => const Color(0xFF76AFFF),
      (YpmAccent.mint, true) => const Color(0xFF8FE3C0),
      (YpmAccent.sun, true) => const Color(0xFFF6C453),
      (YpmAccent.rose, true) => const Color(0xFFFF9EB5),
      (YpmAccent.flame, true) => const Color(0xFFFF9A5C),
      (YpmAccent.obsidian, true) => const Color(0xFFE4E4E7),
      (YpmAccent.emerald, true) => const Color(0xFF34D399),
      (YpmAccent.crimson, true) => const Color(0xFFFF8296),
      (YpmAccent.amber, true) => const Color(0xFFFBBF24),
      (YpmAccent.violet, true) => const Color(0xFFB49BFF),
      (YpmAccent.olive, true) => const Color(0xFFC5CE68),
      (YpmAccent.lilac, false) => const Color(0xFF7C3AED),
      (YpmAccent.sky, false) => const Color(0xFF2563EB),
      (YpmAccent.mint, false) => const Color(0xFF059669),
      (YpmAccent.sun, false) => const Color(0xFFD97706),
      (YpmAccent.rose, false) => const Color(0xFFE11D48),
      (YpmAccent.flame, false) => const Color(0xFFEA580C),
      (YpmAccent.obsidian, false) => const Color(0xFF18181B),
      (YpmAccent.emerald, false) => const Color(0xFF047857),
      (YpmAccent.crimson, false) => const Color(0xFFBE123C),
      (YpmAccent.amber, false) => const Color(0xFFB45309),
      (YpmAccent.violet, false) => const Color(0xFF5B21B6),
      (YpmAccent.olive, false) => const Color(0xFF6B741E),
    };

Color _adaptCustomAccent(
  Color seed, {
  required bool dark,
  required AccentStyle style,
}) {
  final opaque = seed.withValues(alpha: 1.0);
  if (_isMonochromeColor(opaque)) {
    return dark ? const Color(0xFFE4E4E7) : const Color(0xFF18181B);
  }
  final hsl = HSLColor.fromColor(opaque);
  final satFactor = switch (style) {
    AccentStyle.vibrant => 1.0,
    AccentStyle.tonal => 0.78,
    AccentStyle.expressive => 1.12,
  };
  var adapted =
      hsl.withSaturation((hsl.saturation * satFactor).clamp(0.08, 1.0));
  if (dark) {
    if (adapted.lightness < 0.54) {
      adapted = adapted.withLightness(
        (0.54 + adapted.lightness * 0.18).clamp(0.54, 0.78),
      );
    } else if (adapted.lightness > 0.86) {
      adapted = adapted.withLightness(0.86);
    }
    var color = adapted.toColor();
    while (color.computeLuminance() < 0.24 && adapted.lightness < 0.82) {
      adapted = adapted.withLightness(
        (adapted.lightness + 0.04).clamp(0.0, 0.82),
      );
      color = adapted.toColor();
    }
    return color;
  } else {
    if (adapted.lightness > 0.48) {
      adapted = adapted.withLightness(
        (0.48 - (adapted.lightness - 0.48) * 0.20).clamp(0.32, 0.48),
      );
    } else if (adapted.lightness < 0.24) {
      adapted = adapted.withLightness(0.24);
    }
    var color = adapted.toColor();
    while (color.computeLuminance() > 0.32 && adapted.lightness > 0.22) {
      adapted = adapted.withLightness(
        (adapted.lightness - 0.04).clamp(0.22, 1.0),
      );
      color = adapted.toColor();
    }
    return color;
  }
}

/// Generates a balanced 3-segment harmonic triad (`primary`, muted tonal
/// `secondary`, and hue-shifted `tertiary`) for circular tri-tone swatch tiles.
AccentTriTone accentTriToneFor(
  Color seed, {
  required bool dark,
  AccentStyle style = AccentStyle.vibrant,
}) {
  final opaque = seed.withValues(alpha: 1.0);
  if (_isMonochromeColor(opaque)) {
    return dark
        ? (
            primary: const Color(0xFFE4E4E7),
            secondary: const Color(0xFF9CA3AF),
            tertiary: const Color(0xFF52525B),
          )
        : (
            primary: const Color(0xFF27272A),
            secondary: const Color(0xFF71717A),
            tertiary: const Color(0xFFD4D4D8),
          );
  }
  final satFactor = switch (style) {
    AccentStyle.vibrant => 1.0,
    AccentStyle.tonal => 0.78,
    AccentStyle.expressive => 1.12,
  };
  final hsl = HSLColor.fromColor(opaque);
  final baseSat = (hsl.saturation * satFactor).clamp(0.26, 0.94);
  final primaryHsl = dark
      ? hsl
          .withSaturation(baseSat)
          .withLightness(hsl.lightness.clamp(0.54, 0.78))
      : hsl
          .withSaturation(baseSat)
          .withLightness(hsl.lightness.clamp(0.34, 0.54));
  final secondaryHsl = dark
      ? HSLColor.fromAHSL(
          1.0,
          primaryHsl.hue,
          (primaryHsl.saturation * 0.52).clamp(0.16, 0.48),
          (primaryHsl.lightness - 0.22).clamp(0.28, 0.46),
        )
      : HSLColor.fromAHSL(
          1.0,
          primaryHsl.hue,
          (primaryHsl.saturation * 0.55).clamp(0.20, 0.58),
          (primaryHsl.lightness + 0.30).clamp(0.70, 0.86),
        );
  final tertiaryHue = (primaryHsl.hue + 52.0) % 360.0;
  final tertiaryHsl = dark
      ? HSLColor.fromAHSL(
          1.0,
          tertiaryHue,
          (primaryHsl.saturation * 0.82).clamp(0.28, 0.84),
          (primaryHsl.lightness + 0.08).clamp(0.62, 0.84),
        )
      : HSLColor.fromAHSL(
          1.0,
          tertiaryHue,
          (primaryHsl.saturation * 0.78).clamp(0.30, 0.82),
          (primaryHsl.lightness + 0.16).clamp(0.52, 0.70),
        );
  return (
    primary: primaryHsl.toColor(),
    secondary: secondaryHsl.toColor(),
    tertiary: tertiaryHsl.toColor(),
  );
}

/// Generates the 3-segment tri-tone swatch triad for a curated [YpmAccent] preset.
AccentTriTone accentTriToneForPreset(
  YpmAccent accent, {
  required bool dark,
  AccentStyle style = AccentStyle.vibrant,
}) =>
    accentTriToneFor(
      _rawAccentFor(accent, dark: dark),
      dark: dark,
      style: style,
    );

/// 吸收 Obsidian Prism 的四套旗舰亮暗色板（2 深 + 2 浅）
enum PrismPalette {
  obsidianDark('黑曜深空', true),
  warmCharcoal('暖炭微光', true),
  daylightCrystal('白昼冷晶', false),
  warmAlabaster('暖白画册', false);

  final String label;
  final bool isDark;
  const PrismPalette(this.label, this.isDark);
}

/// 三档场景性能预设（对标 Obsidian Prism: Full Visuals / Deep Focus / Silent Eco）
enum VisualScenePreset {
  fullVisuals('全效光学'),
  deepFocus('深度专注'),
  silentEco('静默节能');

  final String label;
  const VisualScenePreset(this.label);
}

enum LiquidGlassLevel {
  none('无'),
  standard('标准'),
  ultra('极致');

  final String label;
  const LiquidGlassLevel(this.label);
}

enum AccentStyle {
  vibrant('鲜明'),
  tonal('柔和'),
  expressive('浓郁');

  final String label;
  const AccentStyle(this.label);
}

class YpmTheme {
  static const List<YpmAccent> curatedAccents = <YpmAccent>[
    YpmAccent.obsidian,
    YpmAccent.sky,
    YpmAccent.emerald,
    YpmAccent.red,
    YpmAccent.violet,
    YpmAccent.amber,
    YpmAccent.slate,
  ];

  final PrismPalette palette;
  final YpmAccent accent;
  final Color? customAccentColor;
  final AccentStyle accentStyle;
  final LiquidGlassLevel liquidGlass;
  final VisualScenePreset scene;
  final String? fontFamily;
  final int fontRevision;
  final bool pureBlack;
  final double panelOpacity;
  final double navOpacity;
  final Color? adaptiveGroundTint;

  const YpmTheme({
    this.palette = PrismPalette.obsidianDark,
    this.accent = YpmAccent.mint,
    this.customAccentColor,
    this.accentStyle = AccentStyle.vibrant,
    this.liquidGlass = LiquidGlassLevel.ultra,
    this.scene = VisualScenePreset.fullVisuals,
    this.fontFamily,
    this.fontRevision = 0,
    this.pureBlack = false,
    this.panelOpacity = 1,
    this.navOpacity = 1.0,
    this.adaptiveGroundTint,
  });

  bool get dark => palette.isDark;

  Color _tintSurface(Color base, {required double tonalMix, required double expressiveMix}) =>
      switch (accentStyle) {
        AccentStyle.vibrant => base,
        AccentStyle.tonal => Color.lerp(base, accentColor, tonalMix)!,
        AccentStyle.expressive => Color.lerp(base, accentColor, expressiveMix)!,
      };

  Color get sidebarBg {
    final base = _tintSurface(
      switch (palette) {
        PrismPalette.obsidianDark => const Color(0xFF1C1C1F),
        PrismPalette.warmCharcoal => const Color(0xFF10100F),
        PrismPalette.daylightCrystal => const Color(0xFFE8EEF6),
        PrismPalette.warmAlabaster => const Color(0xFFEBE6DC),
      },
      tonalMix: dark ? 0.04 : 0.035,
      expressiveMix: dark ? 0.08 : 0.06,
    );
    final tint = adaptiveGroundTint;
    if (tint == null || (dark && pureBlack)) return base;
    return Color.lerp(base, tint, dark ? 0.10 : 0.07)!;
  }

  Color get ground {
    if (dark && pureBlack) return const Color(0xFF000000);
    final base = switch (palette) {
      PrismPalette.obsidianDark => const Color(0xFF131315),
      PrismPalette.warmCharcoal => const Color(0xFF141413),
      PrismPalette.daylightCrystal => const Color(0xFFF4F7FB),
      PrismPalette.warmAlabaster => const Color(0xFFF6F4EE),
    };
    final tint = adaptiveGroundTint;
    return tint == null ? base : Color.lerp(base, tint, dark ? 0.12 : 0.08)!;
  }

  Color get surface {
    final base = _tintSurface(
      switch (palette) {
        PrismPalette.obsidianDark => const Color(0xFF252628),
        PrismPalette.warmCharcoal => const Color(0xFF1C1B19),
        PrismPalette.daylightCrystal => const Color(0xFFFFFFFF),
        PrismPalette.warmAlabaster => const Color(0xFFFDFBF7),
      },
      tonalMix: dark ? 0.04 : 0.035,
      expressiveMix: dark ? 0.08 : 0.06,
    );
    final tint = adaptiveGroundTint;
    return tint == null ? base : Color.lerp(base, tint, dark ? 0.12 : 0.08)!;
  }

  Color get raised => _tintSurface(
        switch (palette) {
          PrismPalette.obsidianDark => const Color(0xFF303033),
          PrismPalette.warmCharcoal => const Color(0xFF272522),
          PrismPalette.daylightCrystal => const Color(0xFFE2E8F0),
          PrismPalette.warmAlabaster => const Color(0xFFE8E2D6),
        },
        tonalMix: dark ? 0.04 : 0.035,
        expressiveMix: dark ? 0.08 : 0.06,
      );

  Color get hover => _tintSurface(
        switch (palette) {
          PrismPalette.obsidianDark => const Color(0xFF38383C),
          PrismPalette.warmCharcoal => const Color(0xFF33302C),
          PrismPalette.daylightCrystal => const Color(0xFFD5DFEC),
          PrismPalette.warmAlabaster => const Color(0xFFDDD5C7),
        },
        tonalMix: dark ? 0.04 : 0.035,
        expressiveMix: dark ? 0.08 : 0.06,
      );

  Color get line => dark ? const Color(0x16FFFFFF) : const Color(0x140B0B0D);
  Color get lineStrong =>
      dark ? const Color(0x28FFFFFF) : const Color(0x260B0B0D);
  Color get ink => dark ? const Color(0xFFF2F2FA) : const Color(0xFF111114);
  Color get muted => dark ? const Color(0xFFC3C4D0) : const Color(0xFF52525B);
  Color get faint => dark ? const Color(0xFF85858F) : const Color(0xFF71717A);
  Color get accentInk => contrastInkFor(accentColor);

  Color accentOf(YpmAccent a) {
    final raw = _rawAccentFor(a, dark: dark);
    if (a == YpmAccent.obsidian || accentStyle == AccentStyle.vibrant) {
      return raw;
    }
    final hsl = HSLColor.fromColor(raw);
    final satFactor = accentStyle == AccentStyle.tonal ? 0.78 : 1.12;
    return hsl
        .withSaturation((hsl.saturation * satFactor).clamp(0.0, 1.0))
        .toColor();
  }

  Color get accentColor {
    final custom = customAccentColor;
    if (custom != null) {
      return _adaptCustomAccent(custom, dark: dark, style: accentStyle);
    }
    return accentOf(accent);
  }

  Color get accentSoft => accentColor.withValues(alpha: dark ? 0.16 : 0.12);

  ShapeBorder squircle(double radius,
      {Color? borderColor, double borderWidth = 1}) {
    return RoundedSuperellipseBorder(
      borderRadius: BorderRadius.all(Radius.circular(radius)),
      side: borderColor != null
          ? BorderSide(color: borderColor, width: borderWidth)
          : BorderSide.none,
    );
  }

  ShapeBorder cardShape({
    double radius = cardRadius,
    bool bordered = true,
    Color? borderColor,
    double borderWidth = 1,
  }) =>
      squircle(
        radius,
        borderColor: bordered ? (borderColor ?? line) : null,
        borderWidth: borderWidth,
      );

  ShapeBorder groupedCardShape({double radius = groupedCardRadius}) => squircle(
        radius,
        borderColor: dark ? null : line,
      );

  Color get sectionInk =>
      dark ? const Color(0xFFDCDCE6) : const Color(0xFF27272A);
  Color get hairline =>
      dark ? const Color(0x10FFFFFF) : const Color(0x100B0B0D);

  Color glassSurface([double? opacity]) =>
      surface.withValues(alpha: opacity ?? (dark ? 0.78 : 0.86));

  Color glassDock() =>
      (dark ? sidebarBg : surface).withValues(alpha: dark ? 0.88 : 0.92);

  static const defaultFontFamily = 'Microsoft YaHei UI';
  static const pageHeaderPadding = EdgeInsets.fromLTRB(20, 18, 20, 0);
  static const pageHorizontalPadding = 20.0;
  static const pageHeadingGap = 16.0;
  static const sectionGap = 22.0;
  static const panelPadding = EdgeInsets.all(16);
  static const cardRadius = 18.0;
  static const groupedCardRadius = 22.0;
  static const tileRadius = 14.0;
  static const controlRadius = 10.0;
  static const dialogRadius = 20.0;
  static const textHeightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  static double toolButtonSize(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) + 22;

  static const fontFallback = <String>[
    'Microsoft YaHei UI',
    'Segoe UI',
    'Noto Sans CJK SC',
  ];

  static const Map<String, List<String>> _cjkFontAliases = <String, List<String>>{
    'kaiti': <String>['楷体', 'KaiTi'],
    '楷体': <String>['KaiTi', '楷体'],
    'simsun': <String>['宋体', 'SimSun'],
    '宋体': <String>['SimSun', '宋体'],
    'nsimsun': <String>['新宋体', 'NSimSun'],
    '新宋体': <String>['NSimSun', '新宋体'],
    'fangsong': <String>['仿宋', 'FangSong'],
    '仿宋': <String>['FangSong', '仿宋'],
    'simhei': <String>['黑体', 'SimHei'],
    '黑体': <String>['SimHei', '黑体'],
    'dengxian': <String>['等线', 'DengXian'],
    '等线': <String>['DengXian', '等线'],
    'microsoft yahei': <String>['微软雅黑', 'Microsoft YaHei'],
    '微软雅黑': <String>['Microsoft YaHei', '微软雅黑'],
    'stkaiti': <String>['华文楷体', 'STKaiti'],
    '华文楷体': <String>['STKaiti', '华文楷体'],
    'stsong': <String>['华文宋体', 'STSong'],
    '华文宋体': <String>['STSong', '华文宋体'],
    'stfangsong': <String>['华文仿宋', 'STFangsong'],
    '华文仿宋': <String>['STFangsong', '华文仿宋'],
    'stxihei': <String>['华文细黑', 'STXihei'],
    '华文细黑': <String>['STXihei', '华文细黑'],
    'stxingkai': <String>['华文行楷', 'STXingkai'],
    '华文行楷': <String>['STXingkai', '华文行楷'],
    'stzhongsong': <String>['华文中宋', 'STZhongsong'],
    '华文中宋': <String>['STZhongsong', '华文中宋'],
    'stliti': <String>['华文隶书', 'STLiti'],
    '华文隶书': <String>['STLiti', '华文隶书'],
    'stxinwei': <String>['华文新魏', 'STXinwei'],
    '华文新魏': <String>['STXinwei', '华文新魏'],
    'stcaiyun': <String>['华文彩云', 'STCaiyun'],
    '华文彩云': <String>['STCaiyun', '华文彩云'],
    'sthupo': <String>['华文琥珀', 'STHupo'],
    '华文琥珀': <String>['STHupo', '华文琥珀'],
    'youyuan': <String>['幼圆', 'YouYuan'],
    '幼圆': <String>['YouYuan', '幼圆'],
    'lisu': <String>['隶书', 'LiSu'],
    '隶书': <String>['LiSu', '隶书'],
    'fzshuti': <String>['方正舒体', 'FZShuTi'],
    '方正舒体': <String>['FZShuTi', '方正舒体'],
    'fzyaoti': <String>['方正姚体', 'FZYaoTi'],
    '方正姚体': <String>['FZYaoTi', '方正姚体'],
    'source han sans cn': <String>['思源黑体 CN', 'Source Han Sans CN'],
    '思源黑体 cn': <String>['Source Han Sans CN', '思源黑体 CN'],
    'source han serif cn': <String>['思源宋体 CN', 'Source Han Serif CN'],
    '思源宋体 cn': <String>['Source Han Serif CN', '思源宋体 CN'],
    'source han sans sc': <String>['思源黑体', 'Source Han Sans SC'],
    '思源黑体': <String>['Source Han Sans SC', '思源黑体'],
    'source han serif sc': <String>['思源宋体', 'Source Han Serif SC'],
    '思源宋体': <String>['Source Han Serif SC', '思源宋体'],
    'alibaba puhuiti': <String>['阿里巴巴普惠体', 'Alibaba PuHuiTi'],
    '阿里巴巴普惠体': <String>['Alibaba PuHuiTi', '阿里巴巴普惠体'],
    'mi lan pro': <String>['小米兰亭 Pro', 'MI Lan Pro'],
    '小米兰亭 pro': <String>['MI Lan Pro', '小米兰亭 Pro'],
    'plangothic p1': <String>['遍黑体P1', 'Plangothic P1'],
    '遍黑体p1': <String>['Plangothic P1', '遍黑体P1'],
  };

  /// Single-weight CJK fonts whose DirectWrite family lacks a true Bold face
  /// (`DWRITE_FONT_SIMULATIONS_BOLD` at w600/w700 smears thin strokes on Impeller).
  static const Set<String> _singleWeightCjkFonts = <String>{
    'kaiti',
    '楷体',
    'simsun',
    '宋体',
    'nsimsun',
    '新宋体',
    'fangsong',
    '仿宋',
    'simhei',
    '黑体',
    'stkaiti',
    '华文楷体',
    'stsong',
    '华文宋体',
    'stfangsong',
    '华文仿宋',
    'stxihei',
    '华文细黑',
    'stxingkai',
    '华文行楷',
    'stzhongsong',
    '华文中宋',
    'stliti',
    '华文隶书',
    'stxinwei',
    '华文新魏',
    'stcaiyun',
    '华文彩云',
    'sthupo',
    '华文琥珀',
    'youyuan',
    '幼圆',
    'lisu',
    '隶书',
    'fzshuti',
    '方正舒体',
    'fzyaoti',
    '方正姚体',
  };

  /// Thin calligraphic CJK fonts whose optical glyph size is ~12-15% smaller
  /// than Microsoft YaHei UI at small UI sizes (11.5-15px).
  static const Set<String> _thinCalligraphicCjkFonts = <String>{
    'kaiti',
    '楷体',
    'stkaiti',
    '华文楷体',
    'stxingkai',
    '华文行楷',
    'fangsong',
    '仿宋',
    'stfangsong',
    '华文仿宋',
    'fzshuti',
    '方正舒体',
  };

  static const Set<String> _songtiCjkFonts = <String>{
    'simsun',
    '宋体',
    'nsimsun',
    '新宋体',
    'stsong',
    '华文宋体',
    'stzhongsong',
    '华文中宋',
  };

  static bool isSingleWeightCjkFont(String? family) {
    final trimmed = family?.trim();
    if (trimmed == null || trimmed.isEmpty) return false;
    if (trimmed.startsWith('DeskMintFont_')) return true;
    return _singleWeightCjkFonts.contains(trimmed.toLowerCase());
  }

  static bool isThinCalligraphicCjkFont(String? family) {
    final trimmed = family?.trim();
    if (trimmed == null || trimmed.isEmpty) return false;
    return _thinCalligraphicCjkFonts.contains(trimmed.toLowerCase());
  }

  static bool isSongtiCjkFont(String? family) {
    final trimmed = family?.trim();
    if (trimmed == null || trimmed.isEmpty) return false;
    return _songtiCjkFonts.contains(trimmed.toLowerCase());
  }

  static bool areSameFontFamily(String? a, String? b) {
    final na = a?.trim().toLowerCase() ?? '';
    final nb = b?.trim().toLowerCase() ?? '';
    if (na == nb) return true;
    if (na.isEmpty || nb.isEmpty) return false;
    final aliases = _cjkFontAliases[na];
    if (aliases == null) return false;
    return aliases.any((alias) => alias.toLowerCase() == nb);
  }

  static bool fontSearchMatches(String family, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final lower = family.toLowerCase();
    if (lower.contains(q)) return true;
    final aliases = _cjkFontAliases[lower];
    if (aliases != null &&
        aliases.any((alias) => alias.toLowerCase().contains(q))) {
      return true;
    }
    return false;
  }

  /// Builds an ordered fallback chain for [family]:
  /// - Default (`Microsoft YaHei UI`) keeps [fontFallback].
  /// - Custom CJK fonts place their bilingual localized/English alias FIRST
  ///   (strictly before `'Microsoft YaHei UI'`), then `'Segoe UI'` for crisp
  ///   Latin/punctuation fallback, then `'Microsoft YaHei UI'` and
  ///   `'Noto Sans CJK SC'` for rare missing CJK glyphs.
  static List<String> fontFallbackFor(String? family) {
    final trimmed = family?.trim();
    if (trimmed == null ||
        trimmed.isEmpty ||
        trimmed.toLowerCase() == defaultFontFamily.toLowerCase()) {
      return fontFallback;
    }
    final primaryLower = trimmed.toLowerCase();
    final result = <String>[];
    final seen = <String>{primaryLower};
    void addCandidate(String candidate) {
      final key = candidate.toLowerCase();
      if (seen.add(key)) {
        result.add(candidate);
      }
    }

    final aliases = _cjkFontAliases[primaryLower];
    if (aliases != null) {
      for (final alias in aliases) {
        addCandidate(alias);
      }
    }
    addCandidate('Segoe UI');
    addCandidate(defaultFontFamily);
    addCandidate('Noto Sans CJK SC');
    return List<String>.unmodifiable(result);
  }

  TextStyle textForFont(
    String? family, {
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? letterSpacing,
    double? height = 1.3,
  }) {
    final custom = family?.trim();
    final resolvedFamily =
        custom != null && custom.isNotEmpty ? custom : defaultFontFamily;

    // Avoid DirectWrite's blurry synthetic faux-bold (`sim=1`) on single-weight
    // CJK fonts at small/medium UI sizes; w500 resolves to the crisp w400 face.
    final effectiveWeight =
        isSingleWeightCjkFont(resolvedFamily) &&
                size < 18.0 &&
                weight.value >= FontWeight.w600.value
            ? FontWeight.w500
            : weight;

    // Compensate optical size for thin calligraphic / Songti CJK fonts at small
    // UI sizes so strokes stay crisp and balanced at 125%+ DPI.
    final double effectiveSize;
    if (isThinCalligraphicCjkFont(resolvedFamily) && size <= 15.0) {
      effectiveSize = size + 1.5;
    } else if (isSongtiCjkFont(resolvedFamily) && size <= 14.0) {
      effectiveSize = size + 1.0;
    } else {
      effectiveSize = size;
    }

    return TextStyle(
      fontFamily: resolvedFamily,
      fontFamilyFallback: fontFallbackFor(resolvedFamily),
      fontSize: effectiveSize,
      fontWeight: effectiveWeight,
      color: color ?? ink,
      letterSpacing: letterSpacing,
      height: height,
      decoration: TextDecoration.none,
    );
  }

  TextStyle text({
    double size = 13,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? letterSpacing,
    double? height = 1.3,
  }) =>
      textForFont(
        fontFamily,
        size: size,
        weight: weight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );

  TextStyle pageTitle() => text(
        size: 26,
        weight: FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.2,
      );

  TextStyle dialogTitle() => text(
        size: 17,
        weight: FontWeight.w700,
        height: 1.25,
      );

  TextStyle sectionTitle({Color? color}) => text(
        size: 14.5,
        weight: FontWeight.w700,
        color: color ?? sectionInk,
        height: 1.25,
      );

  TextStyle fieldLabel({Color? color}) => text(
        size: 12.5,
        weight: FontWeight.w600,
        color: color ?? muted,
        height: 1.25,
      );

  TextStyle settingsSectionTitle() => sectionTitle();

  TextStyle rowTitle({Color? color, FontWeight weight = FontWeight.w500}) =>
      text(
        size: 14.5,
        weight: weight,
        color: color,
        height: 1.3,
      );

  TextStyle settingsRowTitle({Color? color}) => rowTitle(color: color);

  TextStyle cardTitle({Color? color}) => text(
        size: 13.5,
        weight: FontWeight.w600,
        color: color,
        height: 1.28,
      );

  TextStyle body({Color? color, FontWeight weight = FontWeight.w400}) => text(
        size: 13,
        weight: weight,
        color: color,
        height: 1.38,
      );

  TextStyle buttonLabel({Color? color, bool emphasized = false}) => text(
        size: 12.5,
        weight: emphasized ? FontWeight.w600 : FontWeight.w500,
        color: color,
        height: 1.2,
      );

  TextStyle caption({Color? color, FontWeight weight = FontWeight.w400}) =>
      text(
        size: 11.5,
        weight: weight,
        color: color ?? muted,
        height: 1.3,
      );
}

class YpmThemeScope extends InheritedWidget {
  final YpmTheme theme;

  const YpmThemeScope({
    super.key,
    required this.theme,
    required super.child,
  });

  static YpmTheme of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<YpmThemeScope>();
    assert(scope != null, 'YpmThemeScope not found in widget tree');
    return scope!.theme;
  }

  @override
  bool updateShouldNotify(YpmThemeScope oldWidget) =>
      theme.palette != oldWidget.theme.palette ||
      theme.accent != oldWidget.theme.accent ||
      theme.customAccentColor != oldWidget.theme.customAccentColor ||
      theme.accentStyle != oldWidget.theme.accentStyle ||
      theme.liquidGlass != oldWidget.theme.liquidGlass ||
      theme.scene != oldWidget.theme.scene ||
      theme.pureBlack != oldWidget.theme.pureBlack ||
      theme.panelOpacity != oldWidget.theme.panelOpacity ||
      theme.navOpacity != oldWidget.theme.navOpacity ||
      theme.adaptiveGroundTint != oldWidget.theme.adaptiveGroundTint ||
      theme.fontFamily != oldWidget.theme.fontFamily ||
      theme.fontRevision != oldWidget.theme.fontRevision;
}

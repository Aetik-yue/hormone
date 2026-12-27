import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 等宽数字排版特性：保证课表日期、节次、钟点与周数对齐不抖动。
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

/// Hormone 的配色令牌。
///
/// 浅色模式取意于晨间课表与素白纸张，深色模式取意于夜间台灯下的书桌；
/// 延续图标中的「钴蓝 + 珊瑚书签红」视觉基因——钴蓝承载主要操作与结构，
/// 珊瑚红克制地只用于「此刻 / 今日」实时时间语义。
class AppColors {
  static const primaryLight = Color(0xFF3568D4);
  static const primaryDark = Color(0xFF88AEFF);

  /// 源自 Hormone 图标右上角书签的珊瑚红，专用于实时时间线与进行中标识。
  static const accentLight = Color(0xFFE54D5E);
  static const accentDark = Color(0xFFFF7A88);

  static const backgroundLight = Color(0xFFF4F6FA);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const surfaceMutedLight = Color(0xFFECEFF6);
  static const outlineLight = Color(0xFFDCE3F0);
  static const textLight = Color(0xFF141B2D);
  static const textMutedLight = Color(0xFF606E87);

  static const backgroundDark = Color(0xFF0A0E17);
  static const surfaceDark = Color(0xFF131A26);
  static const surfaceMutedDark = Color(0xFF1B2436);
  static const outlineDark = Color(0xFF2B384F);
  static const textDark = Color(0xFFEEF3FC);
  static const textMutedDark = Color(0xFF9AA8C0);

  static const success = Color(0xFF2EAD76);

  /// 兼容已有课程默认色引用。
  static const primary = primaryLight;

  static Color accentOf(Brightness brightness) =>
      brightness == Brightness.dark ? accentDark : accentLight;
}

/// 课表应用专属的语义视觉令牌，供周视图、卡片与设置卡片统一读取。
@immutable
class HormonePalette extends ThemeExtension<HormonePalette> {
  final Color liveAccent;
  final Color liveAccentSoft;
  final Color gridLine;
  final Color periodDivider;
  final Color todayColumnWash;
  final Color surfaceSubtle;
  final Color cardBorder;

  const HormonePalette({
    required this.liveAccent,
    required this.liveAccentSoft,
    required this.gridLine,
    required this.periodDivider,
    required this.todayColumnWash,
    required this.surfaceSubtle,
    required this.cardBorder,
  });

  static const light = HormonePalette(
    liveAccent: AppColors.accentLight,
    liveAccentSoft: Color(0x1FE54D5E),
    gridLine: Color(0xFFE7ECF5),
    periodDivider: Color(0xFFCED8EB),
    todayColumnWash: Color(0x0D3568D4),
    surfaceSubtle: AppColors.surfaceMutedLight,
    cardBorder: Color(0xFFE2E8F3),
  );

  static const dark = HormonePalette(
    liveAccent: AppColors.accentDark,
    liveAccentSoft: Color(0x2EFF7A88),
    gridLine: Color(0xFF1E283B),
    periodDivider: Color(0xFF334361),
    todayColumnWash: Color(0x1788AEFF),
    surfaceSubtle: AppColors.surfaceMutedDark,
    cardBorder: Color(0xFF243045),
  );

  static HormonePalette of(BuildContext context) {
    final ext = Theme.of(context).extension<HormonePalette>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  HormonePalette copyWith({
    Color? liveAccent,
    Color? liveAccentSoft,
    Color? gridLine,
    Color? periodDivider,
    Color? todayColumnWash,
    Color? surfaceSubtle,
    Color? cardBorder,
  }) =>
      HormonePalette(
        liveAccent: liveAccent ?? this.liveAccent,
        liveAccentSoft: liveAccentSoft ?? this.liveAccentSoft,
        gridLine: gridLine ?? this.gridLine,
        periodDivider: periodDivider ?? this.periodDivider,
        todayColumnWash: todayColumnWash ?? this.todayColumnWash,
        surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
        cardBorder: cardBorder ?? this.cardBorder,
      );

  @override
  HormonePalette lerp(ThemeExtension<HormonePalette>? other, double t) {
    if (other is! HormonePalette) return this;
    return HormonePalette(
      liveAccent: Color.lerp(liveAccent, other.liveAccent, t)!,
      liveAccentSoft: Color.lerp(liveAccentSoft, other.liveAccentSoft, t)!,
      gridLine: Color.lerp(gridLine, other.gridLine, t)!,
      periodDivider: Color.lerp(periodDivider, other.periodDivider, t)!,
      todayColumnWash: Color.lerp(todayColumnWash, other.todayColumnWash, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
    );
  }
}

class AppTheme {
  static final light = _build(
    brightness: Brightness.light,
    primary: AppColors.primaryLight,
    background: AppColors.backgroundLight,
    surface: AppColors.surfaceLight,
    surfaceMuted: AppColors.surfaceMutedLight,
    outline: AppColors.outlineLight,
    text: AppColors.textLight,
    textMuted: AppColors.textMutedLight,
    palette: HormonePalette.light,
  );

  static final dark = _build(
    brightness: Brightness.dark,
    primary: AppColors.primaryDark,
    background: AppColors.backgroundDark,
    surface: AppColors.surfaceDark,
    surfaceMuted: AppColors.surfaceMutedDark,
    outline: AppColors.outlineDark,
    text: AppColors.textDark,
    textMuted: AppColors.textMutedDark,
    palette: HormonePalette.dark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color background,
    required Color surface,
    required Color surfaceMuted,
    required Color outline,
    required Color text,
    required Color textMuted,
    required HormonePalette palette,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
      surface: surface,
    ).copyWith(
      primary: primary,
      onPrimary: isDark ? const Color(0xFF071F4A) : Colors.white,
      primaryContainer:
          isDark ? const Color(0xFF19345F) : const Color(0xFFE0EAFF),
      onPrimaryContainer:
          isDark ? const Color(0xFFDCE7FF) : const Color(0xFF163266),
      secondary: isDark ? const Color(0xFFB2C4E2) : const Color(0xFF4F6586),
      onSecondary: isDark ? const Color(0xFF1E2F47) : Colors.white,
      secondaryContainer:
          isDark ? const Color(0xFF1D293D) : const Color(0xFFEAF0FA),
      onSecondaryContainer:
          isDark ? const Color(0xFFC8D7F0) : const Color(0xFF283C5C),
      tertiary: palette.liveAccent,
      onTertiary: isDark ? const Color(0xFF460812) : Colors.white,
      tertiaryContainer:
          isDark ? const Color(0xFF4D1A23) : const Color(0xFFFFE5E8),
      onTertiaryContainer:
          isDark ? const Color(0xFFFFD8DC) : const Color(0xFF8C1D2B),
      surface: surface,
      surfaceContainerHighest: surfaceMuted,
      onSurface: text,
      onSurfaceVariant: textMuted,
      outline: outline,
      outlineVariant: outline.withAlpha(isDark ? 150 : 185),
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      dividerColor: outline.withAlpha(isDark ? 115 : 155),
      disabledColor: textMuted.withAlpha(100),
      visualDensity: VisualDensity.standard,
      extensions: [palette],
    );

    final textTheme = base.textTheme
        .apply(
          bodyColor: text,
          displayColor: text,
        )
        .copyWith(
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            color: text,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            color: text,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            color: text,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
          titleSmall: base.textTheme.titleSmall?.copyWith(
            color: text,
            fontWeight: FontWeight.w600,
          ),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(
            color: text,
            height: 1.4,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            color: textMuted,
            height: 1.4,
          ),
          labelMedium: base.textTheme.labelMedium?.copyWith(
            color: textMuted,
            fontWeight: FontWeight.w600,
          ),
          labelSmall: base.textTheme.labelSmall?.copyWith(
            color: textMuted,
            fontWeight: FontWeight.w500,
          ),
        );

    final roundedRectangle = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );

    return base.copyWith(
      textTheme: textTheme,
      iconTheme: IconThemeData(color: textMuted, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: text,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: background,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        ),
        iconTheme: IconThemeData(color: text, size: 22),
        actionsIconTheme: IconThemeData(color: text, size: 22),
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 18),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: roundedRectangle.copyWith(
          side: BorderSide(color: palette.cardBorder, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: outline,
        dragHandleSize: const Size(38, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: palette.cardBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.cardBorder,
        thickness: 0.8,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        textColor: text,
        subtitleTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceMuted.withAlpha(isDark ? 215 : 185),
        hintStyle: TextStyle(color: textMuted.withAlpha(200)),
        labelStyle: TextStyle(color: textMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outline.withAlpha(isDark ? 160 : 170)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: scheme.onPrimary,
        elevation: isDark ? 2 : 1.5,
        focusElevation: 3,
        hoverElevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 46),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 46),
          side: BorderSide(color: outline),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : textMuted,
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primaryContainer
                : surface,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: outline)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: surfaceMuted,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: outline.withAlpha(135)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(color: text, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFFE8EFFB) : const Color(0xFF1A2334),
        contentTextStyle: TextStyle(
          color: isDark ? const Color(0xFF121C2E) : Colors.white,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black.withAlpha(isDark ? 120 : 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.cardBorder),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(primary.withAlpha(120)),
        radius: const Radius.circular(999),
        thickness: const WidgetStatePropertyAll(3),
      ),
    );
  }
}

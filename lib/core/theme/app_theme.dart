import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 等宽数字排版特性：保证课表日期、节次、钟点与周数对齐不抖动。
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];

/// Hormone 的极简素纸配色令牌。
///
/// 浅色取意于温润未漂白棉纸与石墨淡墨，深色取意于低眩光哑光墨石与亚麻；
/// 全站界面极度收敛为中性底盘，只保留一抹克制的赤陶朱印色标示「今日 / 此刻」，
/// 让课程块本身成为安静而清晰的主角。
class AppColors {
  static const primaryLight = Color(0xFF2F353E);
  static const primaryDark = Color(0xFFE7E4DC);

  /// 克制的赤陶朱印强调色，仅用于「今天 / 此刻 / 进行中」时间锚点。
  static const accentLight = Color(0xFFC85B48);
  static const accentDark = Color(0xFFDF7A68);

  static const backgroundLight = Color(0xFFF6F5F1);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const surfaceMutedLight = Color(0xFFEFECE6);
  static const outlineLight = Color(0xFFE3DFD7);
  static const textLight = Color(0xFF1E1D1B);
  static const textMutedLight = Color(0xFF6E6A63);

  static const backgroundDark = Color(0xFF111110);
  static const surfaceDark = Color(0xFF1A1A18);
  static const surfaceMutedDark = Color(0xFF242421);
  static const outlineDark = Color(0xFF2E2D2A);
  static const textDark = Color(0xFFECEAE4);
  static const textMutedDark = Color(0xFF96928A);

  static const success = Color(0xFF4F8A6B);

  /// 兼容已有引用。
  static const primary = primaryLight;

  static Color accentOf(Brightness brightness) =>
      brightness == Brightness.dark ? accentDark : accentLight;
}

/// 课表应用专属语义令牌：网格细线、时段分界与今日淡底。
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
    liveAccentSoft: Color(0x18C85B48),
    gridLine: Color(0xFFECE9E2),
    periodDivider: Color(0xFFD9D4CA),
    todayColumnWash: Color(0x09C85B48),
    surfaceSubtle: AppColors.surfaceMutedLight,
    cardBorder: Color(0xFFE6E2DA),
  );

  static const dark = HormonePalette(
    liveAccent: AppColors.accentDark,
    liveAccentSoft: Color(0x24DF7A68),
    gridLine: Color(0xFF242421),
    periodDivider: Color(0xFF383632),
    todayColumnWash: Color(0x10DF7A68),
    surfaceSubtle: AppColors.surfaceMutedDark,
    cardBorder: Color(0xFF2B2A27),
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
      onPrimary: isDark ? const Color(0xFF171715) : Colors.white,
      primaryContainer:
          isDark ? const Color(0xFF2A2A26) : const Color(0xFFEBE8E1),
      onPrimaryContainer: isDark ? const Color(0xFFEBE8E1) : text,
      secondary: isDark ? const Color(0xFFB5B1A8) : const Color(0xFF5D5A54),
      onSecondary: isDark ? const Color(0xFF1D1C1A) : Colors.white,
      secondaryContainer:
          isDark ? const Color(0xFF23221F) : const Color(0xFFF0EDE7),
      onSecondaryContainer: isDark ? const Color(0xFFD5D1C8) : text,
      tertiary: palette.liveAccent,
      onTertiary: isDark ? const Color(0xFF2C110C) : Colors.white,
      tertiaryContainer:
          isDark ? const Color(0xFF3A201B) : const Color(0xFFF8E6E2),
      onTertiaryContainer:
          isDark ? const Color(0xFFF4CEC6) : const Color(0xFF8A3527),
      error: isDark ? const Color(0xFFE27A72) : const Color(0xFFB8433B),
      onError: isDark ? const Color(0xFF2D0D0B) : Colors.white,
      errorContainer:
          isDark ? const Color(0xFF3A1D1B) : const Color(0xFFF9E6E4),
      onErrorContainer:
          isDark ? const Color(0xFFF4CCC9) : const Color(0xFF8C2B25),
      surface: surface,
      surfaceContainerHighest: surfaceMuted,
      onSurface: text,
      onSurfaceVariant: textMuted,
      outline: outline,
      outlineVariant: outline.withAlpha(isDark ? 185 : 210),
      shadow: Colors.black,
      scrim: Colors.black,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: surface,
      dividerColor: palette.cardBorder,
      disabledColor: textMuted.withAlpha(95),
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
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            color: text,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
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
            height: 1.45,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(
            color: textMuted,
            height: 1.45,
          ),
          labelMedium: base.textTheme.labelMedium?.copyWith(
            color: textMuted,
            fontWeight: FontWeight.w500,
          ),
          labelSmall: base.textTheme.labelSmall?.copyWith(
            color: textMuted,
            fontWeight: FontWeight.w500,
          ),
        );

    final roundedRectangle = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    return base.copyWith(
      textTheme: textTheme,
      iconTheme: IconThemeData(color: textMuted, size: 21),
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
        iconTheme: IconThemeData(color: text, size: 21),
        actionsIconTheme: IconThemeData(color: text, size: 21),
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 17.5),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: roundedRectangle.copyWith(
          side: BorderSide(color: palette.cardBorder, width: 0.9),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: outline,
        dragHandleSize: const Size(34, 3.5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.cardBorder),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.cardBorder,
        thickness: 0.75,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: textMuted,
        textColor: text,
        subtitleTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceMuted.withAlpha(isDark ? 190 : 165),
        hintStyle: TextStyle(color: textMuted.withAlpha(190)),
        labelStyle: TextStyle(color: textMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: outline.withAlpha(180)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: primary, width: 1.3),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: scheme.onPrimary,
        elevation: 1,
        focusElevation: 2,
        hoverElevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          minimumSize: const Size(48, 44),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(48, 44),
          side: BorderSide(color: outline),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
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
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimary;
          }
          return isDark ? const Color(0xFF9C9890) : Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return isDark ? const Color(0xFF2E2D29) : const Color(0xFFDCD8CF);
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: surfaceMuted,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: outline.withAlpha(150)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(color: text, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor:
            isDark ? const Color(0xFFE7E4DC) : const Color(0xFF232220),
        contentTextStyle: TextStyle(
          color: isDark ? const Color(0xFF171715) : const Color(0xFFF6F5F1),
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: Colors.black.withAlpha(isDark ? 95 : 22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.cardBorder),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(textMuted.withAlpha(90)),
        radius: const Radius.circular(999),
        thickness: const WidgetStatePropertyAll(2.5),
      ),
    );
  }
}

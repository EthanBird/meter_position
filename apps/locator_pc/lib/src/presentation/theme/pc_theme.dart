import 'package:flutter/material.dart';

abstract final class PcTheme {
  static const Color _seed = Color(0xFF006C4C);

  static ThemeData light() {
    final ColorScheme colors = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
    );
    final ThemeData base = ThemeData.light(useMaterial3: true);
    final TextTheme textTheme = base.textTheme.apply(
      fontFamily: 'Microsoft YaHei UI',
      fontFamilyFallback: const <String>[
        'Noto Sans CJK SC',
        'Noto Sans SC',
        'PingFang SC',
        'sans-serif',
      ],
    );

    return base.copyWith(
      colorScheme: colors,
      scaffoldBackgroundColor: const Color(0xFFF5F7F6),
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.secondaryContainer,
        useIndicator: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      visualDensity: VisualDensity.standard,
    );
  }
}

import 'package:flutter/material.dart';

import '../utils/json_utils.dart';
import 'field_style.dart';

/// Colors and field style used for one brightness (light or dark).
class FormPalette {
  /// Creates a palette.
  const FormPalette({this.seedColor, this.colors = const {}, this.style});

  /// Parses a palette from JSON.
  factory FormPalette.fromJson(Map<String, dynamic> json) => FormPalette(
    seedColor: FieldStyleConfig.parseColor(json['seedColor']),
    colors: {
      for (final role in _roles)
        if (FieldStyleConfig.parseColor(json[role]) case final Color c) role: c,
    },
    style: json['style'] is Map
        ? FieldStyleConfig.fromJson(
            Map<String, dynamic>.from(json['style'] as Map),
          )
        : null,
  );

  static const _roles = [
    'primary',
    'onPrimary',
    'secondary',
    'onSecondary',
    'surface',
    'onSurface',
    'onSurfaceVariant',
    'outline',
    'error',
    'onError',
  ];

  /// Generates the whole color scheme from one color.
  final Color? seedColor;

  /// Overrides for single color roles (`primary`, `surface`, `error`, …).
  final Map<String, Color> colors;

  /// Field appearance for this brightness only.
  final FieldStyleConfig? style;
}

/// JSON-driven light / dark theming for a form.
///
/// ```json
/// "theme": {
///   "mode": "system",
///   "seedColor": "#3F51B5",
///   "light": {"surface": "#FFFFFF"},
///   "dark": {"seedColor": "#9FA8DA", "style": {"variant": "filled"}},
///   "fontFamily": "Inter",
///   "fieldSpacing": 20
/// }
/// ```
///
/// Without a `mode`, the form follows the surrounding app's theme.
class FormThemeConfig {
  /// Creates a theme config.
  const FormThemeConfig({
    this.mode,
    this.seedColor,
    this.light = const FormPalette(),
    this.dark = const FormPalette(),
    this.fontFamily,
    this.fieldSpacing,
    this.dense,
  });

  /// Parses a theme from JSON.
  factory FormThemeConfig.fromJson(Map<String, dynamic> json) {
    FormPalette palette(Object? raw) => raw is Map
        ? FormPalette.fromJson(Map<String, dynamic>.from(raw))
        : const FormPalette();
    return FormThemeConfig(
      mode: parseMode(json['mode']),
      seedColor: FieldStyleConfig.parseColor(json['seedColor']),
      light: palette(json['light']),
      dark: palette(json['dark']),
      fontFamily: json['fontFamily']?.toString(),
      fieldSpacing: asJsonNum(json['fieldSpacing'])?.toDouble(),
      dense: asJsonBool(json['dense']),
    );
  }

  /// Parses `light`, `dark` or `system`.
  static ThemeMode? parseMode(Object? raw) => switch (raw?.toString()) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => null,
  };

  /// Forced brightness; null follows the app theme.
  final ThemeMode? mode;

  /// Seed color for both brightnesses.
  final Color? seedColor;

  /// Light palette.
  final FormPalette light;

  /// Dark palette.
  final FormPalette dark;

  /// Font family for the form.
  final String? fontFamily;

  /// Vertical gap between fields.
  final double? fieldSpacing;

  /// Dense input decorations.
  final bool? dense;

  /// The palette for [brightness].
  FormPalette palette(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// Builds the [ThemeData] for the form, starting from the app theme.
  /// [mode] overrides the configured mode.
  ThemeData resolve(BuildContext context, {ThemeMode? mode}) {
    final base = Theme.of(context);
    final brightness = switch (mode ?? this.mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
      null => base.brightness,
    };
    final sameBrightness = brightness == base.brightness;
    final colors = palette(brightness).colors;
    final seed = palette(brightness).seedColor ?? seedColor;
    if (sameBrightness &&
        seed == null &&
        colors.isEmpty &&
        fontFamily == null) {
      return base;
    }

    var scheme = seed == null && sameBrightness
        ? base.colorScheme
        : ColorScheme.fromSeed(
            seedColor: seed ?? base.colorScheme.primary,
            brightness: brightness,
          );
    scheme = scheme.copyWith(
      primary: colors['primary'],
      onPrimary: colors['onPrimary'],
      secondary: colors['secondary'],
      onSecondary: colors['onSecondary'],
      surface: colors['surface'],
      onSurface: colors['onSurface'],
      onSurfaceVariant: colors['onSurfaceVariant'],
      outline: colors['outline'],
      error: colors['error'],
      onError: colors['onError'],
    );

    if (sameBrightness) {
      // Keep the app's component themes; only swap colors and font.
      return base.copyWith(
        colorScheme: scheme,
        textTheme: base.textTheme.apply(
          fontFamily: fontFamily,
          bodyColor: colors['onSurface'],
          displayColor: colors['onSurface'],
        ),
      );
    }
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: base.useMaterial3,
      platform: base.platform,
      visualDensity: base.visualDensity,
      fontFamily: fontFamily ?? base.textTheme.bodyMedium?.fontFamily,
      extensions: base.extensions.values,
    );
  }
}

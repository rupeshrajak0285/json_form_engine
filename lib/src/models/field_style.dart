import 'package:flutter/material.dart';

import '../utils/json_utils.dart';

/// Visual variant of an input field, selectable from JSON.
enum FieldStyleVariant {
  /// Classic outlined border (Material `OutlineInputBorder`).
  outlined,

  /// Pill-shaped outlined border (large corner radius).
  rounded,

  /// Filled background with no visible border.
  filled,

  /// Single underline (classic Material).
  underline,

  /// No border at all.
  none;

  /// Parses a variant name from JSON (`"rounded"`, `"filled"`, …).
  static FieldStyleVariant? fromString(String? raw) {
    if (raw == null) return null;
    for (final v in FieldStyleVariant.values) {
      if (v.name == raw.toLowerCase().trim()) return v;
    }
    return null;
  }
}

/// JSON-configurable field appearance. Can be set at three levels — app
/// theme ([DynamicFormThemeData.defaultFieldStyle]), form root
/// (`"style": {...}` in the form JSON) and per field (`"style"` /
/// `"decoration"` on the field) — merged in that order, most specific wins.
///
/// ```json
/// {
///   "style": {
///     "variant": "rounded",
///     "fillColor": "#F1F3FF",
///     "borderColor": "#3F51B5",
///     "borderRadius": 24,
///     "textStyle": {"fontSize": 16, "fontWeight": "w600"}
///   }
/// }
/// ```
class FieldStyleConfig {
  /// Creates a style config.
  const FieldStyleConfig({
    this.variant,
    this.borderRadius,
    this.fillColor,
    this.borderColor,
    this.focusedBorderColor,
    this.borderWidth,
    this.dense,
    this.contentPadding,
    this.labelBehavior,
    this.textStyle,
    this.labelStyle,
    this.hintStyle,
    this.dynamicColors = const {},
    this.light,
    this.dark,
  });

  /// Parses a style config from a JSON map.
  factory FieldStyleConfig.fromJson(Map<String, dynamic> json) {
    EdgeInsets? edge(Object? raw) {
      if (raw is num) return EdgeInsets.all(raw.toDouble());
      if (raw is Map) {
        final m = Map<String, dynamic>.from(raw);
        double d(String k) => (m[k] as num?)?.toDouble() ?? 0;
        return EdgeInsets.fromLTRB(
          d('left'),
          d('top'),
          d('right'),
          d('bottom'),
        );
      }
      return null;
    }

    FieldStyleConfig? nested(Object? raw) => raw is Map
        ? FieldStyleConfig.fromJson(Map<String, dynamic>.from(raw))
        : null;

    // Theme roles and light/dark pairs need a theme, so keep them raw.
    final dynamicColors = <String, Object>{};
    void collect(String key, Object? raw) {
      if (raw is Map || (raw is String && _roles.containsKey(raw))) {
        dynamicColors[key] = raw!;
      }
    }

    for (final key in ['fillColor', 'borderColor', 'focusedBorderColor']) {
      collect(key, json[key]);
    }
    for (final key in ['textStyle', 'labelStyle', 'hintStyle']) {
      if (json[key] case final Map<dynamic, dynamic> style) {
        collect(key, style['color']);
      }
    }

    return FieldStyleConfig(
      dynamicColors: dynamicColors,
      light: nested(json['light']),
      dark: nested(json['dark']),
      variant: FieldStyleVariant.fromString(
        (json['variant'] ?? json['type'])?.toString(),
      ),
      borderRadius: asJsonNum(
        json['borderRadius'] ?? json['radius'],
      )?.toDouble(),
      fillColor: parseColor(json['fillColor']),
      borderColor: parseColor(json['borderColor']),
      focusedBorderColor: parseColor(json['focusedBorderColor']),
      borderWidth: asJsonNum(json['borderWidth'])?.toDouble(),
      dense: asJsonBool(json['dense']),
      contentPadding: edge(json['contentPadding']),
      labelBehavior: json['labelBehavior']?.toString(),
      textStyle: parseTextStyle(json['textStyle']),
      labelStyle: parseTextStyle(json['labelStyle']),
      hintStyle: parseTextStyle(json['hintStyle']),
    );
  }

  /// Border/background variant.
  final FieldStyleVariant? variant;

  /// Corner radius (defaults per variant: outlined 8, filled 12, rounded 28).
  final double? borderRadius;

  /// Background fill color (implies `filled: true`).
  final Color? fillColor;

  /// Border color in the enabled state.
  final Color? borderColor;

  /// Border color when focused (defaults to the theme primary color).
  final Color? focusedBorderColor;

  /// Border stroke width.
  final double? borderWidth;

  /// Dense layout.
  final bool? dense;

  /// Inner content padding.
  final EdgeInsets? contentPadding;

  /// `auto` (float on focus), `always`, or `never`.
  final String? labelBehavior;

  /// Style of the entered text.
  final TextStyle? textStyle;

  /// Style of the label.
  final TextStyle? labelStyle;

  /// Style of the hint.
  final TextStyle? hintStyle;

  /// Colors that depend on the active theme, by property name. Each is a
  /// theme role (`"primary"`, `"surfaceContainer"`, …) or a
  /// `{"light": "#...", "dark": "#..."}` pair. See [resolve].
  final Map<String, Object> dynamicColors;

  /// Extra overrides applied only in light mode.
  final FieldStyleConfig? light;

  /// Extra overrides applied only in dark mode.
  final FieldStyleConfig? dark;

  static final Map<String, Color Function(ColorScheme)> _roles = {
    'primary': (c) => c.primary,
    'onPrimary': (c) => c.onPrimary,
    'primaryContainer': (c) => c.primaryContainer,
    'onPrimaryContainer': (c) => c.onPrimaryContainer,
    'secondary': (c) => c.secondary,
    'secondaryContainer': (c) => c.secondaryContainer,
    'tertiary': (c) => c.tertiary,
    'surface': (c) => c.surface,
    'surfaceContainer': (c) => c.surfaceContainer,
    'surfaceContainerHigh': (c) => c.surfaceContainerHigh,
    'surfaceContainerHighest': (c) => c.surfaceContainerHighest,
    'onSurface': (c) => c.onSurface,
    'onSurfaceVariant': (c) => c.onSurfaceVariant,
    'outline': (c) => c.outline,
    'outlineVariant': (c) => c.outlineVariant,
    'error': (c) => c.error,
  };

  /// Turns theme roles and light/dark values into concrete colors for
  /// [scheme].
  FieldStyleConfig resolve(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final variation = isDark ? dark : light;
    if (dynamicColors.isEmpty && variation == null) return this;

    Color? color(Object? raw) {
      if (raw is Map) return color(raw[isDark ? 'dark' : 'light']);
      final role = _roles[raw];
      return role != null ? role(scheme) : parseColor(raw);
    }

    TextStyle? text(TextStyle? style, String key) =>
        dynamicColors.containsKey(key)
        ? (style ?? const TextStyle()).copyWith(
            color: color(dynamicColors[key]),
          )
        : style;

    return merge([
      this,
      FieldStyleConfig(
        fillColor: color(dynamicColors['fillColor']),
        borderColor: color(dynamicColors['borderColor']),
        focusedBorderColor: color(dynamicColors['focusedBorderColor']),
        textStyle: text(textStyle, 'textStyle'),
        labelStyle: text(labelStyle, 'labelStyle'),
        hintStyle: text(hintStyle, 'hintStyle'),
      ),
      variation?.resolve(scheme),
    ]);
  }

  /// Whether any property is set.
  bool get isNotEmpty =>
      variant != null ||
      borderRadius != null ||
      fillColor != null ||
      borderColor != null ||
      focusedBorderColor != null ||
      borderWidth != null ||
      dense != null ||
      contentPadding != null ||
      labelBehavior != null ||
      textStyle != null ||
      labelStyle != null ||
      hintStyle != null;

  /// Merges [layers] left to right — later non-null properties win.
  static FieldStyleConfig merge(List<FieldStyleConfig?> layers) {
    var result = const FieldStyleConfig();
    for (final layer in layers) {
      if (layer == null) continue;
      result = FieldStyleConfig(
        variant: layer.variant ?? result.variant,
        borderRadius: layer.borderRadius ?? result.borderRadius,
        fillColor: layer.fillColor ?? result.fillColor,
        borderColor: layer.borderColor ?? result.borderColor,
        focusedBorderColor:
            layer.focusedBorderColor ?? result.focusedBorderColor,
        borderWidth: layer.borderWidth ?? result.borderWidth,
        dense: layer.dense ?? result.dense,
        contentPadding: layer.contentPadding ?? result.contentPadding,
        labelBehavior: layer.labelBehavior ?? result.labelBehavior,
        textStyle: layer.textStyle ?? result.textStyle,
        labelStyle: layer.labelStyle ?? result.labelStyle,
        hintStyle: layer.hintStyle ?? result.hintStyle,
      );
    }
    return result;
  }

  /// Parses `#RGB`, `#RRGGBB`, `#AARRGGBB` or `0xAARRGGBB` color strings.
  static Color? parseColor(Object? raw) {
    if (raw == null) return null;
    if (raw is Map) return null;
    var s = raw.toString().trim().replaceFirst('#', '').replaceFirst('0x', '');
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    if (s.length == 6) s = 'FF$s';
    if (s.length != 8) return null;
    final value = int.tryParse(s, radix: 16);
    return value == null ? null : Color(value);
  }

  /// Parses a text style map: `{"fontSize": 16, "color": "#333333",
  /// "fontWeight": "bold" | "w600", "italic": true, "letterSpacing": 1}`.
  static TextStyle? parseTextStyle(Object? raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);
    FontWeight? weight;
    final w = m['fontWeight']?.toString();
    if (w != null) {
      weight = switch (w) {
        'bold' => FontWeight.bold,
        'normal' => FontWeight.normal,
        'w100' => FontWeight.w100,
        'w200' => FontWeight.w200,
        'w300' => FontWeight.w300,
        'w400' => FontWeight.w400,
        'w500' => FontWeight.w500,
        'w600' => FontWeight.w600,
        'w700' => FontWeight.w700,
        'w800' => FontWeight.w800,
        'w900' => FontWeight.w900,
        _ => FontWeight.normal,
      };
    }
    return TextStyle(
      fontSize: asJsonNum(m['fontSize'])?.toDouble(),
      color: parseColor(m['color']),
      fontWeight: weight,
      fontStyle: m['italic'] == true ? FontStyle.italic : null,
      letterSpacing: asJsonNum(m['letterSpacing'])?.toDouble(),
    );
  }
}

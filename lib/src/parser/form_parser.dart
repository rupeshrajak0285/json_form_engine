import 'dart:convert';

import '../models/form_config.dart';
import 'json_schema_converter.dart';

/// Turns many kinds of input into a [FormConfig].
class FormParser {
  const FormParser._();

  /// Parses [source], which may be:
  ///
  /// * a JSON string,
  /// * a form map with `fields` or `steps`,
  /// * a plain list of fields,
  /// * a standard JSON Schema object (detected by its `properties`),
  /// * a ready [FormConfig].
  ///
  /// Any text such as `label` or `hint` can be a map of translations, for
  /// example `{"en": "Name", "hi": "नाम"}`; [locale] picks the entry.
  ///
  /// Throws [FormatException] with a descriptive message on invalid input.
  static FormConfig parse(Object source, {String locale = 'en'}) {
    if (source is FormConfig) return source;
    final Object? decoded = source is String ? jsonDecode(source) : source;
    if (decoded is List && decoded.every((e) => e is Map)) {
      return parse({'fields': decoded}, locale: locale);
    }
    if (decoded is! Map) {
      throw const FormatException(
        'Form JSON must be an object with a "fields" or "steps" list, '
        'a list of fields, or a JSON Schema.',
      );
    }
    var map = Map<String, dynamic>.from(decoded);
    if (JsonSchemaConverter.isSchema(map)) {
      map = JsonSchemaConverter.fromSchema(map);
    }
    return FormConfig.fromJson(
      Map<String, dynamic>.from(_localize(map, locale)! as Map),
    );
  }

  /// Builds an edit form for any plain [record], guessing each field type
  /// from its value: `FormParser.fromData({'name': 'Asha', 'age': 30})`.
  static FormConfig fromData(Map<String, dynamic> record) =>
      FormConfig.fromJson(JsonSchemaConverter.fromData(record));

  static const _textKeys = {
    'label',
    'hint',
    'helperText',
    'title',
    'subtitle',
    'description',
    'message',
    'submitLabel',
    'addLabel',
    'itemLabel',
    'discardTitle',
    'discardMessage',
  };

  // User data is copied as-is: a record may have its own "title" map.
  static const _dataKeys = {
    'data',
    'initialData',
    'initialValue',
    'defaultValue',
    'value',
    'extra',
  };

  static Object? _localize(Object? node, String locale) {
    if (node is List) return [for (final e in node) _localize(e, locale)];
    if (node is! Map) return node;
    return <String, dynamic>{
      for (final e in node.entries)
        e.key.toString(): _dataKeys.contains(e.key)
            ? e.value
            : _textKeys.contains(e.key) && e.value is Map
            ? _pick(e.value as Map, locale)
            : _localize(e.value, locale),
    };
  }

  static String? _pick(Map<dynamic, dynamic> texts, String locale) =>
      (texts[locale] ??
              texts[locale.split(RegExp('[-_]')).first] ??
              texts['en'] ??
              texts.values.firstOrNull)
          ?.toString();
}

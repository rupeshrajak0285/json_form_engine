/// Converts standard JSON Schema, or a plain sample record, into this
/// package's form JSON.
class JsonSchemaConverter {
  JsonSchemaConverter._(this._root);

  final Map<String, dynamic> _root;

  /// Whether [json] looks like a JSON Schema instead of a form definition.
  static bool isSchema(Map<String, dynamic> json) =>
      json['properties'] is Map &&
      !json.containsKey('fields') &&
      !json.containsKey('steps');

  /// Converts an object schema to form JSON. Supports `type`, `format`,
  /// `enum`, `oneOf`/`const`, `required`, numeric and length limits,
  /// `pattern`, `default`, nested objects, arrays and local `$ref`s. Put
  /// form-specific keys in `x-ui`, for example `"x-ui": {"type": "slider"}`.
  static Map<String, dynamic> fromSchema(Map<String, dynamic> schema) {
    final converter = JsonSchemaConverter._(schema);
    return {
      if (schema[r'$id'] != null) 'id': schema[r'$id'],
      if (schema['title'] != null) 'title': schema['title'],
      if (schema['description'] != null) 'description': schema['description'],
      'fields': converter._fields(schema, '', 0),
      ..._map(schema['x-ui']),
    };
  }

  /// Infers an editable form from a sample [record], prefilled with it.
  static Map<String, dynamic> fromData(Map<String, dynamic> record) => {
    'fields': _infer(record, ''),
    'data': record,
  };

  static Map<String, dynamic> _map(Object? raw) =>
      raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

  /// `firstName` / `first_name` to `First name`.
  static String humanize(String key) {
    final words = key
        .replaceAllMapped(RegExp('([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll(RegExp(r'[_\-\s]+'), ' ')
        .trim()
        .toLowerCase();
    return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
  }

  Map<String, dynamic> _deref(Object? raw) {
    var schema = _map(raw);
    for (var i = 0; i < 20; i++) {
      final ref = schema[r'$ref'];
      if (ref is! String) return schema;
      if (!ref.startsWith('#/')) {
        throw FormatException('Only local \$ref is supported: $ref');
      }
      Object? target = _root;
      for (final part in ref.substring(2).split('/')) {
        target = target is Map ? target[part] : null;
      }
      if (target is! Map) throw FormatException('Unresolved \$ref: $ref');
      schema = {..._map(target), ...schema..remove(r'$ref')};
    }
    throw const FormatException('Circular \$ref');
  }

  List<Map<String, dynamic>> _fields(
    Map<String, dynamic> schema,
    String prefix,
    int depth,
  ) {
    if (depth > 12) {
      throw const FormatException('JSON Schema is nested too deeply');
    }
    final required = (schema['required'] as List? ?? const []).toSet();
    return [
      for (final e in _map(schema['properties']).entries)
        _field(e.key, _deref(e.value), prefix, required.contains(e.key), depth),
    ];
  }

  Map<String, dynamic> _field(
    String key,
    Map<String, dynamic> s,
    String prefix,
    bool required,
    int depth,
  ) {
    final id = '$prefix$key';
    final rawType = s['type'];
    final type = rawType is List
        ? rawType.firstWhere((t) => t != 'null', orElse: () => 'string')
        : rawType ?? (s['properties'] is Map ? 'object' : 'string');
    final field = <String, dynamic>{
      'id': id,
      if (prefix.isNotEmpty) 'name': key,
      'label': s['title'] ?? humanize(key),
      if (s['description'] != null) 'helperText': s['description'],
      if (s['default'] != null) 'defaultValue': s['default'],
      if (s['readOnly'] == true) 'readOnly': true,
      if (required && type != 'object' && type != 'boolean') 'required': true,
    };
    final options = _options(s);
    if (options != null) {
      field.addAll({'type': 'dropdown', 'items': options});
    } else {
      switch (type) {
        case 'boolean':
          field['type'] = 'switch';
        case 'integer' || 'number':
          field['type'] = type == 'integer' ? 'number' : 'decimal';
          field['validators'] = [
            if (s['minimum'] != null) {'type': 'min', 'value': s['minimum']},
            if (s['maximum'] != null) {'type': 'max', 'value': s['maximum']},
          ];
        case 'object':
          field.addAll({
            'type': 'group',
            'nested': true,
            'fields': _fields(s, '$id.', depth + 1),
          });
        case 'array':
          final items = _deref(s['items']);
          final choices = _options(items);
          if (choices != null) {
            field.addAll({'type': 'multiselect', 'items': choices});
          } else {
            field.addAll({
              'type': 'repeater',
              if (s['minItems'] != null) 'minItems': s['minItems'],
              if (s['maxItems'] != null) 'maxItems': s['maxItems'],
              if (items['properties'] is! Map) 'scalar': true,
              'fields': items['properties'] is Map
                  ? _fields(items, '', depth + 1)
                  : [_field('value', items, '', true, depth + 1)],
            });
          }
        default:
          field['type'] = switch (s['format']) {
            'email' => 'email',
            'uri' || 'url' => 'url',
            'date' => 'date',
            'time' => 'time',
            'date-time' => 'datetime',
            'password' => 'password',
            _ => 'text',
          };
          if (s['format'] == 'email' || field['type'] == 'url') {
            field['validators'] = [field['type']];
          }
          for (final k in ['minLength', 'maxLength']) {
            if (s[k] != null) field[k] = s[k];
          }
          if (s['pattern'] != null) field['regex'] = s['pattern'];
      }
    }
    return field..addAll(_map(s['x-ui']));
  }

  static List<Map<String, dynamic>>? _options(Map<String, dynamic> s) {
    if (s['enum'] case final List<dynamic> values) {
      return [
        for (final v in values)
          if (v != null) {'label': '$v', 'value': v},
      ];
    }
    final oneOf = s['oneOf'] ?? s['anyOf'];
    if (oneOf is List &&
        oneOf.isNotEmpty &&
        oneOf.every((e) => e is Map && e.containsKey('const'))) {
      return [
        for (final e in oneOf.cast<Map<dynamic, dynamic>>())
          {'label': '${e['title'] ?? e['const']}', 'value': e['const']},
      ];
    }
    return null;
  }

  static List<Map<String, dynamic>> _infer(
    Map<String, dynamic> record,
    String prefix,
  ) => [
    for (final e in record.entries)
      {
        'id': '$prefix${e.key}',
        if (prefix.isNotEmpty) 'name': e.key,
        'label': humanize(e.key),
        ..._inferType(e.value, '$prefix${e.key}.'),
      },
  ];

  static Map<String, dynamic> _inferType(Object? value, String prefix) {
    switch (value) {
      case bool():
        return {'type': 'switch'};
      case int():
        return {'type': 'number'};
      case num():
        return {'type': 'decimal'};
      case Map():
        return {
          'type': 'group',
          'nested': true,
          'fields': _infer(_map(value), prefix),
        };
      case List() when value.isNotEmpty && value.every((e) => e is Map):
        final template = <String, dynamic>{
          for (final row in value) ..._map(row),
        };
        return {'type': 'repeater', 'fields': _infer(template, '')};
      case List():
        return {'type': 'multiselect', 'items': value.toSet().toList()};
      case final String s:
        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return {'type': 'date'};
        if (RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(s)) {
          return {'type': 'datetime'};
        }
        if (RegExp(r'^\S+@\S+\.\S+$').hasMatch(s)) {
          return {
            'type': 'email',
            'validators': ['email'],
          };
        }
        if (RegExp('^https?://').hasMatch(s)) {
          return {
            'type': 'url',
            'validators': ['url'],
          };
        }
        return {
          'type': s.length > 80 || s.contains('\n') ? 'textarea' : 'text',
        };
      default:
        return {'type': 'text'};
    }
  }
}

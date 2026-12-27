import 'package:flutter/foundation.dart';

import '../models/field_config.dart';
import '../models/form_config.dart';
import '../utils/json_utils.dart';
import 'dynamic_form_controller.dart';

/// One row of a repeater: a small form with its own controller.
class RepeaterRow {
  RepeaterRow._(this.id, this.controller);

  /// Stable identity, unique within the repeater.
  final int id;

  /// Controls the fields of this row.
  final DynamicFormController controller;
}

/// Manages the rows of a `repeater` field and keeps them in sync with the
/// parent form value: a list of maps, or a plain list of values when the
/// field sets `"scalar": true` and has a single child field.
class RepeaterController {
  /// Creates the rows controller for [field], owned by [parent].
  RepeaterController(this.parent, this.field);

  /// The form that owns this repeater.
  final DynamicFormController parent;

  /// The repeater field; its `fields` are the row template.
  final FieldConfig field;

  /// Bumped when rows are added, removed or moved.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final List<RepeaterRow> _rows = [];
  int _nextId = 0;
  bool _pushing = false;

  /// Current rows.
  List<RepeaterRow> get rows => List.unmodifiable(_rows);

  /// Fewest rows allowed (`minItems`).
  int get minItems => field.ex<int>('minItems') ?? 0;

  /// Most rows allowed (`maxItems`), or null for no limit.
  int? get maxItems => field.ex<int>('maxItems');

  /// Whether another row may be added.
  bool get canAdd => maxItems == null || _rows.length < maxItems!;

  /// Whether a row may be removed.
  bool get canRemove => _rows.length > minItems;

  bool get _scalar =>
      field.fields.length == 1 && (field.ex<bool>('scalar') ?? false);

  /// The value of every row.
  List<Object?> get data => [
    for (final r in _rows)
      _scalar
          ? r.controller.getValue(field.fields.single.id)
          : r.controller.getFormData(),
  ];

  /// Applies a language change to every row.
  void setLocale(String locale) {
    for (final r in _rows) {
      r.controller.setLocale(locale);
    }
  }

  /// Appends a row, optionally prefilled. Does nothing at [maxItems].
  void add([Map<String, dynamic> initial = const {}]) {
    if (!canAdd) return;
    _rows.add(_createRow(initial));
    revision.value++;
    _push();
  }

  /// Removes the row at [index]. Does nothing at [minItems].
  void removeAt(int index) {
    if (!canRemove) return;
    final row = _rows.removeAt(index);
    revision.value++;
    _push();
    row.controller.dispose();
  }

  /// Moves a row from [from] to [to].
  void move(int from, int to) {
    _rows.insert(to, _rows.removeAt(from));
    revision.value++;
    _push();
  }

  /// Validates every row; true when all are valid.
  bool validate() {
    var valid = true;
    for (final r in _rows) {
      if (!r.controller.validate()) valid = false;
    }
    return valid;
  }

  /// Rebuilds the rows from an outside change of the parent value. Returns
  /// the normalized data (with [minItems] rows filled in).
  List<Object?>? sync(Object? value) {
    if (_pushing) return null;
    final incoming = [
      for (final e in value is List ? value : const <Object?>[])
        if (_scalar)
          {field.fields.single.id: e}
        else if (e is Map)
          Map<String, dynamic>.from(e),
    ];
    if (_rows.length == incoming.length &&
        _rows.length >= minItems &&
        deepJsonEquals(data, value)) {
      return null;
    }
    final old = [..._rows];
    _rows
      ..clear()
      ..addAll(incoming.map(_createRow));
    while (_rows.length < minItems) {
      _rows.add(_createRow(const {}));
    }
    revision.value++;
    for (final r in old) {
      r.controller.dispose();
    }
    return _rows.isEmpty ? null : data;
  }

  RepeaterRow _createRow(Map<String, dynamic> initial) {
    final controller = parent.createChild()
      ..attach(
        FormConfig(
          fields: field.fields,
          initialData: initial,
          style: parent.config?.style,
          theme: parent.config?.theme,
        ),
      );
    controller.addListener(_push);
    return RepeaterRow._(_nextId++, controller);
  }

  void _push() {
    if (_pushing) return;
    _pushing = true;
    try {
      parent.setValue(field.id, data);
    } finally {
      _pushing = false;
    }
  }

  /// Releases every row.
  void dispose() {
    for (final r in _rows) {
      r.controller.dispose();
    }
    _rows.clear();
    revision.dispose();
  }
}

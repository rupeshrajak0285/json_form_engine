import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../theme/dynamic_form_theme.dart';
import '../utils/json_utils.dart';
import 'field_wrapper.dart';

/// Responsive grid math shared by the form, groups, steps and repeaters.
class FieldGrid extends StatelessWidget {
  /// Lays out [fields] in the given number of [columns].
  const FieldGrid({
    super.key,
    required this.fields,
    required this.controller,
    this.columns,
  });

  /// Fields to lay out.
  final List<FieldConfig> fields;

  /// Owning form controller.
  final DynamicFormController controller;

  /// A number, or a map per width class (see `FormConfig.columns`).
  final Object? columns;

  /// Resolves a `columns` value for the available [width].
  static int resolveColumns(Object? columns, double width) {
    Object? value = columns;
    if (columns is Map) {
      value = columns['compact'] ?? 1;
      if (width >= 600) value = columns['medium'] ?? value;
      if (width >= 840) value = columns['expanded'] ?? value;
    }
    return (asJsonNum(value)?.toInt() ?? 1).clamp(1, 12);
  }

  static const _fullWidth = {
    FieldType.sectionHeader,
    FieldType.divider,
    FieldType.spacer,
    FieldType.expansion,
    FieldType.group,
    FieldType.repeater,
  };

  /// Columns covered by [field] in a grid of [columns].
  static int spanOf(FieldConfig field, int columns) =>
      (field.ex<int>('span') ?? (_fullWidth.contains(field.type) ? columns : 1))
          .clamp(1, columns);

  /// Splits [fields] into rows of at most [columns] columns.
  static List<List<FieldConfig>> pack(List<FieldConfig> fields, int columns) {
    final rows = <List<FieldConfig>>[];
    var used = columns;
    for (final field in fields) {
      if (field.type == FieldType.hidden) continue;
      final span = spanOf(field, columns);
      if (used + span > columns) {
        rows.add([]);
        used = 0;
      }
      rows.last.add(field);
      used += span;
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    Widget column(int count) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in pack(fields, count))
          FieldRow(
            key: row.first.id.isEmpty ? null : ValueKey(row.first.id),
            fields: row,
            controller: controller,
            columns: count,
          ),
      ],
    );
    if (columns == null) return column(1);
    return LayoutBuilder(
      builder: (context, constraints) =>
          column(resolveColumns(columns, constraints.maxWidth)),
    );
  }
}

/// One grid row. Hidden fields give their space to the ones after them.
class FieldRow extends StatelessWidget {
  /// Creates a row.
  const FieldRow({
    super.key,
    required this.fields,
    required this.controller,
    required this.columns,
  });

  /// Fields in this row.
  final List<FieldConfig> fields;

  /// Owning form controller.
  final DynamicFormController controller;

  /// Total columns of the grid.
  final int columns;

  @override
  Widget build(BuildContext context) {
    if (columns == 1) {
      return FieldWrapper(field: fields.first, controller: controller);
    }
    final present = [
      for (final f in fields)
        if (f.id.isEmpty || controller.hasField(f.id)) f,
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final f in present)
          if (f.id.isNotEmpty) controller.state(f.id).visible,
      ]),
      builder: (context, _) {
        final shown = [
          for (final f in present)
            if (f.id.isEmpty ||
                (controller.hasField(f.id) &&
                    controller.state(f.id).visible.value))
              f,
        ];
        final used = shown.fold(
          0,
          (sum, f) => sum + FieldGrid.spanOf(f, columns),
        );
        final gap = DynamicFormTheme.of(context).fieldSpacing;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, f) in shown.indexed)
              Expanded(
                key: f.id.isEmpty ? null : ValueKey(f.id),
                flex: FieldGrid.spanOf(f, columns),
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: i == 0 ? 0 : gap),
                  child: FieldWrapper(field: f, controller: controller),
                ),
              ),
            if (shown.isNotEmpty && used < columns)
              Spacer(flex: columns - used),
          ],
        );
      },
    );
  }
}

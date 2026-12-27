import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../models/field_style.dart';
import '../models/field_type.dart';
import '../utils/json_utils.dart';
import 'field_label.dart';

/// Renderer for slider, rangeSlider, rating and stepper fields.
class DynamicSliderField extends StatelessWidget {
  /// Creates a slider-family field.
  const DynamicSliderField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  static double _number(Object? value, double fallback) =>
      asJsonNum(value)?.toDouble() ?? fallback;

  // Fine-grained sliders need their decimals in the value bubble.
  static String _text(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final state = controller.state(field.id);
    final min = field.ex<double>('min') ?? 0;
    final max = math.max(min, field.ex<double>('max') ?? 100);
    final divisions = field.ex<int>('divisions');

    return ValueListenableBuilder<Object?>(
      valueListenable: state.value,
      builder: (context, value, _) => ValueListenableBuilder<bool>(
        valueListenable: state.enabled,
        builder: (context, isEnabled, _) => ValueListenableBuilder<String?>(
          valueListenable: state.error,
          builder: (context, error, _) {
            final enabled = isEnabled && !field.readOnly;
            Widget body;
            switch (field.type) {
              case FieldType.rangeSlider:
                final list = value is List && value.length == 2
                    ? value
                    : [min, max];
                final low = _number(list.first, min).clamp(min, max);
                final range = RangeValues(
                  low,
                  _number(list.last, max).clamp(low, max),
                );
                body = RangeSlider(
                  values: range,
                  min: min,
                  max: max,
                  divisions: divisions,
                  labels: RangeLabels(_text(range.start), _text(range.end)),
                  onChanged: enabled
                      ? (v) => controller.setValue(field.id, [v.start, v.end])
                      : null,
                );
              case FieldType.rating:
                final count = field.ex<int>('count') ?? 5;
                final rating = asJsonNum(value)?.toInt() ?? 0;
                body = Wrap(
                  children: [
                    for (var i = 1; i <= count; i++)
                      IconButton(
                        icon: Icon(
                          i <= rating ? Icons.star : Icons.star_border,
                          color: i <= rating
                              ? FieldStyleConfig.parseColor(
                                      field.extra['color'],
                                    ) ??
                                    Colors.amber
                              : null,
                        ),
                        tooltip: '$i',
                        onPressed: enabled
                            ? () => controller.setValue(
                                field.id,
                                i == rating ? null : i,
                              )
                            : null,
                      ),
                  ],
                );
              case FieldType.stepper:
                final step = field.ex<num>('step') ?? 1;
                final n = asJsonNum(value) ?? min.toInt();
                body = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.outlined(
                      icon: const Icon(Icons.remove),
                      tooltip: '-$step',
                      onPressed: enabled && n - step >= min
                          ? () => controller.setValue(field.id, n - step)
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '$n',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton.outlined(
                      icon: const Icon(Icons.add),
                      tooltip: '+$step',
                      onPressed: enabled && n + step <= max
                          ? () => controller.setValue(field.id, n + step)
                          : null,
                    ),
                  ],
                );
              default: // slider
                final v = _number(value, min).clamp(min, max);
                body = Slider(
                  value: v,
                  min: min,
                  max: max,
                  divisions: divisions,
                  label: _text(v),
                  onChanged: enabled
                      ? (nv) => controller.setValue(field.id, nv)
                      : null,
                );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FieldLabel(field: field),
                body,
                FieldErrorText(error),
              ],
            );
          },
        ),
      ),
    );
  }
}

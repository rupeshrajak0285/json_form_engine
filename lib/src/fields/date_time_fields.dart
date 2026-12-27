import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import 'decoration_helper.dart';

/// Renderer for date, time and datetime picker fields.
///
/// Values are stored as ISO-8601 strings (`2026-07-24`, `14:30`,
/// `2026-07-24T14:30`) so form data stays JSON-serializable.
class DynamicDateTimeField extends StatelessWidget {
  /// Creates a date/time field.
  const DynamicDateTimeField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  // `firstDate` / `lastDate`: an ISO date, "today", or days from today
  // such as "+30" and "-7".
  DateTime? _limit(String key, DateTime now) {
    final raw = field.extra[key]?.toString().trim();
    if (raw == null) return null;
    if (raw == 'today') return DateUtils.dateOnly(now);
    if (RegExp(r'^[+-]\d+$').hasMatch(raw)) {
      return DateUtils.addDaysToDate(DateUtils.dateOnly(now), int.parse(raw));
    }
    return DateTime.tryParse(raw);
  }

  static TimeOfDay _timeOf(String raw) {
    final m = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw);
    if (m == null) return TimeOfDay.now();
    return TimeOfDay(
      hour: int.parse(m[1]!).clamp(0, 23),
      minute: int.parse(m[2]!).clamp(0, 59),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final raw = controller.getValue(field.id)?.toString() ?? '';
    final current = DateTime.tryParse(raw);
    final first = _limit('firstDate', now) ?? DateTime(now.year - 100);
    var last = _limit('lastDate', now) ?? DateTime(now.year + 100);
    if (last.isBefore(first)) last = first;

    String two(int n) => n.toString().padLeft(2, '0');

    if (field.type == FieldType.time) {
      final t = await showTimePicker(
        context: context,
        initialTime: _timeOf(raw),
      );
      if (t != null) {
        controller.setValue(field.id, '${two(t.hour)}:${two(t.minute)}');
      }
      return;
    }

    final d = await showDatePicker(
      context: context,
      // The picker asserts when the initial date is out of range.
      initialDate: (current ?? now).isBefore(first)
          ? first
          : (current ?? now).isAfter(last)
          ? last
          : current ?? now,
      firstDate: first,
      lastDate: last,
    );
    if (d == null) return;
    if (field.type == FieldType.date) {
      controller.setValue(field.id, '${d.year}-${two(d.month)}-${two(d.day)}');
      return;
    }
    if (!context.mounted) return;
    final t = await showTimePicker(context: context, initialTime: _timeOf(raw));
    if (t == null) return; // Cancelled: keep the old value.
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    controller.setValue(
      field.id,
      '${dt.year}-${two(dt.month)}-${two(dt.day)}T${two(dt.hour)}:${two(dt.minute)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.state(field.id);
    final icon = field.type == FieldType.time
        ? Icons.access_time
        : Icons.calendar_today;

    return ValueListenableBuilder<Object?>(
      valueListenable: state.value,
      builder: (context, value, _) => ValueListenableBuilder<String?>(
        valueListenable: state.error,
        builder: (context, error, _) => ValueListenableBuilder<bool>(
          valueListenable: state.enabled,
          builder: (context, enabled, _) => TextFormField(
            // Rebuilt per value, so no text controller has to be disposed.
            key: ValueKey(value),
            initialValue: value?.toString() ?? '',
            focusNode: state.focusNode,
            readOnly: true,
            enabled: enabled,
            decoration: buildFieldDecoration(
              context,
              field,
              controller,
              errorText: error,
              suffix: Icon(icon),
            ),
            onTap: enabled && !field.readOnly && field.compute == null
                ? () => _pick(context)
                : null,
          ),
        ),
      ),
    );
  }
}

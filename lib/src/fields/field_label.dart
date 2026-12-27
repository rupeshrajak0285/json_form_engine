import 'package:flutter/material.dart';

import '../models/field_config.dart';
import '../theme/dynamic_form_theme.dart';

/// Label above fields that have no input decoration.
class FieldLabel extends StatelessWidget {
  /// Creates a label for [field]; renders nothing without a label.
  const FieldLabel({super.key, required this.field});

  /// Field configuration.
  final FieldConfig field;

  @override
  Widget build(BuildContext context) {
    final label = field.label;
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style:
            DynamicFormTheme.of(context).labelStyle ??
            Theme.of(context).textTheme.titleSmall,
      ),
    );
  }
}

/// Validation error under fields that have no input decoration.
class FieldErrorText extends StatelessWidget {
  /// Shows [error]; renders nothing when it is null.
  const FieldErrorText(this.error, {super.key});

  /// The message.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final message = error;
    if (message == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return DynamicFormTheme.of(context).errorBuilder?.call(context, message) ??
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        );
  }
}

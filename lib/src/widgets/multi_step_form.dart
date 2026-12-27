import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../models/form_config.dart';
import 'field_grid.dart';

/// Wizard renderer used automatically when the JSON has a `steps` list.
///
/// Each step validates its own fields before advancing; the last step
/// submits the whole form.
class MultiStepForm extends StatefulWidget {
  /// Creates a multi-step form.
  const MultiStepForm({
    super.key,
    required this.controller,
    required this.config,
    this.onSubmit,
  });

  /// The form controller.
  final DynamicFormController controller;

  /// Parsed configuration containing [FormConfig.steps].
  final FormConfig config;

  /// Called with valid data when the last step submits.
  final void Function(Map<String, dynamic> data)? onSubmit;

  @override
  State<MultiStepForm> createState() => _MultiStepFormState();
}

class _MultiStepFormState extends State<MultiStepForm> {
  int _current = 0;

  Iterable<FieldConfig> _leaves(List<FieldConfig> fields) sync* {
    for (final f in fields) {
      yield f;
      // Repeater rows are validated by the repeater itself.
      if (f.type != FieldType.repeater) yield* _leaves(f.fields);
    }
  }

  bool _validateStep(int index) {
    var valid = true;
    for (final f in _leaves(widget.config.steps[index].fields)) {
      if (widget.controller.hasField(f.id) &&
          widget.controller.validateField(f.id) != null) {
        valid = false;
      }
    }
    return valid;
  }

  Future<void> _next() async {
    if (!_validateStep(_current)) return;
    if (_current < widget.config.steps.length - 1) {
      setState(() => _current++);
      return;
    }
    final controller = widget.controller;
    final data = controller.hasAsyncValidators
        ? await controller.submitAsync()
        : controller.submit();
    if (data != null || !mounted) return;
    // Show the first step that still has an error.
    final errors = controller.getErrors();
    final step = widget.config.steps.indexWhere(
      (s) => _leaves(s.fields).any((f) => errors[f.id] != null),
    );
    if (step >= 0 && step != _current) setState(() => _current = step);
  }

  @override
  void didUpdateWidget(MultiStepForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New JSON may have fewer steps.
    _current = _current.clamp(0, widget.config.steps.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.controller.l10n;
    return Stepper(
      // Stepper cannot change its number of steps in place.
      key: ValueKey(widget.config.steps.length),
      currentStep: _current,
      onStepContinue: _next,
      onStepCancel: _current > 0 ? () => setState(() => _current--) : null,
      onStepTapped: (i) {
        // Allow going back freely; forward only through validation.
        if (i < _current) setState(() => _current = i);
      },
      controlsBuilder: (context, details) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Row(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: widget.controller.submitting,
              builder: (context, busy, child) => FilledButton(
                onPressed: busy ? null : details.onStepContinue,
                child: child,
              ),
              child: Text(
                _current == widget.config.steps.length - 1
                    ? widget.config.submitLabel ?? l10n.message('submit')
                    : l10n.message('next'),
              ),
            ),
            const SizedBox(width: 8),
            if (details.onStepCancel != null)
              TextButton(
                onPressed: details.onStepCancel,
                child: Text(l10n.message('back')),
              ),
          ],
        ),
      ),
      steps: [
        for (var i = 0; i < widget.config.steps.length; i++)
          Step(
            title: Text(widget.config.steps[i].title),
            subtitle: widget.config.steps[i].subtitle != null
                ? Text(widget.config.steps[i].subtitle!)
                : null,
            isActive: i <= _current,
            state: i < _current ? StepState.complete : StepState.indexed,
            content: FieldGrid(
              fields: widget.config.steps[i].fields,
              controller: widget.controller,
              columns: widget.config.columns,
            ),
          ),
      ],
    );
  }
}

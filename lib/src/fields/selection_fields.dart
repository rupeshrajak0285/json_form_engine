import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../controllers/field_state.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../models/option_item.dart';
import '../theme/dynamic_form_theme.dart';
import 'decoration_helper.dart';
import 'field_label.dart';

/// Rebuild-scoped helper: rebuilds only when this field's state changes.
class _FieldScope extends StatelessWidget {
  const _FieldScope({
    required this.field,
    required this.state,
    required this.builder,
  });

  final FieldConfig field;
  final FieldRuntimeState state;
  final Widget Function(
    BuildContext,
    Object? value,
    String? error,
    bool enabled,
    List<OptionItem> options,
    bool loading,
  )
  builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      state.value,
      state.error,
      state.enabled,
      state.options,
      state.loadingOptions,
      state.optionsError,
    ]),
    builder: (context, _) => builder(
      context,
      state.value.value,
      state.error.value,
      state.enabled.value && !field.readOnly,
      state.options.value,
      state.loadingOptions.value,
    ),
  );
}

/// Renderer for dropdown / multiselect / country / state / city fields.
class DynamicDropdownField extends StatelessWidget {
  /// Creates a dropdown field.
  const DynamicDropdownField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  bool get _multi => field.type == FieldType.multiselect;

  Future<void> _pickMulti(
    BuildContext context,
    List<OptionItem> options,
    List<Object?> selected,
  ) async {
    final result = await showDialog<List<Object?>>(
      context: context,
      builder: (context) {
        final current = [...selected];
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text(field.label ?? controller.l10n.message('select')),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in options)
                    CheckboxListTile(
                      value: current.contains(o.value),
                      title: Text(o.label),
                      enabled: o.enabled,
                      onChanged: (checked) => setState(() {
                        checked ?? false
                            ? current.add(o.value)
                            : current.remove(o.value);
                      }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(controller.l10n.message('cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, current),
                child: Text(controller.l10n.message('ok')),
              ),
            ],
          ),
        );
      },
    );
    if (result != null) controller.setValue(field.id, result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = DynamicFormTheme.of(context);
    return _FieldScope(
      field: field,
      state: controller.state(field.id),
      builder: (context, value, error, enabled, options, loading) {
        if (loading) {
          return theme.loadingBuilder?.call(context) ??
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
        }
        if (controller.state(field.id).optionsError.value != null) {
          return InkWell(
            onTap: () => controller.reloadOptions(field.id),
            child: InputDecorator(
              decoration: buildFieldDecoration(
                context,
                field,
                controller,
                errorText: controller.l10n.message('optionsFailed'),
                suffix: const Icon(Icons.refresh),
              ),
              isEmpty: true,
            ),
          );
        }
        if (_multi) {
          final selected = [...value is List ? value : const <Object?>[]];
          final labels = options
              .where((o) => selected.contains(o.value))
              .map((o) => o.label)
              .join(', ');
          return InkWell(
            onTap: enabled
                ? () => _pickMulti(context, options, selected)
                : null,
            child: InputDecorator(
              decoration: buildFieldDecoration(
                context,
                field,
                controller,
                errorText: error,
                suffix: const Icon(Icons.arrow_drop_down),
              ).copyWith(enabled: enabled),
              isEmpty: selected.isEmpty,
              child: Text(labels),
            ),
          );
        }
        // Repeated values would trip an assertion in the dropdown.
        final seen = <Object?>{};
        final unique = [
          for (final o in options)
            if (seen.add(o.value)) o,
        ];
        return DropdownButtonFormField<Object?>(
          key: ObjectKey(options),
          isExpanded: true,
          initialValue: seen.contains(value) ? value : null,
          focusNode: controller.state(field.id).focusNode,
          decoration: buildFieldDecoration(
            context,
            field,
            controller,
            errorText: error,
          ),
          items: [
            for (final o in unique)
              DropdownMenuItem(
                value: o.value,
                enabled: o.enabled,
                child: Text(o.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: enabled ? (v) => controller.setValue(field.id, v) : null,
        );
      },
    );
  }
}

/// Renderer for checkbox, switch and single radio fields (bool-valued).
class DynamicBoolField extends StatelessWidget {
  /// Creates a boolean field.
  const DynamicBoolField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state(field.id);
    return _FieldScope(
      field: field,
      state: state,
      builder: (context, value, error, enabled, options, loading) {
        final checked = value == true;
        void toggle(bool? v) => controller.setValue(field.id, v ?? false);
        Widget tile;
        switch (field.type) {
          case FieldType.switchField:
            tile = SwitchListTile(
              value: checked,
              title: Text(field.label ?? ''),
              subtitle: field.helperText != null
                  ? Text(field.helperText!)
                  : null,
              onChanged: enabled ? toggle : null,
              focusNode: state.focusNode,
              contentPadding: EdgeInsets.zero,
            );
          case FieldType.radio:
            tile = RadioGroup<bool>(
              groupValue: checked ? true : null,
              onChanged: (v) => toggle(v ?? false),
              child: RadioListTile<bool>(
                value: true,
                toggleable: true,
                enabled: enabled,
                title: Text(field.label ?? ''),
                contentPadding: EdgeInsets.zero,
              ),
            );
          default:
            tile = CheckboxListTile(
              value: checked,
              title: Text(field.label ?? ''),
              subtitle: field.helperText != null
                  ? Text(field.helperText!)
                  : null,
              onChanged: enabled ? toggle : null,
              focusNode: state.focusNode,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [tile, FieldErrorText(error)],
        );
      },
    );
  }
}

/// Renderer for checkboxGroup, radioGroup, chips, toggleButtons, segmented.
class DynamicGroupField extends StatelessWidget {
  /// Creates a group selection field.
  const DynamicGroupField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  bool get _multi =>
      field.type == FieldType.checkboxGroup ||
      (field.type == FieldType.chips && (field.ex<bool>('multiple') ?? false));

  @override
  Widget build(BuildContext context) {
    return _FieldScope(
      field: field,
      state: controller.state(field.id),
      builder: (context, value, error, enabled, options, loading) {
        final selected = _multi
            ? [...value is List ? value : const <Object?>[]]
            : <Object?>[if (value != null) value];

        void select(Object? v, bool nowSelected) {
          if (_multi) {
            final next = [...selected];
            nowSelected ? next.add(v) : next.remove(v);
            controller.setValue(field.id, next);
          } else {
            controller.setValue(field.id, nowSelected ? v : null);
          }
        }

        Widget body;
        switch (field.type) {
          case FieldType.checkboxGroup:
            body = Column(
              children: [
                for (final o in options)
                  CheckboxListTile(
                    value: selected.contains(o.value),
                    title: Text(o.label),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: enabled && o.enabled
                        ? (v) => select(o.value, v ?? false)
                        : null,
                  ),
              ],
            );
          case FieldType.radioGroup:
            body = RadioGroup<Object?>(
              groupValue: value,
              onChanged: (v) => controller.setValue(field.id, v),
              child: Column(
                children: [
                  for (final o in options)
                    RadioListTile<Object?>(
                      value: o.value,
                      enabled: enabled && o.enabled,
                      title: Text(o.label),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            );
          case FieldType.toggleButtons:
            body = SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ToggleButtons(
                isSelected: [
                  for (final o in options) selected.contains(o.value),
                ],
                onPressed: enabled
                    ? (i) => select(
                        options[i].value,
                        !selected.contains(options[i].value),
                      )
                    : null,
                children: [
                  for (final o in options)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(o.label),
                    ),
                ],
              ),
            );
          case FieldType.segmented:
            body = SegmentedButton<Object?>(
              segments: [
                for (final o in options)
                  ButtonSegment(
                    value: o.value,
                    label: Text(o.label),
                    enabled: o.enabled,
                  ),
              ],
              selected: selected.toSet(),
              multiSelectionEnabled: _multi,
              emptySelectionAllowed: true,
              onSelectionChanged: enabled
                  ? (set) => controller.setValue(
                      field.id,
                      _multi ? set.toList() : set.firstOrNull,
                    )
                  : null,
            );
          default: // chips
            body = Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final o in options)
                  FilterChip(
                    label: Text(o.label),
                    selected: selected.contains(o.value),
                    onSelected: enabled && o.enabled
                        ? (v) => select(o.value, v)
                        : null,
                  ),
              ],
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
    );
  }
}

/// Renderer for autocomplete / typeahead fields.
class DynamicAutocompleteField extends StatefulWidget {
  /// Creates an autocomplete field.
  const DynamicAutocompleteField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  @override
  State<DynamicAutocompleteField> createState() =>
      _DynamicAutocompleteFieldState();
}

class _DynamicAutocompleteFieldState extends State<DynamicAutocompleteField> {
  final _text = TextEditingController();
  late FieldRuntimeState _state;

  FieldConfig get field => widget.field;

  @override
  void initState() {
    super.initState();
    _bind();
    _sync();
  }

  @override
  void didUpdateWidget(DynamicAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.controller.state(field.id), _state)) return;
    _unbind();
    _bind();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void dispose() {
    _unbind();
    _text.dispose();
    super.dispose();
  }

  void _bind() {
    _state = widget.controller.state(field.id);
    _state.value.addListener(_sync);
    _state.options.addListener(_sync);
  }

  void _unbind() {
    _state.value.removeListener(_sync);
    _state.options.removeListener(_sync);
  }

  // Shows the label of the stored value, not the raw value itself.
  void _sync() {
    final value = _state.value.value;
    final label =
        _state.options.value
            .where((o) => o.value == value)
            .firstOrNull
            ?.label ??
        value?.toString() ??
        '';
    if (_text.text == label || _text.text == value) return;
    _text.value = TextEditingValue(
      text: label,
      selection: TextSelection.collapsed(offset: label.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return _FieldScope(
      field: field,
      state: _state,
      builder: (context, value, error, enabled, options, loading) =>
          Autocomplete<OptionItem>(
            textEditingController: _text,
            focusNode: _state.focusNode,
            displayStringForOption: (o) => o.label,
            optionsBuilder: (text) {
              if (!enabled || text.text.isEmpty) {
                return const Iterable<OptionItem>.empty();
              }
              final q = text.text.toLowerCase();
              return options.where(
                (o) => o.enabled && o.label.toLowerCase().contains(q),
              );
            },
            onSelected: (o) => controller.setValue(field.id, o.value),
            fieldViewBuilder: (context, textController, focusNode, onSubmit) =>
                TextField(
                  controller: textController,
                  focusNode: focusNode,
                  enabled: _state.enabled.value,
                  readOnly: field.readOnly,
                  decoration: buildFieldDecoration(
                    context,
                    field,
                    controller,
                    errorText: error,
                    suffix: const Icon(Icons.arrow_drop_down),
                  ),
                  // Free text is kept until an option is chosen.
                  onChanged: (v) =>
                      controller.setValue(field.id, v.isEmpty ? null : v),
                  onSubmitted: (_) => onSubmit(),
                ),
          ),
    );
  }
}

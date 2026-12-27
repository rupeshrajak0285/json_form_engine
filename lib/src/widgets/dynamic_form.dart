import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../models/form_config.dart';
import '../models/form_theme_config.dart';
import '../parser/form_parser.dart';
import '../theme/dynamic_form_theme.dart';
import '../utils/json_utils.dart';
import 'field_grid.dart';
import 'multi_step_form.dart';

/// The main entry widget: renders a complete form from JSON.
///
/// ```dart
/// DynamicForm(
///   controller: controller,
///   json: formJson, // String or Map<String, dynamic>
///   onSubmit: (data) => print(data),
///   onChanged: (data) => print(data),
/// )
/// ```
///
/// Performance notes:
/// * Fields are built lazily with [ListView.builder] (virtual scrolling) —
///   1000+ field forms only build what is on screen.
/// * Each field listens to its own [ValueNotifier]s; typing in one field
///   never rebuilds another.
/// * The list itself only rebuilds when the *structure* changes
///   (add/remove field, new JSON).
class DynamicForm extends StatefulWidget {
  /// Creates a dynamic form.
  const DynamicForm({
    super.key,
    required this.controller,
    required this.json,
    this.onSubmit,
    this.onChanged,
    this.onValidation,
    this.onError,
    this.shrinkWrap = false,
    this.physics,
    this.padding,
    this.showSubmitButton = false,
    this.submitLabel,
    this.header,
    this.footer,
    this.confirmDiscard,
    this.initialData,
    this.theme,
    this.themeMode,
  });

  /// The form controller (create once, dispose in your State's dispose).
  final DynamicFormController controller;

  /// Form definition: a JSON string, a decoded map or list, a JSON Schema,
  /// or a [FormConfig]. See [FormParser.parse].
  final Object json;

  /// Called with valid form data after [DynamicFormController.submit].
  final void Function(Map<String, dynamic> data)? onSubmit;

  /// Called on every value change with the full form data.
  final void Function(Map<String, dynamic> data)? onChanged;

  /// Called after each validation pass with the error map.
  final void Function(Map<String, String> errors)? onValidation;

  /// Called when a submit fails validation.
  final void Function(Map<String, String> errors)? onError;

  /// Embed in another scrollable.
  final bool shrinkWrap;

  /// Scroll physics.
  final ScrollPhysics? physics;

  /// Padding inside the scroll view (single-page forms).
  final EdgeInsetsGeometry? padding;

  /// Render a submit button after the last field.
  final bool showSubmitButton;

  /// Label for the built-in submit button.
  final String? submitLabel;

  /// Optional widget above the fields.
  final Widget? header;

  /// Optional widget below the fields.
  final Widget? footer;

  /// Guard against losing unsaved changes: when enabled, navigating back
  /// while the form is dirty shows a confirmation dialog. `null` (default)
  /// follows the JSON root `"confirmDiscard"` flag; pass `true`/`false` to
  /// override from code. Customize the dialog via
  /// [DynamicFormThemeData.discardDialogBuilder] or the JSON
  /// `discardTitle` / `discardMessage` strings.
  final bool? confirmDiscard;

  /// Prefill record for **edit mode**: field id → value. Wins over the JSON
  /// root `"data"` map and field-level `initialValue`s. The prefilled form
  /// starts clean (no discard dialog until the user edits) and
  /// [DynamicFormController.reset] restores these values. Passing a new map
  /// instance later re-prefills at runtime.
  final Map<String, dynamic>? initialData;

  /// Light / dark theme from code; replaces the JSON `"theme"`.
  final FormThemeConfig? theme;

  /// Forces light or dark for this form; wins over every configured mode.
  final ThemeMode? themeMode;

  @override
  State<DynamicForm> createState() => _DynamicFormState();
}

class _DynamicFormState extends State<DynamicForm> {
  late FormConfig _config;

  @override
  void initState() {
    super.initState();
    _attach();
    widget.controller.localeRevision.addListener(_onLocaleChanged);
  }

  @override
  void dispose() {
    widget.controller.localeRevision.removeListener(_onLocaleChanged);
    super.dispose();
  }

  // Labels may be translated in the JSON, so read it again.
  void _onLocaleChanged() => setState(_attach);

  @override
  void didUpdateWidget(DynamicForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newController = oldWidget.controller != widget.controller;
    if (newController) {
      oldWidget.controller.localeRevision.removeListener(_onLocaleChanged);
      widget.controller.localeRevision.addListener(_onLocaleChanged);
    }
    // Compare by content: an inline map literal is a new instance on every
    // parent rebuild, and re-attaching would drop the shown errors.
    if (newController || !deepJsonEquals(oldWidget.json, widget.json)) {
      _attach();
      return;
    }
    if (widget.initialData != null &&
        !deepJsonEquals(oldWidget.initialData, widget.initialData)) {
      // New record loaded at runtime (e.g. edit target switched).
      widget.controller.setFormData(widget.initialData!, asInitial: true);
    }
    _wire();
  }

  void _attach() {
    _config = FormParser.parse(
      widget.json,
      locale: widget.controller.l10n.locale,
    );
    widget.controller.attach(_config, initialData: widget.initialData);
    _wire();
  }

  void _wire() {
    widget.controller
      ..onSubmit = widget.onSubmit
      ..onValidation = widget.onValidation
      ..onError = widget.onError
      ..onChanged = widget.onChanged == null
          ? null
          : (id, value, data) => widget.onChanged!(data);
  }

  Future<void> _handleBlockedPop(BuildContext context) async {
    final theme = DynamicFormTheme.of(context);
    final l10n = widget.controller.l10n;
    final navigator = Navigator.of(context);
    final bool? discard;
    if (theme.discardDialogBuilder != null) {
      discard = await theme.discardDialogBuilder!(context);
    } else {
      discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_config.discardTitle ?? l10n.message('discardTitle')),
          content: Text(
            _config.discardMessage ?? l10n.message('discardMessage'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.message('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.message('discard')),
            ),
          ],
        ),
      );
    }
    if (discard ?? false) {
      widget.controller.markClean();
      if (navigator.mounted) navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme ?? _config.theme;
    if (theme == null && widget.themeMode == null) return _buildGuarded();

    final config = theme ?? const FormThemeConfig();
    final data = config.resolve(context, mode: widget.themeMode);
    final formTheme = DynamicFormTheme.of(context);
    Widget child = Builder(builder: (context) => _buildGuarded());
    if (data.brightness != Theme.of(context).brightness ||
        data.colorScheme.surface != Theme.of(context).colorScheme.surface) {
      // The page behind belongs to the app theme, so paint our own surface.
      child = Material(color: data.colorScheme.surface, child: child);
    }
    return Theme(
      data: data,
      child: DynamicFormTheme(
        data: formTheme.copyWith(
          fieldSpacing: config.fieldSpacing,
          dense: config.dense,
        ),
        child: child,
      ),
    );
  }

  Widget _buildGuarded() {
    final body = _config.steps.isNotEmpty
        ? ValueListenableBuilder<int>(
            valueListenable: widget.controller.structureRevision,
            builder: (context, _, __) => MultiStepForm(
              controller: widget.controller,
              config: _config,
              onSubmit: widget.onSubmit,
            ),
          )
        : _buildFieldList();
    final guard = widget.confirmDiscard ?? _config.confirmDiscard;
    if (!guard) return body;
    return ValueListenableBuilder<bool>(
      valueListenable: widget.controller.dirty,
      builder: (context, isDirty, child) => PopScope(
        canPop: !isDirty,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          // Re-check instead of trusting the built canPop: a value change
          // in the same frame as the back action would otherwise race.
          if (!widget.controller.isDirty) {
            Navigator.of(context).pop();
          } else {
            _handleBlockedPop(context);
          }
        },
        child: child!,
      ),
      child: body,
    );
  }

  Widget _buildFieldList() {
    return ValueListenableBuilder<int>(
      valueListenable: widget.controller.structureRevision,
      builder: (context, _, __) {
        final fields = _topLevelFields();
        final columns = _config.columns;
        if (columns == null) return _buildList(FieldGrid.pack(fields, 1), 1);
        return LayoutBuilder(
          builder: (context, constraints) {
            final count = FieldGrid.resolveColumns(
              columns,
              constraints.maxWidth,
            );
            return _buildList(FieldGrid.pack(fields, count), count);
          },
        );
      },
    );
  }

  // Controller order decides, so addField(index:) lands where it was asked.
  List<FieldConfig> _topLevelFields() {
    final controller = widget.controller;
    final nested = <String>{};
    void collect(FieldConfig field) {
      if (field.type == FieldType.repeater) return;
      for (final child in field.fields) {
        nested.add(child.id);
        collect(child);
      }
    }

    final attached = [
      for (final id in controller.fieldOrder) controller.state(id).config,
    ];
    attached.forEach(collect);
    // Children of a removed group must not reappear on their own.
    _config.fields.forEach(collect);
    final result = [
      for (final f in attached)
        if (!nested.contains(f.id)) f,
    ];
    // Static fields without an id are not in the controller; keep them after
    // the field they follow in the JSON.
    for (final (i, field) in _config.fields.indexed) {
      if (field.id.isNotEmpty) continue;
      var at = -1;
      for (var p = i - 1; p >= 0 && at < 0; p--) {
        at = result.indexOf(_config.fields[p]);
      }
      result.insert(at + 1, field);
    }
    return result;
  }

  Widget _buildList(List<List<FieldConfig>> rows, int columns) {
    final itemCount =
        rows.length +
        (widget.header != null ? 1 : 0) +
        (widget.footer != null ? 1 : 0) +
        (widget.showSubmitButton ? 1 : 0);
    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.physics,
      padding: widget.padding,
      itemCount: itemCount,
      itemBuilder: (context, index) {
        var i = index;
        if (widget.header != null) {
          if (i == 0) return widget.header!;
          i--;
        }
        if (i < rows.length) {
          final row = rows[i];
          return Padding(
            key: row.first.id.isEmpty ? null : ValueKey(row.first.id),
            // Room for a floating label, which the scroll view would clip.
            padding: EdgeInsets.only(top: index == 0 ? 8 : 0),
            child: FieldRow(
              fields: row,
              controller: widget.controller,
              columns: columns,
            ),
          );
        }
        i -= rows.length;
        if (widget.showSubmitButton && i == 0) return _buildSubmitButton();
        return widget.footer!;
      },
    );
  }

  Widget _buildSubmitButton() {
    final controller = widget.controller;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ValueListenableBuilder<bool>(
        valueListenable: controller.submitting,
        builder: (context, busy, child) => FilledButton(
          onPressed: busy
              ? null
              : () => controller.hasAsyncValidators
                    ? controller.submitAsync()
                    : controller.submit(),
          child: child,
        ),
        child: Text(
          widget.submitLabel ??
              _config.submitLabel ??
              controller.l10n.message('submit'),
        ),
      ),
    );
  }
}

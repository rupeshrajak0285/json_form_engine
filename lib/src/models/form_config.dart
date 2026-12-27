import '../utils/json_utils.dart';
import 'field_config.dart';
import 'field_style.dart';
import 'form_theme_config.dart';

/// One step of a multi-step / wizard form.
class FormStep {
  /// Creates a step.
  const FormStep({required this.title, this.subtitle, required this.fields});

  /// Parses a step from JSON.
  factory FormStep.fromJson(Map<String, dynamic> json) => FormStep(
    title: json['title']?.toString() ?? '',
    subtitle: json['subtitle']?.toString(),
    fields: (json['fields'] as List? ?? const [])
        .map((e) => FieldConfig.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  /// Step title.
  final String title;

  /// Optional subtitle.
  final String? subtitle;

  /// Fields inside this step.
  final List<FieldConfig> fields;
}

/// Root configuration of a form, parsed from JSON.
class FormConfig {
  /// Creates a form configuration.
  const FormConfig({
    this.id = '',
    this.title,
    this.description,
    this.fields = const [],
    this.steps = const [],
    this.style,
    this.theme,
    this.columns,
    this.submitLabel,
    this.confirmDiscard = false,
    this.discardTitle,
    this.discardMessage,
    this.initialData = const {},
  });

  /// Parses a form from JSON.
  factory FormConfig.fromJson(Map<String, dynamic> json) => FormConfig(
    id: json['id']?.toString() ?? '',
    title: json['title']?.toString(),
    description: json['description']?.toString(),
    fields: (json['fields'] as List? ?? const [])
        .map((e) => FieldConfig.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    steps: (json['steps'] as List? ?? const [])
        .map((e) => FormStep.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    style: json['style'] is Map
        ? FieldStyleConfig.fromJson(
            Map<String, dynamic>.from(json['style'] as Map),
          )
        : null,
    theme: json['theme'] is Map
        ? FormThemeConfig.fromJson(
            Map<String, dynamic>.from(json['theme'] as Map),
          )
        : null,
    columns: json['columns'],
    submitLabel: json['submitLabel']?.toString(),
    confirmDiscard: asJsonBool(json['confirmDiscard']) ?? false,
    discardTitle: json['discardTitle']?.toString(),
    discardMessage: json['discardMessage']?.toString(),
    initialData: Map<String, dynamic>.from(
      (json['data'] ?? json['initialData']) as Map? ?? const {},
    ),
  );

  /// Form id.
  final String id;

  /// Form title.
  final String? title;

  /// Form description.
  final String? description;

  /// Flat fields (single-page form).
  final List<FieldConfig> fields;

  /// Steps (multi-step / wizard form). When non-empty, [fields] is ignored
  /// by [DynamicForm] and the step fields are flattened into the controller.
  final List<FormStep> steps;

  /// Form-wide field appearance (`"style": {"variant": "rounded", ...}`),
  /// overridable per field.
  final FieldStyleConfig? style;

  /// Light / dark theming (`"theme": {"mode": "dark", ...}`).
  final FormThemeConfig? theme;

  /// Grid columns: a number, or a map per width class such as
  /// `{"compact": 1, "medium": 2, "expanded": 3}` (breakpoints 600 and 840).
  /// A field covers several columns with `"span": 2`.
  final Object? columns;

  /// Label of the built-in submit button.
  final String? submitLabel;

  /// When true, navigating back with unsaved changes shows a confirmation
  /// dialog (`"confirmDiscard": true`). Off by default.
  final bool confirmDiscard;

  /// Custom title for the discard dialog (falls back to localized default).
  final String? discardTitle;

  /// Custom message for the discard dialog.
  final String? discardMessage;

  /// Prefill record for edit-mode forms, from the JSON root `"data"` (or
  /// `"initialData"`) map: field id → value. Lets the server ship the form
  /// definition and the record being edited in one payload.
  final Map<String, dynamic> initialData;

  /// All fields across steps and the flat list.
  List<FieldConfig> get allFields =>
      steps.isEmpty ? fields : [for (final s in steps) ...s.fields];
}

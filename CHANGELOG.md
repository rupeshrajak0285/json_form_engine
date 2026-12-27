# Changelog

## 0.4.0

**Requires Flutter 3.35 / Dart 3.9** (for `RadioGroup` and other current
Material APIs). Older Flutter versions keep resolving to 0.3.1.

### Added

- **Light / dark theming from JSON**: a `theme` block with `mode`,
  `seedColor`, `light` / `dark` palettes, font and spacing;
  `DynamicForm(theme:, themeMode:)`. Style colors accept theme roles
  (`"primary"`) and `{"light": ..., "dark": ...}` pairs.
- **More inputs**: JSON Schema, a plain list of fields, a `FormConfig`, or any
  record via `FormParser.fromData`.
- **Computed fields and expressions**: `"compute": "price * qty"`,
  `"visibleWhen": "age >= 18"`, `FormExpression.registerFunction`.
- **`repeater` field**: repeating rows with `minItems` / `maxItems`.
- **Responsive `columns`** with a per-field `span`.
- **Async validators** with `submitAsync()` and `validateAsync()`.
- Nested group output (`"nested": true`), translated texts in JSON,
  `setLocale`, condition operators `notIn`, `between`, `matches` and
  `registerOperator`, `FieldUtils.registerIcon`, `prefix` / `suffix` texts,
  relative date limits (`"today"`, `"+30"`), `submitLabel` in JSON, and custom
  types by name (`{"type": "map_picker"}`), and `DynamicForm(padding:)`.

### Fixed

- Floating labels were cut in half, borders were black in dark mode, and the
  label of a `filled` field sat on its edge.
- Date picker crashed when today was outside `firstDate` / `lastDate`,
  ignored the current time, and stored midnight when the time step was
  cancelled.
- Text fields stopped following `setValue` / `reset` after a runtime JSON
  change; typing `1.` in a decimal field was rewritten.
- Dropdowns and autocomplete did not follow `setValue` / `reset`.
- A slow, outdated options response could overwrite a newer one, and loader
  errors were unhandled.
- Required fields inside a hidden group blocked submission.
- Loosely typed JSON (`"true"`, `"3"`), an invalid regex, duplicate ids or
  duplicate option values no longer crash.
- `addField` / `removeField` handle the children of groups, and
  `addField(index:)` renders at that position.
- Slider family, color picker and selection fields respect `readOnly`; slider
  values are clamped to their range.
- Errors inside groups now block the next wizard step.
- Static fields (`label`, `divider`, …) render without an `id`.

### Changed

- Groups no longer add a `null` entry to the submitted data.
- Fields in a hidden group are left out of the submitted data.
- `DynamicForm.json` is compared by content, so an inline map no longer
  re-attaches the form on every parent rebuild.
- `clearField` fires `onChanged`.
- Faster large forms: cached regular expressions, constant-time dirty checks
  and one shared data map per validation pass.

## 0.3.1

- Shortened the pubspec `description` to fit pub.dev's 60-180 character
  scoring range (it was previously too long, costing the full 10-point
  "valid pubspec.yaml" score).
- Fixed two broken dartdoc reference links (`[DynamamicForm]` typo,
  an unresolved `[reset]` link) flagged by pana's analysis.

## 0.3.0

- **Built-in media pickers**: the `image`, `camera` and `file` field types
  now work straight from JSON — no adapter registration needed. Powered by
  Flutter's official `image_picker` and `file_selector` plugins.
  - `image`: gallery and/or camera (`source`: `gallery` / `camera` /
    `both` with a localized source bottom sheet), thumbnail previews,
    `multiple` + `maxImages`, `imageQuality`, `maxWidth`/`maxHeight`,
    `preferredCamera`, video picking (`video: true`,
    `maxDurationSeconds`) and `previewSize`.
  - `camera`: camera-only shorthand for `image`.
  - `file`: document picking with `extensions` / `mimeTypes` filters,
    `multiple` + `maxFiles`, file-name rows with remove buttons.
  - Values are stored as the picked path `String` (or `List<String>` for
    `multiple`), so `required` validation, conditions, dirty tracking and
    edit mode work like any other field.
  - New `MediaPickerAdapter.instance` seam: swap the picking service
    (cropper, custom permission flow, test fake) without replacing the
    field UI; `FieldFactory.register` overrides still win entirely.
  - New localized strings (`gallery`, `camera`, `selectImage`,
    `selectFile`, `remove`) in all 6 built-in locales.

## 0.2.1

- Update demo data and maintainer contact in the example app and tests.

## 0.2.0

- **Edit mode / prefilled forms**: `DynamicForm(initialData: record)`, JSON
  root `"data"` map, and `setFormData(record, asInitial: true)`. Prefilled
  forms start clean, `reset()` restores the record, and the dirty baseline
  survives runtime JSON changes.

- **Field UI styles from JSON**: `style` / `decoration` at theme, form and
  field level with variants `outlined`, `rounded`, `filled`, `underline`,
  `none` plus borderRadius, fill/border colors, contentPadding,
  labelBehavior and text/label/hint styles.
- **Dirty tracking**: `controller.isDirty`, listenable `controller.dirty`,
  `markClean()`; auto-clean on attach, reset and successful submit.
- **Discard guard**: JSON `"confirmDiscard": true` shows a localized
  unsaved-changes dialog on back navigation; custom `discardTitle` /
  `discardMessage`, code override via `DynamicForm(confirmDiscard: ...)`,
  fully custom dialog via `DynamicFormThemeData.discardDialogBuilder`.

## 0.1.0

Initial release.

- 50+ JSON-driven field types (text family, date/time, selection, sliders,
  rating, stepper, color picker, OTP/PIN, autocomplete, layout fields,
  expansion/group nesting, pluggable adapter types).
- `DynamicFormController` with full value / validation / focus /
  visibility / structure-mutation API and `listen()`.
- JSON-configurable validators (required, email, phone, url, number,
  decimal, min, max, minLength, maxLength, regex, matchField,
  passwordStrength) + custom validator registry.
- Conditional logic (`visibleWhen` / `enabledWhen` / `requiredWhen`) with
  and/or/not and 12 comparison operators.
- Async options loading with `dependsOn` chains (country → state → city).
- Multi-step wizard forms with per-step validation.
- Per-field `ValueNotifier` rebuilds + lazy `ListView.builder` rendering.
- Theming hooks (`DynamicFormTheme`) and full renderer override via
  `FieldFactory`.
- Localized messages: en, hi, ar (RTL), es, fr, de + custom translations.

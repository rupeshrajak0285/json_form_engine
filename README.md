# json_form_engine

JSON-driven dynamic form builder for Flutter, with light / dark theming,
computed fields, repeating rows and responsive columns. Generate complete, validated,
conditional, multi-step forms from JSON — with a powerful controller API,
50+ field types, built-in image/camera/file pickers, theming, localization
(en/hi/ar/es/fr/de + custom), and **no third-party dependencies** (only
Flutter's official `image_picker` / `file_selector` plugins).

[![CI](https://github.com/rupeshrajak0285/json_form_engine/actions/workflows/ci.yml/badge.svg)](https://github.com/rupeshrajak0285/json_form_engine/actions)
[![pub package](https://img.shields.io/pub/v/json_form_engine.svg)](https://pub.dev/packages/json_form_engine)

Requires Flutter 3.35 or newer.

## Why

- **Server-driven UI** — change forms without shipping an app update.
- **One controller for everything** — values, validation, focus, visibility,
  runtime add/remove of fields.
- **Performance-first** — every field listens to its own `ValueNotifier`s;
  typing in one field never rebuilds another. Fields render lazily via
  `ListView.builder`, so 1000+ field forms stay smooth.
- **Extensible by design** — every renderer, validator and field type can be
  overridden or added at runtime (Factory + Strategy patterns).

## Quick start

```dart
import 'package:json_form_engine/json_form_engine.dart';

final controller = DynamicFormController();

DynamicForm(
  controller: controller,
  json: const {
    'id': 'registration',
    'fields': [
      {'type': 'text', 'id': 'name', 'label': 'Full Name',
       'validators': ['required']},
      {'type': 'email', 'id': 'email', 'label': 'Email',
       'validators': ['required', 'email']},
      {'type': 'dropdown', 'id': 'country', 'label': 'Country',
       'items': [
         {'label': 'India', 'value': 'IN'},
         {'label': 'USA', 'value': 'US'},
       ]},
    ],
  },
  showSubmitButton: true,
  onSubmit: (data) => print(data),
  onChanged: (data) => print(data),
)
```

`json` accepts a JSON **string**, a decoded **map**, a plain **list** of
fields, a standard **JSON Schema** or a ready `FormConfig` (see
[Not only form JSON](#not-only-form-json)). Passing a new value re-parses the form and
preserves values of surviving field ids (runtime JSON changes).

## Field types

| Category | Types |
|---|---|
| Text | `text`, `textarea`, `password`, `email`, `number`, `decimal`, `phone`, `url`, `search`, `otp`, `pin`, `readOnly` |
| Date & time | `date`, `time`, `datetime` (stored as ISO-8601 strings) |
| Selection | `dropdown`, `multiselect`, `checkbox`, `checkboxGroup`, `radio`, `radioGroup`, `switch`, `chips`, `toggleButtons`, `segmented`, `country`, `state`, `city`, `autocomplete`, `typeahead` |
| Numeric | `slider`, `rangeSlider`, `rating`, `stepper` |
| Misc | `colorPicker`, `hidden`, `label`, `divider`, `spacer`, `sectionHeader`, `expansion`, `group`, `repeater`, `custom` |
| Media (built-in) | `image`, `camera`, `file` |
| Pluggable | `signature`, `qrScanner`, `barcodeScanner`, `richText`, `markdown`, `htmlEditor` |

**Pluggable types** keep the core dependency-free: the JSON schema, controller
and validation all work out of the box, and you register the widget backed by
the plugin of *your* choice once at startup:

```dart
FieldFactory.register(FieldType.signature, (context, field, controller) {
  return MySignaturePad(
    onDone: (bytes) => controller.setValue(field.id, bytes),
  );
});
```

Custom JSON types work the same way:

```dart
FieldFactory.registerCustom('map_picker', (context, field, controller) => ...);
// JSON: {"type": "map_picker", "id": "loc"}
```

## Media fields: image, camera & file (built-in)

Gallery/camera image picking (with thumbnail previews) and document picking
work straight from JSON — no adapter registration needed:

```json
{"fields": [
  {"type": "image", "id": "profilePhoto", "label": "Profile Photo",
   "source": "both", "imageQuality": 80},

  {"type": "image", "id": "gallery", "label": "Photos",
   "source": "gallery", "multiple": true, "maxImages": 4},

  {"type": "camera", "id": "selfie", "label": "Selfie",
   "preferredCamera": "front"},

  {"type": "file", "id": "resume", "label": "Resume",
   "extensions": ["pdf", "docx"], "validators": ["required"]}
]}
```

- `image` — `source`: `"gallery"`, `"camera"` or `"both"` (default; shows a
  Gallery/Camera bottom sheet). Extras: `multiple`, `maxImages`,
  `imageQuality` (0–100), `maxWidth`/`maxHeight`, `preferredCamera`
  (`"front"`/`"rear"`), `video: true` (pick/record a video,
  `maxDurationSeconds`), `previewSize`.
- `camera` — camera-only shorthand for `image`.
- `file` — extras: `multiple`, `maxFiles`, `extensions` (e.g.
  `["pdf", "docx"]`), `mimeTypes`.

**Stored value**: the picked file **path** as a `String` (a `List<String>`
with `"multiple": true`) — read it with `controller.getValue(id)` and upload
however you like. `required` validation, conditions, theming and edit mode
all work like any other field.

Powered by Flutter's official `image_picker` and `file_selector` plugins.
Platform setup (only what those plugins need):

- **iOS** — add to `ios/Runner/Info.plist`:
  `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription` and (for
  video) `NSMicrophoneUsageDescription`.
- **Android** — nothing; the photo picker and camera intents need no
  manifest permissions.

Want a different picking flow (cropper, custom permission UX)? Swap the
service — the field UI stays:

```dart
MediaPickerAdapter.instance = MyCroppingPickerAdapter();
```

…or replace the whole widget via `FieldFactory.register(FieldType.image, ...)`.

## Not only form JSON

```dart
// Standard JSON Schema: nested objects, arrays, enums, limits, local $refs.
// Form-only settings go in "x-ui".
DynamicForm(controller: c, json: {
  'type': 'object',
  'required': ['name'],
  'properties': {
    'name': {'type': 'string', 'minLength': 2},
    'age': {'type': 'integer', 'minimum': 18, 'x-ui': {'type': 'slider'}},
  },
});

// Any plain record: field types are guessed from the values.
DynamicForm(controller: c, json: FormParser.fromData(user.toJson()));
```

## Computed fields & expressions

```json
{"type": "decimal", "id": "total", "label": "Total",
 "compute": "round(price * qty * (1 - discount / 100), 2)"}

{"type": "text", "id": "license", "visibleWhen": "age >= 18 && country == 'IN'"}
```

`compute` keeps a read-only field up to date. `visibleWhen`, `enabledWhen` and
`requiredWhen` accept the same expressions. Supported: `+ - * / %`,
comparisons, `&& || !`, `a ? b : c`, nested paths (`address.city`) and `sum`,
`min`, `max`, `avg`, `round`, `floor`, `ceil`, `abs`, `if`, `isEmpty`, `len`,
`upper`, `lower`, `concat`, `contains`, `today`. Expressions only read form
values; they never run code. Add your own function:

```dart
FormExpression.registerFunction('gst', (args) => (args.first as num) * 0.18);
```

## Repeating rows

```json
{"type": "repeater", "id": "items", "label": "Items",
 "minItems": 1, "maxItems": 10, "itemLabel": "Item {index}",
 "fields": [
   {"type": "text", "id": "name", "label": "Name", "required": true},
   {"type": "decimal", "id": "price", "label": "Price"}
 ]}
```

The value is a list of maps, usable in expressions: `sum(items.price)`. With
`"scalar": true` and one child field it is a plain list of values. Use
`controller.repeater('items')` to add, remove, move or read rows from code.
Rows keep only the keys of their fields, so add a `hidden` field to carry a
record id.

## Responsive columns

```json
{"columns": {"compact": 1, "medium": 2, "expanded": 3},
 "fields": [{"type": "text", "id": "bio", "span": 2}]}
```

`columns` is a number or a map (breakpoints at 600 and 840 px of form width).
It works on the form, on groups and on repeaters.

## Common field properties

`id`, `key`, `name`, `label`, `hint`, `helperText`, `initialValue`,
`defaultValue`, `required`, `enabled`, `readOnly`, `visible`, `validators`,
`maxLength`, `minLength`, `regex`, `prefixIcon`, `suffixIcon`,
`keyboardType`, `textInputAction`, `autofocus`, `obscureText`, `padding`,
`margin`, `width`, `height` — plus type-specific extras (`min`, `max`,
`divisions`, `rows`, `length`, `multiple`, `colors`, `expanded`, …) available
via `field.ex<T>('name')`.

## Controller

```dart
final controller = DynamicFormController(locale: 'hi');

controller.getValue('name');
controller.setValue('name', 'John');
controller.clearField('name');
controller.reset();
controller.validate();                 // bool
controller.submit();                   // Map? (null when invalid)
controller.getFormData();
controller.setFormData({'name': 'A'});
controller.addField(FieldConfig.fromJson({...}), index: 2);
controller.removeField('name');
controller.hideField('state');  controller.showField('state');
controller.enableField('x');    controller.disableField('x');
controller.focusField('email'); controller.unfocus();
controller.getErrors();         controller.clearErrors();
final cancel = controller.listen('name', (value) => ...); cancel();
controller.dispose();
```

Typed helpers: `getString`, `getInt`, `getDouble`, `getBool`, `getList`,
`hasErrors`. Dirty state: `isDirty`, `dirty` (ValueListenable),
`markClean()`.

## Validation (JSON-configurable)

```json
{
  "type": "password", "id": "password",
  "validators": [
    "required",
    {"type": "passwordStrength"},
    {"type": "minLength", "value": 8, "message": "Too short"}
  ]
}
```

Built-in: `required`, `email`, `phone`, `url`, `number`, `decimal`, `min`,
`max`, `minLength`, `maxLength`, `regex`, `matchField`, `passwordStrength`.

Custom validators, usable from JSON by name:

```dart
ValidatorRegistry.register('gstin', (cfg) => CustomValidator(cfg,
    (value, formData) => isGstin('$value') ? null : 'Invalid GSTIN'));
```

Server-side checks run on submit, after the normal rules pass:

```dart
DynamicFormController(asyncValidators: {
  'usernameFree': (value, data) async =>
      await api.isFree('$value') ? null : 'Already taken',
});
// JSON: "validators": [{"type": "async", "name": "usernameFree"}]
```

The built-in submit button waits for them. From code use
`await controller.submitAsync()`; plain `submit()` skips async checks. A check
that throws counts as failed.

## Conditional logic

```json
{"type": "dropdown", "id": "state",
 "visibleWhen": {"field": "country", "operator": "equals", "value": "IN"}}

{"type": "text", "id": "license",
 "enabledWhen": {"field": "age", "operator": "greaterThanOrEqual", "value": 18}}

{"type": "text", "id": "gst",
 "requiredWhen": {"and": [
   {"field": "country", "operator": "equals", "value": "IN"},
   {"field": "business", "operator": "equals", "value": true}
 ]}}
```

Operators: `equals`, `notEquals`, `greaterThan`, `greaterThanOrEqual`,
`lessThan`, `lessThanOrEqual`, `contains`, `startsWith`, `endsWith`,
`isEmpty`, `isNotEmpty`, `in`, `notIn`, `between`, `matches` (regex) —
composable with `and`, `or`, `not`. Dates compare too. Add your own with
`ConditionEvaluator.registerOperator`.

## Dynamic / async options

```dart
DynamicFormController(
  optionsLoader: (fieldId, formData) async {
    final res = await api.get('/options/$fieldId?country=${formData['country']}');
    return [for (final o in res) OptionItem(label: o['name'], value: o['id'])];
  },
)
```

Fields opt in with `"optionsUrl": "..."` (or empty options on selection
types). Add `"dependsOn": ["country"]` to clear + reload when a parent field
changes — the classic country → state → city chain. Outdated answers are
dropped, and a failed load shows a tap-to-retry message
(`controller.onOptionsError`, `controller.reloadOptions(id)`).

## Multi-step / wizard forms

Use `steps` instead of `fields`; each step validates before advancing:

```json
{"steps": [
  {"title": "Account", "fields": [ ... ]},
  {"title": "Profile", "fields": [ ... ]}
]}
```

Nested sections: `{"type": "expansion", "fields": [...]}` and
`{"type": "group", "fields": [...]}` — children keep flat ids, so the whole
controller API works on them. Add `"nested": true` to a group to submit its
children as a nested map under the group id.

## Field UI styles (JSON-driven)

Five built-in input looks, switchable from JSON at three levels — app theme
default, form root, and per field (most specific wins):

```json
{
  "style": {"variant": "rounded", "borderColor": "#3F51B5"},
  "fields": [
    {"type": "text", "id": "name", "label": "Name"},
    {"type": "email", "id": "email",
     "style": {"variant": "filled", "fillColor": "#EEF0FB",
               "textStyle": {"fontSize": 16, "fontWeight": "w600"}}}
  ]
}
```

Variants: `outlined`, `rounded` (pill), `filled`, `underline`, `none`.
Per-style knobs: `borderRadius`, `fillColor`, `borderColor`,
`focusedBorderColor`, `borderWidth`, `dense`, `contentPadding`,
`labelBehavior` (`auto`/`always`/`never`), `textStyle` / `labelStyle` /
`hintStyle` (`fontSize`, `color`, `fontWeight`, `italic`, `letterSpacing`).
Colors are `#RGB` / `#RRGGBB` / `#AARRGGBB`, a theme role (`"primary"`,
`"surfaceContainer"`, …) or a `{"light": "#FFF", "dark": "#222"}` pair. The field-level key can be `style` or
`decoration` — both are accepted. App-wide default:
`DynamicFormThemeData(defaultFieldStyle: ...)`. Because style lives in the
JSON, changing it at runtime restyles the form while preserving values.

## Edit mode (prefilled forms)

Open the same JSON form prefilled with an existing record — three ways:

```dart
// 1. From code — wins over everything:
DynamicForm(controller: c, json: formJson,
    initialData: {'name': 'Rupesh', 'country': 'IN'})

// 2. From the JSON itself — server ships definition + record together:
// {"fields": [...], "data": {"name": "Rupesh", "country": "IN"}}

// 3. Programmatically, after an async fetch:
controller.setFormData(record, asInitial: true);
```

Edit-mode semantics are handled correctly everywhere:

- The prefilled form starts **clean** — the discard guard only triggers
  after the user actually edits something.
- Typing a field back to its record value makes the form clean again
  (deep-compared baseline).
- `controller.reset()` restores the **record**, not the field defaults.
- Runtime JSON changes preserve both the values and the dirty baseline.
- Passing `initialData` with different content re-prefills at runtime
  (switching the edit target).

## Dirty tracking & discard guard

The controller tracks unsaved changes (deep-compared against the last clean
baseline): `controller.isDirty`, the listenable `controller.dirty`, and
`controller.markClean()` (called automatically on attach, `reset()` and a
successful `submit()`).

Enable the back-navigation guard from JSON — when the user edited something
and navigates back, a confirmation dialog asks before discarding:

```json
{
  "confirmDiscard": true,
  "discardTitle": "Discard changes?",
  "discardMessage": "You have unsaved changes.",
  "fields": [ ... ]
}
```

- `"confirmDiscard": false` (or omitted) disables it — fully dynamic.
- Code override wins: `DynamicForm(confirmDiscard: true/false, ...)`.
- Title/message fall back to the localized defaults (all 6 locales).
- Fully custom dialog:
  `DynamicFormThemeData(discardDialogBuilder: (context) async => ...)` —
  return `true` to leave, `false`/`null` to stay.

## Theming

### Light & dark from JSON

By default the form follows your app theme. A `theme` block customizes both
modes; every key is optional:

```json
"theme": {
  "mode": "system",
  "seedColor": "#3F51B5",
  "light": {"surface": "#FFFFFF"},
  "dark": {"seedColor": "#9FA8DA", "style": {"variant": "filled"}},
  "fontFamily": "Inter",
  "fieldSpacing": 20
}
```

`mode` is `light`, `dark` or `system`; leave it out to follow the app. Color
roles: `primary`, `onPrimary`, `secondary`, `onSecondary`, `surface`,
`onSurface`, `onSurfaceVariant`, `outline`, `error`, `onError`. From code:
`DynamicForm(themeMode: ThemeMode.dark, theme: FormThemeConfig(...))`.
Switching the theme keeps all entered values.

### From Flutter

```dart
DynamicFormTheme(
  data: DynamicFormThemeData(
    fieldSpacing: 20,
    decorationBuilder: (context, field, decoration) =>
        decoration.copyWith(border: const OutlineInputBorder()),
    errorBuilder: (context, message) => MyErrorBanner(message),
    loadingBuilder: (context) => const MySpinner(),
  ),
  child: DynamicForm(...),
)
```

Material 3 by default; the form inherits your app `ThemeData`
(light/dark/high-contrast follow automatically). Every renderer can be
replaced wholesale via `FieldFactory.register`.

## Localization

Built-in message locales: `en`, `hi`, `ar` (RTL), `es`, `fr`, `de`.

```dart
DynamicFormController(locale: 'ar');
controller.setLocale('hi'); // switch at runtime, values are kept
FormLocalizations.addTranslations('ta', {'required': 'இது தேவை'});
```

Texts in the JSON can carry their own translations:
`"label": {"en": "Name", "hi": "नाम"}`.

## State management

The package is self-contained (plain `ChangeNotifier` + `ValueNotifier`), so
it plugs into anything:

```dart
// Provider
ChangeNotifierProvider(create: (_) => DynamicFormController());

// Riverpod
final formControllerProvider =
    Provider.autoDispose((ref) {
  final c = DynamicFormController();
  ref.onDispose(c.dispose);
  return c;
});

// Bloc — forward changes into your bloc
controller.onChanged = (id, value, data) =>
    context.read<FormBloc>().add(FormFieldChanged(id, value));

// GetX
class FormCtrl extends GetxController {
  final form = DynamicFormController();
  @override void onClose() { form.dispose(); super.onClose(); }
}
```

## Accessibility

Semantic labels from JSON `label`s, full keyboard navigation
(`textInputAction: next` + focus API), screen-reader friendly Material
widgets, and high-contrast support via your app theme.

## Example

See [`example/lib/main.dart`](example/lib/main.dart) for a complete
registration demo: conditional state dropdown fed by a simulated API,
age-gated license field, chips, sliders, rating, color picker, image /
camera / file pickers and multi-rule validation, plus an order form with
repeating rows, computed totals and a light / dark switch.

## License

MIT © Rupesh Rajak

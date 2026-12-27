import 'package:flutter/widgets.dart';
import '../conditions/condition_evaluator.dart';
import '../expressions/form_expression.dart';
import '../localization/form_localizations.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../models/form_config.dart';
import '../models/option_item.dart';
import '../models/validator_config.dart';
import '../utils/json_utils.dart';
import '../validators/field_validator.dart';
import '../validators/validator_registry.dart';
import 'field_state.dart';
import 'repeater_controller.dart';

/// Controls a [DynamicForm]: values, validation, visibility, focus and
/// runtime mutation of the field list — analogous to a
/// [TextEditingController] but for the whole form.
///
/// The controller works standalone (no widget required) which makes it easy
/// to drive from Provider, Riverpod, Bloc or GetX.
class DynamicFormController extends ChangeNotifier {
  /// Creates a controller.
  ///
  /// [locale] selects built-in validation messages (`en`, `hi`, `ar`, `es`,
  /// `fr`, `de`). [optionsLoader] resolves `optionsUrl` / async options.
  DynamicFormController({
    String locale = 'en',
    this.optionsLoader,
    Map<String, CustomValidatorFn> customValidators = const {},
    Map<String, AsyncValidatorFn> asyncValidators = const {},
  }) : _l10n = FormLocalizations(locale),
       _customValidators = Map.of(customValidators),
       _asyncValidators = Map.of(asyncValidators);

  FormLocalizations _l10n;

  /// Localized messages used by validators.
  FormLocalizations get l10n => _l10n;

  /// Bumped by [setLocale]; an attached [DynamicForm] re-reads its JSON.
  final ValueNotifier<int> localeRevision = ValueNotifier<int>(0);

  /// Switches the language at runtime. Entered values are kept, and errors
  /// already shown are translated. An attached [DynamicForm] re-reads its
  /// JSON, so fields added with [addField] have to be added again.
  void setLocale(String locale) {
    if (locale == _l10n.locale) return;
    final shown = getErrors().keys.toList();
    _l10n = FormLocalizations(locale);
    for (final s in _states.values) {
      s.repeater?.setLocale(locale);
    }
    localeRevision.value++;
    for (final id in shown) {
      if (hasField(id)) validateField(id);
    }
    structureRevision.value++;
    notifyListeners();
  }

  /// Async loader for dynamic options.
  final OptionsLoader? optionsLoader;

  final Map<String, CustomValidatorFn> _customValidators;
  final Map<String, AsyncValidatorFn> _asyncValidators;
  final Map<String, FieldRuntimeState> _states = {};

  // Child field id -> id of the nested group that holds it.
  final Map<String, String> _parents = {};

  // Child field id -> id of the group or expansion that shows it.
  final Map<String, String> _holders = {};
  List<FieldRuntimeState> _conditional = const [];
  List<FieldRuntimeState> _computed = const [];
  final Map<String, int> _optionRequests = {};
  final Set<String> _dirtyIds = {};
  final List<String> _order = [];

  /// Bumped whenever the *structure* changes (field added/removed, form
  /// attached). The [DynamicForm] listens to this — value changes never
  /// rebuild the whole list.
  final ValueNotifier<int> structureRevision = ValueNotifier<int>(0);

  /// Whether the form has unsaved changes relative to the last clean state
  /// (attach, [reset], [markClean] or a successful [submit]).
  final ValueNotifier<bool> dirty = ValueNotifier<bool>(false);

  /// Whether [submitAsync] is running.
  final ValueNotifier<bool> submitting = ValueNotifier<bool>(false);

  Map<String, Object?> _cleanSnapshot = {};

  FormConfig? _config;
  bool _disposed = false;

  /// Called by [DynamicFormController.submit] after successful validation.
  void Function(Map<String, dynamic> data)? onSubmit;

  /// Called when any value changes.
  void Function(String fieldId, Object? value, Map<String, dynamic> data)?
  onChanged;

  /// Called after every [validate] with the current error map.
  void Function(Map<String, String> errors)? onValidation;

  /// Called when [submit] fails validation.
  void Function(Map<String, String> errors)? onError;

  /// Called when loading the options of a field fails.
  void Function(String fieldId, Object error)? onOptionsError;

  /// Called when a field is added at runtime.
  void Function(FieldConfig field)? onFieldAdded;

  /// Called when a field is removed at runtime.
  void Function(String fieldId)? onFieldRemoved;

  /// The attached form configuration.
  FormConfig? get config => _config;

  /// Field ids in render order.
  List<String> get fieldOrder => List.unmodifiable(_order);

  /// Runtime state for [id] (throws if unknown).
  FieldRuntimeState state(String id) {
    final s = _states[id];
    if (s == null) {
      throw ArgumentError(
        'Unknown field id "$id". Known: ${_order.join(', ')}',
      );
    }
    return s;
  }

  /// Rows of the `repeater` field [id].
  RepeaterController repeater(String id) =>
      state(id).repeater ??
      (throw ArgumentError('Field "$id" is not a repeater.'));

  /// Creates a controller for a nested sub-form that shares this one's
  /// language, validators and options loader.
  DynamicFormController createChild() => DynamicFormController(
    locale: _l10n.locale,
    optionsLoader: optionsLoader,
    customValidators: _customValidators,
    asyncValidators: _asyncValidators,
  );

  /// Whether [id] exists.
  bool hasField(String id) => _states.containsKey(id);

  // ---------------------------------------------------------------- attach

  /// Prefill record for edit-mode forms: field id → value. Merged from the
  /// JSON root `"data"` map and the `initialData` given to [attach] /
  /// [DynamicForm]. [reset] restores these values, and they form the clean
  /// baseline for dirty tracking (an untouched edit form is NOT dirty).
  Map<String, dynamic> get initialData => Map.unmodifiable(_initialData);
  Map<String, dynamic> _initialData = {};

  Object? _initialFor(FieldConfig config) {
    if (_isContainer(config.type)) return null;
    final found = _find(_initialData, config);
    return found != null
        ? found.value
        : (config.initialValue ?? config.defaultValue);
  }

  // Reads a field from a record keyed by id, by name, or nested like the
  // output of getFormData, so submitted data can be loaded back.
  ({Object? value})? _find(Map<String, dynamic> record, FieldConfig config) {
    if (record.containsKey(config.id)) return (value: record[config.id]);
    final key = config.name ?? config.id;
    final parent = _parents[config.id];
    if (parent == null) {
      return record.containsKey(key) ? (value: record[key]) : null;
    }
    final box = _find(record, _states[parent]!.config)?.value;
    return box is Map && box.containsKey(key) ? (value: box[key]) : null;
  }

  /// Attaches a parsed form, optionally prefilled with [initialData] (an
  /// existing record for edit mode). Safe to call again with new JSON —
  /// values *and* the dirty baseline of surviving field ids are preserved
  /// unless [preserveValues] is false.
  void attach(
    FormConfig config, {
    bool preserveValues = true,
    Map<String, dynamic>? initialData,
  }) {
    final oldValues = <String, Object?>{
      if (preserveValues)
        for (final id in _order) id: _states[id]!.value.value,
    };
    final oldBaseline = preserveValues
        ? Map<String, Object?>.of(_cleanSnapshot)
        : const <String, Object?>{};
    // Detach the old states first; widgets still listen to them until the
    // next build.
    final oldStates = _states.values.toList();
    _states.clear();
    _order.clear();
    _parents.clear();
    _holders.clear();
    _config = config;
    _initialData = {...config.initialData, ...?initialData};
    final fields = _flatten(config.allFields).toList();
    fields.forEach(_register);
    for (final field in fields) {
      final s = _states[field.id];
      if (s == null || !identical(s.config, field)) continue;
      if (oldValues.containsKey(field.id)) {
        s.value.value = oldValues[field.id];
      } else {
        s.value.value = _initialFor(field);
      }
    }
    _indexDerived();
    _reevaluate();
    _loadAsyncOptions();
    // Surviving fields keep their previous baseline so a runtime JSON change
    // (restyle, added field) never silently swallows the dirty state.
    _cleanSnapshot = {
      for (final id in _order)
        id: oldBaseline.containsKey(id)
            ? oldBaseline[id]
            : _states[id]!.value.value,
    };
    _updateDirty();
    structureRevision.value++;
    notifyListeners();
    for (final s in oldStates) {
      s.dispose();
    }
  }

  // ----------------------------------------------------------------- dirty

  /// True when any value differs from the last clean snapshot.
  bool get isDirty => dirty.value;

  /// Takes the current values as the new clean baseline (e.g. after saving
  /// a draft). Called automatically on attach, [reset] and successful
  /// [submit].
  void markClean() {
    _cleanSnapshot = _valuesSnapshot();
    _dirtyIds.clear();
    dirty.value = false;
  }

  Map<String, Object?> _valuesSnapshot() => {
    for (final id in _order) id: _states[id]!.value.value,
  };

  void _updateDirty() {
    _dirtyIds.clear();
    for (final id in _order) {
      if (!deepJsonEquals(_states[id]!.value.value, _cleanSnapshot[id])) {
        _dirtyIds.add(id);
      }
    }
    dirty.value = _dirtyIds.isNotEmpty;
  }

  // Checks only the changed field, so typing stays O(1) in large forms.
  void _touchDirty(String id) {
    deepJsonEquals(_states[id]!.value.value, _cleanSnapshot[id])
        ? _dirtyIds.remove(id)
        : _dirtyIds.add(id);
    dirty.value = _dirtyIds.isNotEmpty;
  }

  Iterable<FieldConfig> _flatten(List<FieldConfig> fields) sync* {
    for (final f in fields) {
      yield f;
      if (f.type == FieldType.expansion || f.type == FieldType.group) {
        // Children of groups keep their own ids in the flat state map so the
        // whole controller API works on nested fields too.
        for (final child in _flatten(f.fields)) {
          if (f.isNested) _parents.putIfAbsent(child.id, () => f.id);
          if (f.id.isNotEmpty) _holders.putIfAbsent(child.id, () => f.id);
          yield child;
        }
      }
    }
  }

  void _register(FieldConfig field) {
    if (field.id.isEmpty) return;
    if (_states.containsKey(field.id)) {
      assert(() {
        debugPrint(
          'json_form_engine: duplicate field id "${field.id}" '
          'was ignored.',
        );
        return true;
      }());
      return;
    }
    _states[field.id] = _createState(field);
    _order.add(field.id);
  }

  FieldRuntimeState _createState(FieldConfig field) {
    final s = FieldRuntimeState(field);
    if (field.type == FieldType.repeater) {
      final repeater = s.repeater = RepeaterController(this, field);
      s.value.addListener(() {
        final normalized = repeater.sync(s.value.value);
        if (normalized != null && !deepJsonEquals(normalized, s.value.value)) {
          s.value.value = normalized;
        }
      });
      final initial = repeater.sync(s.value.value);
      if (initial != null) s.value.value = initial;
    }
    return s;
  }

  // ---------------------------------------------------------------- values

  /// Returns the current value of [id].
  Object? getValue(String id) => _states[id]?.value.value;

  /// Sets the value of [id], re-evaluates conditional logic and fires
  /// [onChanged]. Set [validate] to true to validate the field immediately.
  void setValue(String id, Object? value, {bool validate = false}) {
    final s = state(id);
    if (deepJsonEquals(s.value.value, value)) return;
    s.value.value = value;
    if (validate) {
      validateField(id);
    } else if (s.error.value != null) {
      // Live re-validation once a field has shown an error.
      validateField(id);
    }
    _reloadDependentOptions({id});
    _reevaluate();
    _touchDirty(id);
    if (onChanged != null) onChanged!(id, value, getFormData());
    notifyListeners();
  }

  /// Clears the value and error of [id].
  void clearField(String id) {
    setValue(id, null);
    state(id).error.value = null;
    notifyListeners();
  }

  /// Resets every field to its pristine value — the prefilled record value
  /// in edit mode, otherwise the config initial/default — clears errors and
  /// marks the form clean.
  void reset() {
    for (final s in _states.values) {
      s.value.value = _initialFor(s.config);
      s.error.value = null;
    }
    _reevaluate();
    markClean();
    _loadAsyncOptions(dependentOnly: true);
    notifyListeners();
  }

  /// Current form data for **visible** fields (hidden-type fields included;
  /// conditionally hidden fields excluded). Pass [includeHidden] for all.
  Map<String, dynamic> getFormData({bool includeHidden = false}) {
    final data = <String, dynamic>{};
    final boxes = <String, Map<String, dynamic>>{};
    for (final id in _order) {
      final s = _states[id]!;
      final type = s.config.type;
      if (!_isDataField(type)) continue;
      final shown = type == FieldType.hidden
          ? _isHolderShown(id)
          : _isShown(id);
      if (!includeHidden && !shown) continue;
      final target = boxes[_parents[id]] ?? data;
      final key = s.config.name ?? id;
      if (s.config.isNested) {
        target[key] = boxes[id] = <String, dynamic>{};
      } else if (!_isContainer(type) || s.value.value != null) {
        target[key] = s.value.value;
      }
    }
    return data;
  }

  // A field inside a hidden group is hidden too.
  bool _isShown(String id) => _states[id]!.visible.value && _isHolderShown(id);

  bool _isHolderShown(String id) {
    final holder = _holders[id];
    return holder == null || !_states.containsKey(holder) || _isShown(holder);
  }

  // Values under both field ids and submission names, for logic lookups.
  Map<String, dynamic> _logicData() => {
    ...getFormData(includeHidden: true),
    for (final id in _order)
      if (!_isContainer(_states[id]!.config.type)) id: _states[id]!.value.value,
  };

  /// Bulk-sets values from a map. Keys are field ids or submission names, so
  /// the output of [getFormData] can be loaded back.
  ///
  /// Pass `asInitial: true` when loading an existing record for editing:
  /// the data becomes the pristine baseline — the form stays clean (no
  /// discard dialog until the user actually edits) and [reset] restores it.
  void setFormData(Map<String, dynamic> data, {bool asInitial = false}) {
    final changed = <String>{};
    for (final id in _order) {
      final s = _states[id]!;
      if (_isContainer(s.config.type)) continue;
      final found = _find(data, s.config);
      if (found == null || deepJsonEquals(found.value, s.value.value)) continue;
      s.value.value = found.value;
      changed.add(id);
    }
    if (asInitial) _initialData = {..._initialData, ...data};
    _reloadDependentOptions(changed, keepValues: true);
    _reevaluate();
    if (asInitial) {
      markClean();
    } else {
      _updateDirty();
    }
    notifyListeners();
  }

  static bool _isContainer(FieldType t) =>
      t == FieldType.group || t == FieldType.expansion;

  static bool _isDataField(FieldType t) => !const {
    FieldType.label,
    FieldType.divider,
    FieldType.spacer,
    FieldType.sectionHeader,
  }.contains(t);

  // ------------------------------------------------------------ validation

  List<FieldValidator> _validatorsFor(FieldRuntimeState s) {
    final list = <FieldValidator>[];
    if (s.required.value) {
      list.add(
        RequiredValidator(
          s.config.validators.where((v) => v.type == 'required').firstOrNull ??
              const ValidatorConfig(type: 'required'),
        ),
      );
    }
    for (final cfg in s.config.validators) {
      if (cfg.type == 'required' || cfg.type == 'async') continue;
      if (cfg.type == 'custom') {
        final fn = _customValidators[cfg.params['name'] ?? cfg.value];
        if (fn != null) list.add(CustomValidator(cfg, fn));
        continue;
      }
      final v = ValidatorRegistry.build(cfg);
      if (v != null) list.add(v);
    }
    if (s.config.minLength != null) {
      list.add(MinLengthValidator(_cfg('minLength', s.config.minLength)));
    }
    if (s.config.maxLength != null) {
      list.add(MaxLengthValidator(_cfg('maxLength', s.config.maxLength)));
    }
    if (s.config.regex != null) {
      list.add(RegexValidator(_cfg('regex', s.config.regex)));
    }
    return list;
  }

  static ValidatorConfig _cfg(String type, Object? value) =>
      ValidatorConfig(type: type, value: value);

  /// Validates one field; returns its error (null = valid).
  String? validateField(String id) => _validate(id, null);

  // [data] is shared by a whole validate() pass instead of rebuilt per field.
  String? _validate(String id, Map<String, dynamic>? shared) {
    final s = state(id);
    if (!_isShown(id) || !s.enabled.value) {
      s.error.value = null;
      return null;
    }
    final data = shared ?? _logicData();
    String? error;
    for (final v in _validatorsFor(s)) {
      error = v.validate(s.value.value, data, l10n);
      if (error != null) break;
    }
    final repeater = s.repeater;
    if (repeater != null && !repeater.validate()) {
      error ??= l10n.message('invalidItems');
    }
    s.error.value = error;
    return error;
  }

  /// Validates all fields; returns true when the form is valid.
  bool validate() {
    var valid = true;
    final data = _logicData();
    for (final id in _order) {
      if (_validate(id, data) != null) valid = false;
    }
    onValidation?.call(getErrors());
    return valid;
  }

  /// Whether any field has a registered `{"type": "async"}` validator.
  bool get hasAsyncValidators =>
      _states.values.any(_hasAsync) ||
      _states.values.any(
        (s) =>
            s.repeater?.rows.any((r) => r.controller.hasAsyncValidators) ??
            false,
      );

  bool _hasAsync(FieldRuntimeState s) => _asyncRules(s).isNotEmpty;

  Iterable<(ValidatorConfig, AsyncValidatorFn)> _asyncRules(
    FieldRuntimeState s,
  ) sync* {
    for (final cfg in s.config.validators) {
      if (cfg.type != 'async') continue;
      final fn = _asyncValidators[cfg.params['name'] ?? cfg.value];
      assert(
        fn != null,
        'Async validator of "${s.config.id}" is not registered.',
      );
      if (fn != null) yield (cfg, fn);
    }
  }

  /// Runs the normal validators, then the async ones of every field that
  /// passed. Returns true when the whole form is valid.
  Future<bool> validateAsync() async {
    while (!_disposed) {
      if (!validate()) return false;
      final before = _valuesSnapshot();
      final results = await Future.wait([
        for (final id in [..._order]) _validateFieldAsync(_states[id]!, id),
      ]);
      if (_disposed) return false;
      // Edited while waiting: the results are stale, so check again.
      if (!deepJsonEquals(before, _valuesSnapshot())) continue;
      if (!results.contains(false)) return true;
      onValidation?.call(getErrors());
      return false;
    }
    return false;
  }

  Future<bool> _validateFieldAsync(FieldRuntimeState s, String id) async {
    bool alive() => !_disposed && identical(_states[id], s);
    var valid = true;
    final repeater = s.repeater;
    if (repeater != null) {
      if (!_isShown(id) || !s.enabled.value) return true;
      for (final row in repeater.rows) {
        if (!await row.controller.validateAsync()) valid = false;
      }
      if (!valid && alive()) s.error.value = l10n.message('invalidItems');
      return valid;
    }
    final rules = _asyncRules(s).toList();
    if (rules.isEmpty ||
        !_states.containsKey(id) ||
        !_isShown(id) ||
        !s.enabled.value ||
        FieldValidator.isEmpty(s.value.value)) {
      return true;
    }
    s.validating.value = true;
    final value = s.value.value;
    try {
      for (final (cfg, fn) in rules) {
        String? error;
        try {
          error = await fn(value, _logicData());
          if (error != null) error = cfg.message ?? error;
        } catch (_) {
          // Fail closed: an unreachable check must not count as a pass.
          error = l10n.message('asyncFailed');
        }
        if (!alive()) return false;
        if (error != null) {
          if (deepJsonEquals(value, s.value.value)) s.error.value = error;
          return false;
        }
      }
      return true;
    } finally {
      if (alive()) s.validating.value = false;
    }
  }

  /// Like [submit], but also waits for async validators. Calls made while
  /// one is running return null.
  Future<Map<String, dynamic>?> submitAsync() async {
    if (submitting.value) return null;
    submitting.value = true;
    try {
      final valid = await validateAsync();
      if (_disposed) return null;
      return valid ? _accept() : _reject();
    } finally {
      if (!_disposed) submitting.value = false;
    }
  }

  /// Validates, then either fires [onSubmit] with the data (returning it)
  /// or fires [onError] and returns null.
  Map<String, dynamic>? submit() {
    return validate() ? _accept() : _reject();
  }

  Map<String, dynamic>? _reject() {
    onError?.call(getErrors());
    final firstError = _order
        .where((id) => _states[id]!.error.value != null)
        .firstOrNull;
    if (firstError != null) focusField(firstError);
    return null;
  }

  Map<String, dynamic> _accept() {
    final data = getFormData();
    markClean();
    onSubmit?.call(data);
    return data;
  }

  /// Current error map (field id → message).
  Map<String, String> getErrors() => {
    for (final id in _order)
      if (_states[id]!.error.value != null) id: _states[id]!.error.value!,
  };

  /// Clears all validation errors.
  void clearErrors() {
    for (final s in _states.values) {
      s.error.value = null;
    }
  }

  // ------------------------------------------------- structure mutation

  /// Adds a field at runtime (optionally at [index] in render order).
  void addField(FieldConfig field, {int? index}) {
    // Replaced fields go first, so their old group links are gone too.
    for (final f in _flatten([field]).toList()) {
      removeField(f.id);
    }
    final added = <String>[];
    var at = index?.clamp(0, _order.length) ?? _order.length;
    for (final f in _flatten([field]).toList()) {
      if (f.id.isEmpty || _states.containsKey(f.id)) continue;
      final s = _states[f.id] = _createState(f);
      final record = _isContainer(f.type) ? null : _find(_initialData, f);
      if (record != null) s.value.value = record.value;
      _order.insert(at++, f.id);
      added.add(f.id);
    }
    _indexDerived();
    _reevaluate();
    for (final id in added) {
      _cleanSnapshot[id] = _states[id]!.value.value;
      _loadOptionsFor(id);
    }
    _updateDirty();
    structureRevision.value++;
    onFieldAdded?.call(field);
    notifyListeners();
  }

  /// Removes a field at runtime.
  void removeField(String id) {
    final removed = _states[id];
    if (removed == null) return;
    // Children of a removed group go with it.
    final states = [
      for (final f in _flatten([removed.config]))
        if (_states.remove(f.id) case final FieldRuntimeState s) s,
    ];
    for (final s in states) {
      _order.remove(s.config.id);
      _cleanSnapshot.remove(s.config.id);
      _parents.remove(s.config.id);
      _holders.remove(s.config.id);
    }
    _indexDerived();
    _reevaluate();
    _updateDirty();
    structureRevision.value++;
    onFieldRemoved?.call(id);
    notifyListeners();
    for (final s in states) {
      s.dispose();
    }
  }

  /// Hides [id] (dynamic visibility, wins until conditions re-evaluate it).
  void hideField(String id) => state(id).visible.value = false;

  /// Shows [id].
  void showField(String id) => state(id).visible.value = true;

  /// Enables [id].
  void enableField(String id) => state(id).enabled.value = true;

  /// Disables [id].
  void disableField(String id) => state(id).enabled.value = false;

  /// Marks [id] required / not required at runtime.
  void setRequired(String id, {required bool required}) =>
      state(id).required.value = required;

  /// Replaces the options of a selection field at runtime.
  void setOptions(String id, List<OptionItem> options) =>
      state(id).options.value = options;

  // ---------------------------------------------------------------- focus

  /// Requests focus on [id].
  void focusField(String id) => state(id).focusNode.requestFocus();

  /// Removes focus from all fields.
  void unfocus() {
    for (final s in _states.values) {
      s.focusNode.unfocus();
    }
  }

  // ------------------------------------------------------------ listening

  /// Listens to changes of one field's value. Returns a cancel function.
  VoidCallback listen(String id, void Function(Object? value) listener) {
    final s = state(id);
    void wrapped() => listener(s.value.value);
    s.value.addListener(wrapped);
    return () => s.value.removeListener(wrapped);
  }

  // ----------------------------------------------------------- conditions

  void _indexDerived() {
    _conditional = [
      for (final s in _states.values)
        if (s.config.visibleWhen != null ||
            s.config.enabledWhen != null ||
            s.config.requiredWhen != null)
          s,
    ];
    _computed = [
      for (final s in _states.values)
        if (s.config.compute != null) s,
    ];
  }

  /// Updates computed values, then visibility / enabled / required rules.
  void _reevaluate() {
    if (_conditional.isEmpty && _computed.isEmpty) return;
    var data = _logicData();
    // One pass per computed field settles any chain (subtotal -> tax ->
    // total) and also ends if two fields depend on each other.
    for (var pass = 0; pass < _computed.length; pass++) {
      var changed = false;
      for (final s in _computed) {
        final FormExpression compute = s.config.compute!;
        final next = compute.evaluate(data);
        if (deepJsonEquals(next, s.value.value)) continue;
        s.value.value = next;
        changed = true;
        data = _logicData();
        _touchDirty(s.config.id);
        if (s.error.value != null) validateField(s.config.id);
      }
      if (!changed) break;
    }
    for (final s in _conditional) {
      final c = s.config;
      if (c.visibleWhen != null) {
        s.visible.value = ConditionEvaluator.evaluate(c.visibleWhen!, data);
      }
      if (c.enabledWhen != null) {
        s.enabled.value = ConditionEvaluator.evaluate(c.enabledWhen!, data);
      }
      if (c.requiredWhen != null) {
        s.required.value = ConditionEvaluator.evaluate(c.requiredWhen!, data);
      }
    }
  }

  // -------------------------------------------------------- async options

  void _loadAsyncOptions({bool dependentOnly = false}) {
    for (final id in _order) {
      if (dependentOnly && _dependencies(_states[id]!).isEmpty) continue;
      _loadOptionsFor(id);
    }
  }

  /// Loads the options of [id] again, for example after an error.
  Future<void> reloadOptions(String id) => _loadOptionsFor(id);

  Future<void> _loadOptionsFor(String id) async {
    final s = _states[id];
    final loader = optionsLoader;
    if (s == null || loader == null) return;
    final needsLoad =
        s.config.optionsUrl != null ||
        (s.config.options.isEmpty && _isSelection(s.config.type));
    if (!needsLoad) return;
    // Only the newest request may write: a slow old answer is dropped.
    final request = _optionRequests[id] = (_optionRequests[id] ?? 0) + 1;
    bool current() =>
        !_disposed &&
        identical(_states[id], s) &&
        _optionRequests[id] == request;
    s.loadingOptions.value = true;
    s.optionsError.value = null;
    try {
      final options = await loader(id, _logicData());
      if (current()) s.options.value = options;
    } catch (error) {
      if (current()) {
        s.optionsError.value = error;
        onOptionsError?.call(id, error);
      }
    } finally {
      if (current()) s.loadingOptions.value = false;
    }
  }

  static List<Object?> _dependencies(FieldRuntimeState s) =>
      switch (s.config.extra['dependsOn']) {
        final List<dynamic> list => list,
        final String id => [id],
        _ => const [],
      };

  // Reloads options along dependency chains (country -> state -> city).
  void _reloadDependentOptions(Set<String> changed, {bool keepValues = false}) {
    final pending = [...changed];
    final seen = {...changed};
    while (pending.isNotEmpty) {
      final source = pending.removeLast();
      for (final s in _states.values) {
        final id = s.config.id;
        if (!_dependencies(s).contains(source) || !seen.add(id)) continue;
        if (!keepValues && s.value.value != null) {
          s.value.value = null;
          _touchDirty(id);
        }
        pending.add(id);
        _loadOptionsFor(id);
      }
    }
  }

  static bool _isSelection(FieldType t) => const {
    FieldType.dropdown,
    FieldType.multiselect,
    FieldType.country,
    FieldType.state,
    FieldType.city,
    FieldType.autocomplete,
    FieldType.typeahead,
  }.contains(t);

  @override
  void dispose() {
    _disposed = true;
    for (final s in _states.values) {
      s.dispose();
    }
    _states.clear();
    localeRevision.dispose();
    submitting.dispose();
    structureRevision.dispose();
    dirty.dispose();
    super.dispose();
  }
}

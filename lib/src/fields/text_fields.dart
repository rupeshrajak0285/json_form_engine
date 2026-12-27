import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../controllers/field_state.dart';
import '../models/field_config.dart';
import '../models/field_type.dart';
import '../utils/field_utils.dart';
import 'decoration_helper.dart';

/// Renderer for every text-like field type (text, textarea, password, email,
/// number, decimal, phone, url, search, otp, pin, readOnly and the
/// rich-text fallbacks).
class DynamicTextField extends StatefulWidget {
  /// Creates a text field bound to [field] in [controller].
  const DynamicTextField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  @override
  State<DynamicTextField> createState() => _DynamicTextFieldState();
}

class _DynamicTextFieldState extends State<DynamicTextField> {
  late final TextEditingController _text;
  late FieldRuntimeState _state;
  bool _obscured = true;

  FieldConfig get field => widget.field;

  @override
  void initState() {
    super.initState();
    _state = widget.controller.state(field.id);
    _text = TextEditingController(text: _format(_state.value.value));
    _state.value.addListener(_syncText);
  }

  @override
  void didUpdateWidget(DynamicTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New JSON creates new field states; keep following the current one.
    final next = widget.controller.state(field.id);
    if (identical(next, _state)) return;
    _state.value.removeListener(_syncText);
    _state = next..value.addListener(_syncText);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncText();
    });
  }

  // A computed 1200.0 reads better as 1200.
  String _format(Object? value) =>
      field.compute != null &&
          value is double &&
          value.isFinite &&
          value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value?.toString() ?? '';

  // External setValue / reset / computed values → the text controller.
  void _syncText() {
    final value = _state.value.value;
    final text = _format(value);
    if (_text.text == text || _parse(_text.text) == value) return;
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  // Typing "1." or "-" must not be rewritten to its parsed form.
  Object? _parse(String text) {
    if (text.isEmpty) return null;
    return switch (field.type) {
      FieldType.number => int.tryParse(text) ?? text,
      FieldType.decimal => double.tryParse(text) ?? text,
      _ => text,
    };
  }

  @override
  void dispose() {
    _state.value.removeListener(_syncText);
    _text.dispose();
    super.dispose();
  }

  bool get _isObscure =>
      field.obscureText ||
      field.type == FieldType.password ||
      field.type == FieldType.pin;

  bool get _isOtp => field.type == FieldType.otp || field.type == FieldType.pin;

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final l10n = widget.controller.l10n;
    final maxLines =
        field.type == FieldType.textarea ||
            field.type == FieldType.richText ||
            field.type == FieldType.markdown ||
            field.type == FieldType.htmlEditor
        ? (field.ex<int>('rows') ?? 4)
        : 1;
    final otpLength = field.ex<int>('length') ?? 6;

    return ValueListenableBuilder<String?>(
      valueListenable: state.error,
      builder: (context, error, _) => ValueListenableBuilder<bool>(
        valueListenable: state.enabled,
        builder: (context, enabled, _) => TextField(
          controller: _text,
          focusNode: state.focusNode,
          enabled: enabled,
          readOnly:
              field.readOnly ||
              field.type == FieldType.readOnly ||
              field.compute != null,
          autofocus: field.autofocus,
          obscureText: _isObscure && _obscured,
          maxLines: _isObscure ? 1 : maxLines,
          maxLength: _isOtp ? otpLength : null,
          textAlign: _isOtp ? TextAlign.center : TextAlign.start,
          style:
              resolveFieldStyle(context, field, widget.controller).textStyle ??
              (_isOtp
                  ? const TextStyle(letterSpacing: 16, fontSize: 22)
                  : null),
          keyboardType: _isOtp
              ? TextInputType.number
              : FieldUtils.keyboardType(field),
          textInputAction: FieldUtils.inputAction(field),
          inputFormatters: FieldUtils.formatters(field),
          decoration: buildFieldDecoration(
            context,
            field,
            widget.controller,
            errorText: error,
            suffix: _isObscure && !_isOtp
                ? IconButton(
                    icon: Icon(
                      _obscured ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _obscured = !_obscured),
                    tooltip: l10n.message(_obscured ? 'show' : 'hide'),
                  )
                : null,
          ).copyWith(counterText: _isOtp ? '' : null),
          onChanged: (v) => widget.controller.setValue(field.id, _parse(v)),
          onSubmitted: (_) {
            if (FieldUtils.inputAction(field) != TextInputAction.done) {
              state.focusNode.nextFocus();
            }
          },
        ),
      ),
    );
  }
}

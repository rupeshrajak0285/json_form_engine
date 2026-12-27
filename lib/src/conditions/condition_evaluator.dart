import '../models/condition.dart';
import '../validators/field_validator.dart';

/// Evaluates [Condition] trees against current form data.
class ConditionEvaluator {
  const ConditionEvaluator._();

  static final Map<String, bool Function(Object? actual, Object? expected)>
  _operators = {};

  /// Adds (or overrides) an operator usable as `"operator": name`.
  static void registerOperator(
    String name,
    bool Function(Object? actual, Object? expected) test,
  ) => _operators[name] = test;

  /// Returns whether [condition] holds for [data].
  static bool evaluate(Condition condition, Map<String, dynamic> data) {
    if (condition.expression != null) {
      return condition.expression!.evaluateBool(data);
    }
    if (condition.and != null) {
      return condition.and!.every((c) => evaluate(c, data));
    }
    if (condition.or != null) {
      return condition.or!.any((c) => evaluate(c, data));
    }
    if (condition.not != null) {
      return !evaluate(condition.not!, data);
    }
    return _leaf(condition, data);
  }

  static bool _leaf(Condition c, Map<String, dynamic> data) {
    final actual = data[c.field];
    final expected = c.value;
    final custom = _operators[c.operator];
    if (custom != null) return custom(actual, expected);
    switch (c.operator) {
      case 'equals':
      case 'eq':
      case '==':
        return _eq(actual, expected);
      case 'notEquals':
      case 'ne':
      case '!=':
        return !_eq(actual, expected);
      case 'greaterThan':
      case 'gt':
      case '>':
        return _cmp(actual, expected, (r) => r > 0);
      case 'greaterThanOrEqual':
      case 'gte':
      case '>=':
        return _cmp(actual, expected, (r) => r >= 0);
      case 'lessThan':
      case 'lt':
      case '<':
        return _cmp(actual, expected, (r) => r < 0);
      case 'lessThanOrEqual':
      case 'lte':
      case '<=':
        return _cmp(actual, expected, (r) => r <= 0);
      case 'contains':
        if (actual is Iterable) return actual.contains(expected);
        return actual?.toString().contains(expected.toString()) ?? false;
      case 'startsWith':
        return actual?.toString().startsWith(expected.toString()) ?? false;
      case 'endsWith':
        return actual?.toString().endsWith(expected.toString()) ?? false;
      case 'isEmpty':
        return actual == null ||
            (actual is String && actual.isEmpty) ||
            (actual is Iterable && actual.isEmpty) ||
            (actual is Map && actual.isEmpty);
      case 'isNotEmpty':
        return !_leaf(
          Condition.leaf(field: c.field!, operator: 'isEmpty'),
          data,
        );
      case 'in':
        return _in(actual, expected);
      case 'notIn':
        return !_in(actual, expected);
      case 'between':
        return expected is List &&
            expected.length == 2 &&
            _cmp(actual, expected[0], (r) => r >= 0) &&
            _cmp(actual, expected[1], (r) => r <= 0);
      case 'matches':
        final pattern = FieldValidator.tryPattern(expected);
        return actual != null &&
            pattern != null &&
            pattern.hasMatch(actual.toString());
      default:
        return false;
    }
  }

  static bool _in(Object? actual, Object? expected) =>
      expected is Iterable && expected.any((e) => _eq(actual, e));

  static bool _eq(Object? a, Object? b) {
    if (a is num && b is num) return a == b;
    if (a is num || b is num) {
      final na = num.tryParse(a.toString());
      final nb = num.tryParse(b.toString());
      if (na != null && nb != null) return na == nb;
    }
    return a == b;
  }

  static bool _cmp(Object? a, Object? b, bool Function(int) test) {
    final na = a is num ? a : num.tryParse(a?.toString() ?? '');
    final nb = b is num ? b : num.tryParse(b?.toString() ?? '');
    if (na != null && nb != null) return test(na.compareTo(nb));
    final da = DateTime.tryParse(a?.toString() ?? '');
    final db = DateTime.tryParse(b?.toString() ?? '');
    return da != null && db != null && test(da.compareTo(db));
  }
}

import '../expressions/form_expression.dart';

/// A conditional-logic rule evaluated against current form data.
///
/// Leaf rule:
/// ```json
/// {"field": "country", "operator": "equals", "value": "IN"}
/// ```
///
/// Composite rules:
/// ```json
/// {"and": [ ... ]}, {"or": [ ... ]}, {"not": { ... }}
/// ```
///
/// Supported operators: `equals`, `notEquals`, `greaterThan`,
/// `greaterThanOrEqual`, `lessThan`, `lessThanOrEqual`, `contains`,
/// `startsWith`, `endsWith`, `isEmpty`, `isNotEmpty`, `in`, `notIn`,
/// `between`, `matches`, plus any registered with
/// `ConditionEvaluator.registerOperator`.
///
/// A rule can also be a [FormExpression] string:
/// `"visibleWhen": "age >= 18 && country == 'IN'"`.
class Condition {
  /// Creates a leaf condition.
  const Condition.leaf({
    required this.field,
    required this.operator,
    this.value,
  }) : and = null,
       or = null,
       not = null,
       expression = null;

  /// Creates a condition from an expression.
  const Condition.expression(FormExpression this.expression)
    : and = null,
      or = null,
      not = null,
      field = null,
      operator = null,
      value = null;

  /// Creates an AND composite.
  const Condition.allOf(List<Condition> this.and)
    : or = null,
      not = null,
      field = null,
      operator = null,
      value = null,
      expression = null;

  /// Creates an OR composite.
  const Condition.anyOf(List<Condition> this.or)
    : and = null,
      not = null,
      field = null,
      operator = null,
      value = null,
      expression = null;

  /// Creates a NOT composite.
  const Condition.negate(Condition this.not)
    : and = null,
      or = null,
      field = null,
      operator = null,
      value = null,
      expression = null;

  /// Parses a condition tree from JSON.
  factory Condition.fromJson(Map<String, dynamic> json) {
    List<Condition> parseList(Object? raw) =>
        (raw as List? ?? const []).map(Condition.tryParse).nonNulls.toList();

    if (json.containsKey('and') || json.containsKey('all')) {
      return Condition.allOf(parseList(json['and'] ?? json['all']));
    }
    if (json.containsKey('or') || json.containsKey('any')) {
      return Condition.anyOf(parseList(json['or'] ?? json['any']));
    }
    if (json.containsKey('not')) {
      final inner = Condition.tryParse(json['not']);
      if (inner == null) {
        throw const FormatException('"not" needs a condition.');
      }
      return Condition.negate(inner);
    }
    return Condition.leaf(
      field: json['field']?.toString() ?? '',
      operator: json['operator']?.toString() ?? 'equals',
      value: json['value'],
    );
  }

  /// Parses a rule map or an expression string; null for anything else.
  static Condition? tryParse(Object? raw) => switch (raw) {
    final Map<dynamic, dynamic> m => Condition.fromJson(
      Map<String, dynamic>.from(m),
    ),
    final String s when s.trim().isNotEmpty => Condition.expression(
      FormExpression.parse(s),
    ),
    _ => null,
  };

  /// Expression form of the rule.
  final FormExpression? expression;

  /// AND children (composite).
  final List<Condition>? and;

  /// OR children (composite).
  final List<Condition>? or;

  /// Negated child (composite).
  final Condition? not;

  /// Field id referenced by a leaf rule.
  final String? field;

  /// Comparison operator of a leaf rule.
  final String? operator;

  /// Comparison operand of a leaf rule.
  final Object? value;
}

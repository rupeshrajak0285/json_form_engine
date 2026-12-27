import 'dart:math' as math;

import '../utils/json_utils.dart';

/// A function callable from a [FormExpression].
typedef ExpressionFunction = Object? Function(List<Object?> args);

typedef _Node = Object? Function(Map<String, dynamic> data);

/// A small, safe expression language for form logic. No code is executed:
/// expressions can only read form values and call registered functions.
///
/// ```text
/// price * qty * (1 - discount / 100)
/// age >= 18 && country == 'IN'
/// if(isEmpty(nick), name, nick)
/// ```
///
/// * Field values: `price`, nested `address.city`, or `{any-field id}`.
/// * Literals: numbers, `'text'`, `"text"`, `true`, `false`, `null`.
/// * Operators: `+ - * / %`, `== != > >= < <=`, `&& || !`, `a ? b : c`.
/// * Functions: `sum min max avg round floor ceil abs if isEmpty len upper
///   lower concat contains today`; add more with [registerFunction].
///
/// Arithmetic on a missing or non-numeric value gives `null`, so a computed
/// field stays empty until all of its inputs are filled in.
class FormExpression {
  FormExpression._(this.source, this._root, this.references);

  /// Parses [source]; throws a [FormatException] when it is malformed.
  factory FormExpression.parse(String source) {
    final parser = _Parser(source);
    final root = parser.parse();
    return FormExpression._(source, root, Set.unmodifiable(parser.references));
  }

  static final Map<String, ExpressionFunction> _functions = {};

  /// Makes [fn] callable as `name(...)`. Overrides a built-in of that name.
  static void registerFunction(String name, ExpressionFunction fn) =>
      _functions[name] = fn;

  /// The original expression text.
  final String source;

  /// Field ids this expression reads.
  final Set<String> references;

  final _Node _root;

  /// Evaluates against [data] (field id to value).
  Object? evaluate(Map<String, dynamic> data) => _root(data);

  /// Evaluates as a condition: `null`, `false`, `0` and `''` are false.
  bool evaluateBool(Map<String, dynamic> data) => _truthy(_root(data));

  @override
  String toString() => source;
}

bool _truthy(Object? v) =>
    v != null && v != false && v != 0 && v != '' && !(v is List && v.isEmpty);

bool _isBlank(Object? v) =>
    v == null ||
    (v is String && v.trim().isEmpty) ||
    (v is Iterable && v.isEmpty) ||
    (v is Map && v.isEmpty);

bool _looseEquals(Object? a, Object? b) {
  if (a is num || b is num) {
    final x = asJsonNum(a);
    final y = asJsonNum(b);
    if (x != null && y != null) return x == y;
  }
  return deepJsonEquals(a, b);
}

int? _compare(Object? a, Object? b) {
  final x = asJsonNum(a);
  final y = asJsonNum(b);
  if (x != null && y != null) return x.compareTo(y);
  // ISO dates and times sort correctly as text.
  if (a is String && b is String) return a.compareTo(b);
  return null;
}

Iterable<num> _numbers(List<Object?> args) sync* {
  for (final a in args) {
    if (a is List) {
      yield* _numbers(a);
    } else {
      final n = asJsonNum(a);
      if (n != null) yield n;
    }
  }
}

num? _rounded(List<Object?> args) {
  final n = asJsonNum(args.firstOrNull);
  if (n == null || !n.isFinite) return null;
  final digits = args.length > 1 ? asJsonNum(args[1])?.toInt() ?? 0 : 0;
  return digits <= 0
      ? n.round()
      : num.parse(n.toStringAsFixed(digits.clamp(0, 20)));
}

final Map<String, ExpressionFunction> _builtIns = {
  'sum': (a) => _numbers(a).fold<num>(0, (x, y) => x + y),
  'min': (a) => _numbers(a).isEmpty ? null : _numbers(a).reduce(math.min),
  'max': (a) => _numbers(a).isEmpty ? null : _numbers(a).reduce(math.max),
  'avg': (a) {
    final n = _numbers(a).toList();
    return n.isEmpty ? null : n.reduce((x, y) => x + y) / n.length;
  },
  'round': _rounded,
  'floor': (a) => asJsonNum(a.firstOrNull)?.floor(),
  'ceil': (a) => asJsonNum(a.firstOrNull)?.ceil(),
  'abs': (a) => asJsonNum(a.firstOrNull)?.abs(),
  'isEmpty': (a) => _isBlank(a.firstOrNull),
  'len': (a) => switch (a.firstOrNull) {
    null => 0,
    final Iterable<Object?> i => i.length,
    final Object o => o.toString().length,
  },
  'upper': (a) => a.firstOrNull?.toString().toUpperCase(),
  'lower': (a) => a.firstOrNull?.toString().toLowerCase(),
  'concat': (a) => a.map((e) => e?.toString() ?? '').join(),
  'contains': (a) {
    if (a.length < 2) return false;
    final box = a[0];
    if (box is Iterable) return box.any((e) => _looseEquals(e, a[1]));
    return box?.toString().contains(a[1].toString()) ?? false;
  },
  'today': (_) => DateTime.now().toIso8601String().substring(0, 10),
};

enum _Kind { number, string, name, symbol, end }

class _Token {
  const _Token(this.kind, this.text, this.offset);
  final _Kind kind;
  final String text;
  final int offset;
}

class _Parser {
  _Parser(this.source) : _tokens = _tokenize(source);

  final String source;
  final List<_Token> _tokens;
  final Set<String> references = {};
  int _pos = 0;

  static final _pattern = RegExp(
    r'''\s+|(\d+(?:\.\d+)?)|'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|\{([^{}]+)\}|([A-Za-z_][\w]*(?:\.[A-Za-z_][\w]*)*)|(&&|\|\||[=!<>]=|[-+*/%<>!?:(),])''',
  );

  static List<_Token> _tokenize(String source) {
    final out = <_Token>[];
    var i = 0;
    while (i < source.length) {
      final m = _pattern.matchAsPrefix(source, i);
      if (m == null) {
        throw FormatException('Unexpected character', source, i);
      }
      String unescape(String s) =>
          s.replaceAllMapped(RegExp(r'\\(.)'), (e) => e[1]!);
      if (m[1] != null) {
        out.add(_Token(_Kind.number, m[1]!, i));
      } else if (m[2] != null || m[3] != null) {
        out.add(_Token(_Kind.string, unescape(m[2] ?? m[3]!), i));
      } else if (m[4] != null) {
        // The braces mark a name that is never a keyword or function.
        out.add(_Token(_Kind.name, '{${m[4]!.trim()}', i));
      } else if (m[5] != null) {
        out.add(_Token(_Kind.name, m[5]!, i));
      } else if (m[6] != null) {
        out.add(_Token(_Kind.symbol, m[6]!, i));
      }
      i = m.end;
    }
    out.add(_Token(_Kind.end, '', source.length));
    return out;
  }

  _Token get _current => _tokens[_pos];

  bool _accept(String symbol) {
    if (_current.kind != _Kind.symbol || _current.text != symbol) return false;
    _pos++;
    return true;
  }

  Never _fail(String message) =>
      throw FormatException(message, source, _current.offset);

  void _expect(String symbol) {
    if (!_accept(symbol)) _fail('Expected "$symbol"');
  }

  _Node parse() {
    final node = _ternary();
    if (_current.kind != _Kind.end) _fail('Unexpected "${_current.text}"');
    return node;
  }

  _Node _ternary() {
    final test = _binary(0);
    if (!_accept('?')) return test;
    final yes = _ternary();
    _expect(':');
    final no = _ternary();
    return (d) => _truthy(test(d)) ? yes(d) : no(d);
  }

  static const _levels = [
    ['||'],
    ['&&'],
    ['==', '!='],
    ['>', '>=', '<', '<='],
    ['+', '-'],
    ['*', '/', '%'],
  ];

  _Node _binary(int level) {
    if (level == _levels.length) return _unary();
    var left = _binary(level + 1);
    while (_current.kind == _Kind.symbol &&
        _levels[level].contains(_current.text)) {
      final op = _tokens[_pos++].text;
      left = _apply(op, left, _binary(level + 1));
    }
    return left;
  }

  static _Node _apply(String op, _Node a, _Node b) {
    _Node arithmetic(num? Function(num, num) fn) => (d) {
      final x = asJsonNum(a(d));
      final y = asJsonNum(b(d));
      return x == null || y == null ? null : fn(x, y);
    };
    _Node ordered(bool Function(int) test) => (d) {
      final r = _compare(a(d), b(d));
      return r != null && test(r);
    };
    return switch (op) {
      '||' => (d) => _truthy(a(d)) || _truthy(b(d)),
      '&&' => (d) => _truthy(a(d)) && _truthy(b(d)),
      '==' => (d) => _looseEquals(a(d), b(d)),
      '!=' => (d) => !_looseEquals(a(d), b(d)),
      '>' => ordered((r) => r > 0),
      '>=' => ordered((r) => r >= 0),
      '<' => ordered((r) => r < 0),
      '<=' => ordered((r) => r <= 0),
      '-' => arithmetic((x, y) => x - y),
      '*' => arithmetic((x, y) => x * y),
      '/' => arithmetic((x, y) => y == 0 ? null : x / y),
      '%' => arithmetic((x, y) => y == 0 ? null : x % y),
      _ => (d) {
        final x = a(d);
        final y = b(d);
        final nx = asJsonNum(x);
        final ny = asJsonNum(y);
        if (nx != null && ny != null) return nx + ny;
        // Text on either side joins; otherwise an input is missing.
        final text = (x is String && nx == null) || (y is String && ny == null);
        return text ? '${x ?? ''}${y ?? ''}' : null;
      },
    };
  }

  _Node _unary() {
    if (_accept('!')) {
      final v = _unary();
      return (d) => !_truthy(v(d));
    }
    if (_accept('-')) {
      final v = _unary();
      return (d) {
        final n = asJsonNum(v(d));
        return n == null ? null : -n;
      };
    }
    return _primary();
  }

  _Node _primary() {
    final token = _current;
    switch (token.kind) {
      case _Kind.number:
        _pos++;
        final n = num.parse(token.text);
        return (_) => n;
      case _Kind.string:
        _pos++;
        return (_) => token.text;
      case _Kind.name:
        _pos++;
        return _name(token);
      case _Kind.symbol:
        if (_accept('(')) {
          final inner = _ternary();
          _expect(')');
          return inner;
        }
        _fail('Unexpected "${token.text}"');
      case _Kind.end:
        _fail('Unexpected end of expression');
    }
  }

  _Node _name(_Token token) {
    if (token.text.startsWith('{')) return _reference(token.text.substring(1));
    switch (token.text) {
      case 'true':
        return (_) => true;
      case 'false':
        return (_) => false;
      case 'null':
        return (_) => null;
    }
    if (!_accept('(')) return _reference(token.text);

    final args = <_Node>[];
    if (!_accept(')')) {
      do {
        args.add(_ternary());
      } while (_accept(','));
      _expect(')');
    }
    if (token.text == 'if') {
      if (args.length != 3) {
        throw FormatException('if() needs 3 arguments', source, token.offset);
      }
      return (d) => _truthy(args[0](d)) ? args[1](d) : args[2](d);
    }
    final fn = FormExpression._functions[token.text] ?? _builtIns[token.text];
    if (fn == null) {
      throw FormatException(
        'Unknown function "${token.text}"',
        source,
        token.offset,
      );
    }
    return (d) => fn([for (final a in args) a(d)]);
  }

  _Node _reference(String path) {
    references.add(path);
    final parts = path.split('.');
    if (parts.length > 1) references.add(parts.first);
    return (d) {
      if (d.containsKey(path)) return d[path];
      Object? value = d;
      for (final part in parts) {
        if (value is List) {
          // `items.price` on a repeater gives the list of every row's price.
          value = [for (final row in value) row is Map ? row[part] : null];
        } else if (value is Map) {
          value = value[part];
        } else {
          return null;
        }
      }
      return value;
    };
  }
}

/// Structural equality for JSON-like values (maps, lists and scalars).
bool deepJsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !deepJsonEquals(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!deepJsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

/// Reads a bool leniently: real bools, `1`/`0` and `"true"`/`"false"`.
bool? asJsonBool(Object? raw) => switch (raw) {
  final bool b => b,
  final num n => n != 0,
  final String s => switch (s.toLowerCase().trim()) {
    'true' || '1' || 'yes' => true,
    'false' || '0' || 'no' => false,
    _ => null,
  },
  _ => null,
};

/// Reads a number leniently: real numbers and numeric strings.
num? asJsonNum(Object? raw) => switch (raw) {
  final num n => n,
  final String s => num.tryParse(s.trim()),
  _ => null,
};

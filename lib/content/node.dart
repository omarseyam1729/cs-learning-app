/// A JSON object that knows where it came from.
///
/// Every read goes through here so that a mistake in a content pack is
/// reported as "file > field: what is wrong" and never as a Dart cast error.
library;

class ContentError implements Exception {
  ContentError(this.where, this.message);
  final String where;
  final String message;

  @override
  String toString() => '$where: $message';
}

/// Collects problems while a pack is parsed. Errors make a pack unusable,
/// warnings don't.
class Issues {
  final List<ContentError> errors = [];
  final List<ContentError> warnings = [];

  /// Runs [body]. On a [ContentError] records it and returns null.
  T? guard<T>(T Function() body) {
    try {
      return body();
    } on ContentError catch (e) {
      errors.add(e);
      return null;
    }
  }
}

class Node {
  Node(Object? json, this.path, this.issues) : _map = _asMap(json, path);

  final Map<String, Object?> _map;
  final String path;
  final Issues issues;
  final Set<String> _used = {};

  static Map<String, Object?> _asMap(Object? json, String path) {
    if (json is Map<String, Object?>) return json;
    throw ContentError(path, 'expected an object { }, found ${_kind(json)}');
  }

  static String _kind(Object? v) => switch (v) {
    null => 'nothing',
    String() => 'text',
    num() => 'a number',
    bool() => 'true/false',
    List() => 'a list',
    _ => 'an object',
  };

  String at(String key) => '$path > $key';
  Never fail(String key, String message) => throw ContentError(at(key), message);

  bool has(String key) => _map.containsKey(key);
  Iterable<String> get keys => _map.keys;

  Object? raw(String key) {
    _used.add(key);
    return _map[key];
  }

  T _typed<T>(String key, String wanted) {
    final v = raw(key);
    if (v is T) return v;
    fail(key, v == null ? 'is missing' : 'should be $wanted, found ${_kind(v)}');
  }

  String str(String key) => _typed<String>(key, 'text');
  String? strOr(String key) => raw(key) == null ? null : str(key);
  bool flag(String key, {bool or = false}) => raw(key) == null ? or : _typed<bool>(key, 'true or false');
  num number(String key) => _typed<num>(key, 'a number');
  num? numberOr(String key) => raw(key) == null ? null : number(key);

  int integer(String key, {int? or}) {
    if (or != null && raw(key) == null) return or;
    final v = number(key);
    if (v is int) return v;
    fail(key, 'should be a whole number, found $v');
  }

  /// Long text. A list of strings is joined with new lines, because JSON has
  /// no multi-line strings.
  String text(String key) {
    final v = raw(key);
    if (v is String) return v;
    if (v is List) return strings(key).join('\n');
    fail(key, v == null ? 'is missing' : 'should be text or a list of lines');
  }

  /// One short line under an animation. Three lines of a phone are kept free.
  String note(String key) {
    final v = strOr(key) ?? '';
    if (v.length > 135) {
      issues.warnings.add(ContentError(at(key), 'has ${v.length} letters. About 130 fit under an animation'));
    }
    return v;
  }

  String? textOr(String key) => raw(key) == null ? null : text(key);

  List<Object?> list(String key) => _typed<List<Object?>>(key, 'a list [ ]');

  List<String> strings(String key) {
    final out = <String>[];
    for (final (i, v) in list(key).indexed) {
      if (v is! String) {
        throw ContentError('${at(key)}[${i + 1}]', 'should be text, found ${_kind(v)}');
      }
      out.add(v);
    }
    return out;
  }

  List<String> stringsOr(String key) => raw(key) == null ? const [] : strings(key);

  Node child(String key) => Node(raw(key), at(key), issues);

  List<Node> children(String key) => [for (final (i, v) in list(key).indexed) Node(v, '${at(key)}[${i + 1}]', issues)];

  List<Node> childrenOr(String key) => raw(key) == null ? const [] : children(key);

  /// One of [allowed], or an error that lists them.
  String oneOf(String key, Set<String> allowed, {String? or}) {
    if (or != null && raw(key) == null) return or;
    final v = str(key);
    if (allowed.contains(v)) return v;
    fail(key, '"$v" is not one of: ${allowed.join(', ')}');
  }

  /// Call when everything has been read. Warns about fields nobody asked for,
  /// which are nearly always typing mistakes.
  void done() {
    for (final k in _map.keys) {
      if (!_used.contains(k) && !k.startsWith('_')) {
        issues.warnings.add(ContentError(at(k), 'unknown field, ignored'));
      }
    }
  }
}

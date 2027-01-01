import 'dart:typed_data';

import '../../content/node.dart';

/// What a row of bits means, depending on who is asking.
enum BitsMode { integer, add, float32, ipv4 }

class BitsModel {
  BitsModel(this.mode, this.bits, this.value, this.other, this.prefix, this.show);

  factory BitsModel.fromConfig(Node n) {
    final mode = BitsMode.values.byName(
      n.oneOf('mode', {for (final m in BitsMode.values) m.name}, or: BitsMode.integer.name),
    );
    final wide = mode == BitsMode.float32 || mode == BitsMode.ipv4;
    final bits = wide ? 32 : n.integer('bits', or: 8);
    if (!wide && bits != 4 && bits != 8 && bits != 16) n.fail('bits', 'should be 4, 8 or 16');
    final int value;
    if (mode == BitsMode.ipv4) {
      value = parseIp(n.str('address')) ?? n.fail('address', 'should look like "192.168.1.20"');
    } else if (mode == BitsMode.float32) {
      value = ofFloat(n.number('value').toDouble());
    } else {
      value = n.integer('value', or: 0) & ((1 << bits) - 1);
    }
    final prefix = n.integer('prefix', or: 24);
    if (prefix < 1 || prefix > 32) n.fail('prefix', 'should be from 1 to 32');
    const all = {'unsigned', 'signed', 'hex'};
    final show = n.raw('show') == null ? all : n.strings('show').toSet();
    for (final s in show) {
      if (!all.contains(s)) n.fail('show', '"$s" is not one of: ${all.join(', ')}');
    }
    return BitsModel(mode, bits, value, n.integer('other', or: 0) & ((1 << bits) - 1), prefix, show);
  }

  final BitsMode mode;
  final int bits, value, other, prefix;
  final Set<String> show;

  static int signed(int v, int bits) => v >> (bits - 1) & 1 == 1 ? v - (1 << bits) : v;

  // Floats -----------------------------------------------------------------------
  static int ofFloat(double v) => (ByteData(4)..setFloat32(0, v)).getUint32(0);
  static double toFloat(int v) => (ByteData(4)..setUint32(0, v)).getFloat32(0);

  /// How a 32-bit float is put together, in words.
  static String floatParts(int v) {
    final sign = v >> 31 & 1 == 1 ? '−' : '';
    final e = v >> 23 & 255, f = v & 0x7FFFFF;
    if (e == 255) return f == 0 ? 'all ones in the exponent: infinity' : 'all ones, and a fraction: not a number';
    if (e == 0 && f == 0) return 'all zeros: zero';
    final m = f / (1 << 23) + (e == 0 ? 0 : 1);
    return '$sign${_short(m)} × 2^${e == 0 ? -126 : e - 127}';
  }

  static String _short(double d) {
    final s = d.toStringAsFixed(7).replaceFirst(RegExp(r'0+$'), '');
    return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
  }

  static String floatText(int v) {
    final d = toFloat(v);
    if (d.isNaN) return 'NaN';
    if (d.isInfinite) return d < 0 ? '−∞' : '∞';
    if (d == 0) return v == 0 ? '0' : '−0';
    final a = d.abs();
    final s = a >= 1e-4 && a < 1e9 ? _short9(d) : d.toStringAsExponential(6);
    return s.replaceFirst('-', '−');
  }

  /// Nine digits tell any two floats apart.
  static String _short9(double d) {
    final s = d.toStringAsPrecision(9);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  // Addresses ----------------------------------------------------------------------
  static int? parseIp(String s) {
    final parts = s.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) return null;
    return parts.fold<int>(0, (v, p) => v << 8 | p!);
  }

  static String ip(int v) => [24, 16, 8, 0].map((s) => v >> s & 255).join('.');
  static int mask(int prefix) => prefix == 0 ? 0 : 0xFFFFFFFF << (32 - prefix) & 0xFFFFFFFF;
}

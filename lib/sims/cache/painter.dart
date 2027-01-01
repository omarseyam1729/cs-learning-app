import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class CachePainter extends CustomPainter {
  CachePainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final CacheModel model;
  final CacheState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _cell = 20.0, _set = 27.0;

  static double _topH(CacheModel m) => m.matrix == null ? 62 : m.matrix!.$1 * _cell + 8;

  static double heightFor(CacheModel m, double scale) => scale * (_topH(m) + 22 + m.sets * _set + 24);

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width;
    final now = to.step == 0 ? null : model.accesses[to.step - 1];
    model.matrix == null ? _address(pen, w, now) : _matrix(pen, w);

    var y = _topH(model) * scale;
    final labelW = 46 * scale, wayW = (w - labelW) / model.ways;
    if (model.ways == 1) pen.text('The cache', Offset(0, y + 9 * scale), size: 12, color: palette.muted);
    for (var i = 0; i < model.ways && model.ways > 1; i++) {
      pen.text(
        model.ways > 4 ? '$i' : 'way $i',
        Offset(labelW + i * wayW + 2, y + 9 * scale),
        size: 11,
        color: palette.muted,
      );
    }
    y += 20 * scale;
    final bits = model.addressBits - model.offsetBits - model.indexBits;
    for (var s = 0; s < model.sets; s++) {
      final here = now != null && model.setOf(now.address) == s;
      pen.text(
        'set $s',
        Offset(2, y + _set * scale / 2 - 2),
        size: 12.5,
        bold: here,
        color: here ? palette.ink : palette.muted,
      );
      for (var i = 0; i < model.ways; i++) {
        final r = Rect.fromLTWH(labelW + i * wayW, y, wayW - 5, (_set - 5) * scale);
        final line = to.sets[s][i];
        final hot = here && i == to.way;
        final tone = hot ? (to.hit! ? palette.good : palette.bad) : palette.tone(line == null ? 'grey' : 'blue');
        pen.box(r, fill: line == null ? palette.card : tone.soft, radius: 5);
        if (hot) pen.box(r, border: tone.text, stroke: 1 + 1.5 * k, radius: 5);
        if (line == null) {
          pen.text('empty', r.center, align: Alignment.center, size: 11, color: palette.muted, width: wayW - 10);
          continue;
        }
        final base = (line.tag << model.indexBits | s) << model.offsetBits;
        final range = '$base–${base + model.lineBytes - 1}';
        final wide = wayW > 120 * scale && bits > 0;
        pen.text(
          wide ? 'tag ${line.tag.toRadixString(2).padLeft(bits, '0')}   bytes $range' : range,
          r.center,
          align: Alignment.center,
          size: 12.5,
          bold: true,
          color: tone.text,
          width: wayW - 14,
        );
        if (line.dirty) pen.canvas.drawCircle(r.topRight + const Offset(-7, 7), 3.5, Paint()..color = palette.bad.text);
      }
      y += _set * scale;
    }
    y += 12 * scale;
    final total = to.hits + to.misses;
    var x = pen
        .text(
          '${to.hits} ${to.hits == 1 ? 'hit' : 'hits'}',
          Offset(0, y),
          size: 13.5,
          bold: true,
          color: palette.good.text,
        )
        .right;
    x = pen
        .text(
          '${to.misses} ${to.misses == 1 ? 'miss' : 'misses'}',
          Offset(x + 14, y),
          size: 13.5,
          bold: true,
          color: palette.bad.text,
        )
        .right;
    if (to.writebacks > 0) pen.text('${to.writebacks} written back', Offset(x + 14, y), size: 12, color: palette.muted);
    pen.text(
      '$total of ${model.accesses.length}',
      Offset(w, y),
      align: Alignment.centerRight,
      size: 12,
      color: palette.muted,
    );
  }

  void _address(Pen pen, double w, CacheAccess? now) {
    pen.text(
      now == null
          ? 'Next address: ${model.accesses.first.address}'
          : '${now.write ? 'Write to' : 'Read'} address ${now.address}',
      Offset(0, 9 * scale),
      size: 13,
      bold: true,
    );
    if (now == null) return;
    final n = model.addressBits;
    final cell = min(30 * scale, w / n);
    final text = now.address.toRadixString(2).padLeft(n, '0');
    final tags = n - model.offsetBits - model.indexBits;
    for (final (from, to, name, tone) in [
      (0, tags, 'tag', 'purple'),
      (tags, tags + model.indexBits, 'set', 'amber'),
      (tags + model.indexBits, n, 'byte', 'grey'),
    ]) {
      if (to <= from) continue;
      final r = Rect.fromLTRB(from * cell, 20 * scale, to * cell - 3, 40 * scale);
      pen.box(r, fill: palette.tone(tone).soft, radius: 4);
      for (var i = from; i < to; i++) {
        pen.text(
          text[i],
          Offset((i + .5) * cell - 1.5, r.center.dy),
          align: Alignment.center,
          size: 14,
          bold: true,
          mono: true,
          color: palette.tone(tone).text,
        );
      }
      pen.text(
        name,
        Offset(r.center.dx, 49 * scale),
        align: Alignment.center,
        size: 11.5,
        color: palette.tone(tone).text,
      );
    }
  }

  void _matrix(Pen pen, double w) {
    final (rows, cols, _) = model.matrix!;
    final cell = min(_cell * scale, w / cols), left = (w - cell * cols) / 2;
    for (var i = 0; i < model.accesses.length; i++) {
      final (r, c) = model.accesses[i].cell!;
      final box = Rect.fromLTWH(left + c * cell + 1, r * _cell * scale + 1, cell - 2, _cell * scale - 2);
      final seen = i < to.results.length;
      pen.box(
        box,
        fill: !seen ? palette.line : (to.results[i] ? palette.good : palette.bad).solid,
        border: i == to.step - 1 ? palette.ink : null,
        stroke: 2,
        radius: 3,
      );
    }
    assert(rows > 0);
  }

  @override
  bool shouldRepaint(CachePainter o) =>
      o.to != to || o.from != from || o.palette != palette || o.scale != scale || o.model != model;
}

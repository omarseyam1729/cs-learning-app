import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class CoherencePainter extends CustomPainter {
  CoherencePainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final CoherenceModel model;
  final CoState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _names = {'M': 'Modified', 'E': 'Exclusive', 'S': 'Shared', 'I': 'Invalid'};
  static const _tones = {'M': 'red', 'E': 'purple', 'S': 'green', 'I': 'grey'};

  static double heightFor(CoherenceModel m, double scale) => scale * (76 + m.line.length * 18 + 54 + 46 + 4);

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width, n = model.cores;
    final cell = w / n, boxW = min(cell - 14, 150 * scale);
    final boxH = (76 + model.line.length * 18) * scale;
    final cores = [for (var i = 0; i < n; i++) Rect.fromLTWH((i + .5) * cell - boxW / 2, 2, boxW, boxH)];
    final bus = boxH + 27 * scale;
    final mem = Rect.fromLTWH(w * .18, boxH + 54 * scale, w * .64, 42 * scale);

    final wire = Paint()
      ..color = palette.muted.withValues(alpha: .5)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(cores.first.center.dx, bus), Offset(cores.last.center.dx, bus), wire);
    for (final r in cores) {
      canvas.drawLine(r.bottomCenter, Offset(r.center.dx, bus), wire);
    }
    canvas.drawLine(Offset(w / 2, bus), mem.topCenter, wire);

    for (final (i, r) in cores.indexed) {
      final s = to.letters[i], changed = from.letters[i] != s;
      final tone = palette.tone(_tones[s]);
      pen.box(r, fill: tone.soft, radius: 9);
      if (to.actor == i) pen.box(r, border: tone.text, stroke: 2.5, radius: 9);
      pen.text('Core $i', r.topCenter + Offset(0, 12 * scale), align: Alignment.center, size: 13, bold: true);
      pen.token(
        r.topCenter + Offset(0, 36 * scale),
        s,
        tone.solid,
        r: (changed ? 11 + 4 * (1 - k) : 11) * scale,
        size: 13,
      );
      pen.text(
        _names[s]!,
        r.topCenter + Offset(0, 58 * scale),
        align: Alignment.center,
        size: 12.5,
        bold: true,
        color: tone.text,
      );
      for (final (j, v) in model.line.indexed) {
        final y = r.top + (76 + j * 18) * scale;
        pen.text(
          s == 'I' ? '$v = ?' : '$v = ${to.copies[i][v]}',
          Offset(r.center.dx, y),
          align: Alignment.center,
          size: 13,
          mono: true,
          color: s == 'I' ? palette.muted : palette.ink,
        );
      }
    }
    pen.box(mem, fill: palette.card, border: palette.line, radius: 8);
    pen.text('Memory', mem.topCenter + Offset(0, 12 * scale), align: Alignment.center, size: 12, color: palette.muted);
    pen.text(
      model.line.map((v) => '$v = ${to.memory[v]}').join('   '),
      mem.topCenter + Offset(0, 29 * scale),
      align: Alignment.center,
      size: 13,
      mono: true,
      width: mem.width - 10,
    );
    pen.text(
      '${to.messages} on the bus',
      Offset(w, mem.bottom - 8 * scale),
      align: Alignment.centerRight,
      size: 11,
      color: palette.muted,
      width: w * .17,
    );

    if (to.messages == from.messages) return;
    for (final (a, b, label) in to.bus) {
      // Along the wires: down to the bus, across, and up or down again.
      final p = a < 0 ? mem.topCenter : cores[a].bottomCenter, q = b < 0 ? mem.topCenter : cores[b].bottomCenter;
      final points = [p, Offset(p.dx, bus), Offset(q.dx, bus), q];
      final lengths = [for (var i = 1; i < 4; i++) (points[i] - points[i - 1]).distance];
      var left = lengths.reduce((a, b) => a + b) * k;
      var at = q;
      for (var i = 0; i < 3; i++) {
        if (left <= lengths[i] && lengths[i] > 0) {
          at = Offset.lerp(points[i], points[i + 1], left / lengths[i])!;
          break;
        }
        left -= lengths[i];
      }
      final tone = palette.tone(label == 'data' ? 'blue' : 'red');
      final r = Rect.fromCenter(center: at, width: 52 * scale, height: 19 * scale);
      pen.box(r, fill: tone.solid, radius: 9);
      pen.text(
        label,
        r.center,
        align: Alignment.center,
        size: 11.5,
        bold: true,
        color: Colors.white,
        width: r.width - 6,
      );
    }
  }

  @override
  bool shouldRepaint(CoherencePainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

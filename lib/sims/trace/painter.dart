import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class TracePainter extends CustomPainter {
  TracePainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final TraceModel model;
  final TraceState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _code = 17.5, _row = 20.0, _head = 18.0, _cell = 25.0;

  static double _stackH(TraceState s) => s.frames.fold(0.0, (h, f) => h + _head + f.vars.length * _row + 8);
  static double _heapH(TraceState s) => s.heap.length * _cell;
  static bool _hasHeap(TraceModel m) => m.states.any((s) => s.heap.isNotEmpty);
  static bool _hasFrames(TraceModel m) => m.states.any((s) => s.frames.isNotEmpty);
  static int _outLines(TraceModel m) =>
      m.states.last.out.isEmpty ? 0 : min(2, '\n'.allMatches(m.states.last.out.trimRight()).length + 1);

  static double heightFor(TraceModel m, double scale) {
    final body = m.states.map((s) => max(_stackH(s), _heapH(s))).reduce(max);
    return scale *
        (m.code.length * _code + 12 + (body > 0 ? 24 + body : 0) + (_outLines(m) > 0 ? 10 + _outLines(m) * 16 : 0) + 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width;
    final codeH = (model.code.length * _code + 12) * scale;
    pen.box(Rect.fromLTWH(0, 0, w, codeH), fill: palette.card, border: palette.line, radius: 8, stroke: 1);
    if (to.line > 0) {
      final a = from.line == 0 ? to.line : from.line;
      final y = (6 + (a + (to.line - a) * k - 1) * _code) * scale;
      pen.box(Rect.fromLTWH(3, y, w - 6, _code * scale), fill: palette.tone('amber').soft, radius: 4);
      pen.box(Rect.fromLTWH(3, y, 3.5, _code * scale), fill: palette.tone('amber').solid, radius: 2);
    }
    // One size for the whole listing, set by its longest line.
    final longest = model.code.reduce((a, b) => a.length > b.length ? a : b);
    final codeSize = pen.fit(longest, w - 22, size: 13, mono: true);
    for (final (i, s) in model.code.indexed) {
      final comment = s.trimLeft().startsWith('//') || s.trimLeft().startsWith(';');
      pen.text(
        s,
        Offset(12, (6 + (i + .5) * _code) * scale),
        size: codeSize,
        mono: true,
        color: comment ? palette.muted : palette.ink,
      );
    }

    final hasHeap = _hasHeap(model), hasFrames = _hasFrames(model);
    final top = codeH + 24 * scale;
    final leftW = !hasHeap ? w : w * .5, rightX = hasFrames ? w * .6 : 0.0;
    if (hasFrames) pen.text(model.left, Offset(2, codeH + 13 * scale), size: 12, color: palette.muted);
    if (hasHeap) pen.text(model.right, Offset(rightX + 2, codeH + 13 * scale), size: 12, color: palette.muted);

    // Things that pointers can lead to.
    final spots = <String, Rect>{};
    final arrows = <(Offset, String)>[];
    var y = top;
    for (final (i, c) in to.heap.indexed) {
      final r = Rect.fromLTRB(rightX, top + i * _cell * scale, w, top + ((i + 1) * _cell - 5) * scale);
      spots[c.id] = r;
      final old = from.heap.where((o) => o.id == c.id).firstOrNull;
      final tone = palette.tone(c.freed ? 'red' : 'green');
      pen.box(r, fill: tone.soft, radius: 5);
      if (old?.text != c.text || old?.freed != c.freed) {
        pen.box(r, border: tone.text.withValues(alpha: 1 - k * .5), stroke: 2, radius: 5);
      }
      pen.text(c.text, r.centerLeft + const Offset(8, 0), size: 13, mono: true, width: r.width - 14);
      if (c.freed) {
        canvas.drawLine(
          r.centerLeft + const Offset(5, 0),
          r.centerRight - const Offset(5, 0),
          Paint()
            ..color = tone.text
            ..strokeWidth = 1.6,
        );
      }
    }
    for (final (i, f) in to.frames.indexed) {
      final h = (_head + f.vars.length * _row + 3) * scale;
      final r = Rect.fromLTWH(0, y, leftW, h);
      final current = i == to.frames.length - 1;
      final tone = palette.tone(current ? 'blue' : 'grey');
      pen.box(r, fill: tone.soft, radius: 6);
      pen.text(
        f.name,
        Offset(8, y + 10 * scale),
        size: 12,
        bold: true,
        color: tone.text,
        mono: true,
        width: leftW - 14,
      );
      for (final (j, v) in f.vars.indexed) {
        final cy = y + (_head + (j + .5) * _row) * scale;
        final row = Rect.fromLTRB(5, cy - 9 * scale, leftW - 5, cy + 9 * scale);
        spots[v.name] = row;
        spots['${f.name}.${v.name}'] = row;
        final old = i < from.frames.length ? from.frames[i].vars.where((o) => o.name == v.name).firstOrNull : null;
        pen.box(row, fill: palette.page, radius: 4);
        if (old?.value != v.value) {
          pen.box(row, fill: palette.tone('amber').solid.withValues(alpha: .35 * (1 - k)), radius: 4);
        }
        final name = pen.text(v.name, Offset(11, cy), size: 13, mono: true, color: palette.muted, width: leftW * .5);
        final end = Offset(leftW - 12, cy);
        if (v.target == null) {
          pen.text(
            v.value,
            end,
            align: Alignment.centerRight,
            size: 13,
            mono: true,
            bold: true,
            width: end.dx - name.right - 8,
          );
        } else {
          arrows.add((end - const Offset(2, 0), v.target!));
        }
      }
      y += h + 5 * scale;
    }
    for (final (a, target) in arrows) {
      final r = spots[target];
      final dead = r == null || to.heap.any((c) => c.id == target && c.freed);
      final color = dead ? palette.bad.text : palette.tone('blue').text;
      final paint = Paint()
        ..color = color
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke;
      if (r == null) {
        pen.text('dangling', a + const Offset(2, 0), align: Alignment.centerRight, size: 12, color: color, bold: true);
        continue;
      }
      canvas.drawCircle(a, 3.5, Paint()..color = color);
      final inStack = r.left < rightX || !hasHeap;
      final b = inStack ? r.centerRight + const Offset(2, 0) : r.centerLeft - const Offset(3, 0);
      final path = Path()..moveTo(a.dx, a.dy);
      if (inStack) {
        final bulge = min(leftW + 26 * scale, w - 3);
        path.cubicTo(bulge, a.dy, bulge, b.dy, b.dx + 4, b.dy);
      } else {
        path.cubicTo(a.dx + 26, a.dy, b.dx - 26, b.dy, b.dx - 4, b.dy);
      }
      canvas.drawPath(path, paint);
      pen.arrow(b + Offset(inStack ? 6 : -6, 0), b, color: color, width: 1.8);
    }

    final outLines = _outLines(model);
    if (outLines == 0) return;
    final box = Rect.fromLTRB(0, size.height - (8 + outLines * 16) * scale, w, size.height);
    pen.box(box, fill: palette.outputBg, radius: 6);
    final printed = to.out.trimRight().split('\n');
    for (final (i, s) in printed.skip(max(0, printed.length - outLines)).indexed) {
      pen.text(
        s,
        Offset(10, box.top + (4 + (i + .5) * 16) * scale),
        size: 12.5,
        mono: true,
        color: palette.outputInk,
        width: w - 20,
      );
    }
  }

  @override
  bool shouldRepaint(TracePainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

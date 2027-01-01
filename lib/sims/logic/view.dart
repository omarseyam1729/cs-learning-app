import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

/// A circuit with switches. Wires carrying a 1 light up.
class LogicView extends StatefulWidget {
  const LogicView(this.model, {super.key});
  final LogicModel model;

  @override
  State<LogicView> createState() => _LogicViewState();
}

class _LogicViewState extends State<LogicView> {
  late var v = widget.model.initial;
  LogicModel get m => widget.model;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final scale = Pen.scaleOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Circuit. ${[for (final o in m.outputs.entries) '${o.key} is ${v[o.value]! ? 1 : 0}'].join(', ')}',
          child: SizedBox(
            height: LogicPainter.heightFor(m, scale),
            child: CustomPaint(painter: LogicPainter(m, v, p, scale)),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final i in m.inputs)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: v[i]! ? p.tone('green').solid : p.tone('grey').soft,
                  foregroundColor: v[i]! ? Colors.white : p.ink,
                ),
                onPressed: () => setState(() => v = m.toggle(v, i)),
                child: Text('$i = ${v[i]! ? 1 : 0}'),
              ),
          ],
        ),
        if (m.table) ...[const SizedBox(height: 10), _table(context)],
      ],
    );
  }

  Widget _table(BuildContext context) {
    final p = Palette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium!;
    final names = [...m.inputs, ...m.outputs.keys];
    Widget cell(String s, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(
        s,
        textAlign: TextAlign.center,
        style: style.copyWith(fontWeight: bold ? FontWeight.w700 : null, fontFamily: bold ? null : monoFont),
      ),
    );
    return Table(
      children: [
        TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.ink)),
          ),
          children: [for (final n in names) cell(n, bold: true)],
        ),
        for (var row = 0; row < 1 << m.inputs.length; row++)
          () {
            final bits = {for (final (i, n) in m.inputs.indexed) n: row >> (m.inputs.length - 1 - i) & 1 == 1};
            final now = m.inputs.every((i) => bits[i] == v[i]);
            final s = m.settle({...bits, for (final g in m.gates) g.id: false});
            return TableRow(
              decoration: BoxDecoration(color: now ? p.tone('green').soft : null),
              children: [
                for (final i in m.inputs) cell(bits[i]! ? '1' : '0'),
                for (final o in m.outputs.values) cell(s[o]! ? '1' : '0'),
              ],
            );
          }(),
      ],
    );
  }
}

class LogicPainter extends CustomPainter {
  LogicPainter(this.model, this.values, this.palette, this.scale);

  final LogicModel model;
  final Map<String, bool> values;
  final Palette palette;
  final double scale;

  static const _row = 46.0;

  static int _rows(LogicModel m) {
    final count = <int, int>{0: m.inputs.length};
    for (final g in m.gates) {
      count.update(m.depth[g.id]!, (n) => n + 1, ifAbsent: () => 1);
    }
    final placed = m.gates.map((g) => g.at == null ? 0 : g.at!.$2.ceil() + 1);
    return [...count.values, ...placed, m.outputs.length].reduce(max);
  }

  static double heightFor(LogicModel m, double scale) => max(_rows(m) * _row + 8, 74) * scale;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final wide = model.gates.map((g) => g.at?.$1 ?? model.depth[g.id]!.toDouble()).reduce(max);
    final cols = wide.ceil() + 2;
    final rowH = size.height / _rows(model);
    final cell = size.width / cols;
    final at = <String, Offset>{};
    final columns = <int, List<String>>{0: model.inputs};
    for (final g in model.gates) {
      columns.putIfAbsent(model.depth[g.id]!, () => []).add(g.id);
    }
    for (final e in columns.entries) {
      for (final (i, id) in e.value.indexed) {
        at[id] = Offset((e.key + .5) * cell, size.height * (i + .5) / e.value.length);
      }
    }
    for (final g in model.gates) {
      if (g.at case (final x, final y)) at[g.id] = Offset((x + .5) * cell, (y + .5) * rowH);
    }
    final gateW = min(cell * .68, 58 * scale), gateH = 32 * scale, pin = 13 * scale;
    bool isInput(String id) => model.inputs.contains(id);
    Color tint(bool on) => on ? palette.tone('green').text : palette.muted.withValues(alpha: .5);
    void wire(Offset a, Offset b, bool on, {double lane = .5, bool back = false}) {
      final paint = Paint()
        ..color = tint(on)
        ..strokeWidth = on ? 3 : 1.8
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(a.dx, a.dy);
      if (back) {
        // Feedback crosses over between the two rows.
        final down = b.dy > a.dy;
        final y = (a.dy + b.dy) / 2 + (down ? -5 : 5) * scale;
        path
          ..lineTo(a.dx + 9, a.dy)
          ..lineTo(a.dx + 9, y)
          ..lineTo(b.dx - 11, y)
          ..lineTo(b.dx - 11, b.dy)
          ..lineTo(b.dx, b.dy);
      } else {
        final x = a.dx + (b.dx - a.dx) * lane;
        path
          ..lineTo(x, a.dy)
          ..lineTo(x, b.dy)
          ..lineTo(b.dx, b.dy);
      }
      canvas.drawPath(path, paint);
    }

    // Wires from different sources get lanes of their own.
    for (final g in model.gates) {
      for (final (i, src) in g.inputs.indexed) {
        final n = g.inputs.length;
        final to = at[g.id]! + Offset(-gateW / 2, (i - (n - 1) / 2) * gateH * .6);
        final from = at[src]! + Offset(isInput(src) ? pin : gateW / 2, 0);
        final peers = columns[model.depth[src]!]!;
        final lane = (peers.indexOf(src) + 1) / (peers.length + 1);
        final span = model.depth[g.id]! - model.depth[src]!;
        wire(
          from,
          to,
          values[src]!,
          lane: span <= 1 ? lane : 1 - (1 - lane) / span,
          back: at[src]!.dx >= at[g.id]!.dx - 1,
        );
      }
    }
    final outX = size.width - pin - 2;
    for (final (i, e) in model.outputs.entries.indexed) {
      final n = model.outputs.length;
      final src = at[e.value]!;
      // Straight out, unless two outputs would meet.
      final level = model.outputs.values.map((s) => at[s]!.dy).toSet().length == n;
      final y = level ? src.dy : size.height * (i + .5) / n;
      final on = values[e.value]!;
      wire(src + Offset(isInput(e.value) ? pin : gateW / 2, 0), Offset(outX - pin, y), on, lane: .5);
      pen.token(
        Offset(outX, y),
        on ? '1' : '0',
        on ? palette.tone('green').solid : palette.tone('grey').solid,
        r: pin,
        size: 13,
      );
      pen.text(
        e.key,
        Offset(outX - pin - 5, y - 9 * scale),
        align: Alignment.centerRight,
        size: 12,
        bold: true,
        width: cell,
      );
    }
    for (final i in model.inputs) {
      final on = values[i]!;
      pen.token(
        at[i]!,
        i,
        on ? palette.tone('green').solid : palette.tone('grey').solid,
        r: pin,
        size: i.length > 2 ? 9 : 12,
      );
    }
    for (final g in model.gates) {
      final on = values[g.id]!;
      final r = Rect.fromCenter(center: at[g.id]!, width: gateW, height: gateH);
      pen.box(r, fill: palette.page, radius: 7);
      pen.box(r, fill: palette.tone(on ? 'green' : 'grey').soft, border: tint(on), stroke: on ? 2.4 : 1.4, radius: 7);
      pen.text(
        g.op == 'dff' ? 'D flip-flop' : g.op.toUpperCase(),
        r.center,
        align: Alignment.center,
        size: 12,
        bold: true,
        color: palette.tone(on ? 'green' : 'grey').text,
        width: gateW - 6,
      );
    }
  }

  @override
  bool shouldRepaint(LogicPainter o) => o.values != values || o.palette != palette || o.scale != scale;
}

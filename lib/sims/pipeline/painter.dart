import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class PipelinePainter extends CustomPainter {
  PipelinePainter(this.model, this.from, this.to, this.t, this.palette, this.scale, this.columns) : super(repaint: t);

  final PipelineModel model;
  final int from, to, columns;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _row = 32.0;
  static const _tones = {'IF': 'blue', 'ID': 'purple', 'EX': 'red', 'MEM': 'amber', 'WB': 'green'};

  static double heightFor(PipelineModel m, double scale) => scale * (20 + m.program.length * _row);

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width;
    final labelW = w * .3;
    final cell = (w - labelW) / columns;
    final longest = model.program.map((i) => i.code).reduce((a, b) => a.length > b.length ? a : b);
    final codeSize = pen.fit(longest, labelW - 6, size: 12.5, mono: true);
    for (var c = 1; c <= columns; c++) {
      pen.text(
        '$c',
        Offset(labelW + (c - .5) * cell, 8 * scale),
        align: Alignment.center,
        size: 11,
        bold: c == to,
        color: c == to ? palette.ink : palette.muted,
      );
    }
    if (to > 0) {
      final x = labelW + (from + (to - from) * k - 1) * cell;
      pen.box(
        Rect.fromLTWH(x, 16 * scale, cell, model.program.length * _row * scale),
        fill: palette.line.withValues(alpha: .7),
        radius: 4,
      );
    }
    for (final (i, ins) in model.program.indexed) {
      final y = (20 + (i + .5) * _row) * scale - 2 * scale;
      final r = model.rows[i];
      final gone = ins.squashed && to > r.thrownAfter!;
      final code = pen.text(
        ins.code,
        Offset(0, y),
        size: codeSize,
        mono: true,
        color: gone ? palette.muted : palette.ink,
      );
      if (gone) {
        canvas.drawLine(
          code.centerLeft,
          code.centerRight,
          Paint()
            ..color = palette.bad.text
            ..strokeWidth = 1.5,
        );
      }
      for (var c = 1; c <= to; c++) {
        final s = r.at(c);
        if (s == null) continue;
        final fresh = c == to && from < to;
        final box = Rect.fromCenter(
          center: Offset(labelW + (c - .5) * cell, y),
          width: (cell - 2) * (fresh ? .6 + .4 * k : 1),
          height: 25 * scale * (fresh ? .6 + .4 * k : 1),
        );
        if (s == 'wait') {
          pen.box(box, border: palette.muted, radius: 4, stroke: 1);
          pen.text('–', box.center, align: Alignment.center, size: 12, color: palette.muted);
          continue;
        }
        pen.box(box, fill: palette.tone(ins.squashed ? 'grey' : _tones[s]).solid, radius: 4);
        pen.text(
          s == 'MEM' && cell < 30 * scale ? 'M' : s,
          box.center,
          align: Alignment.center,
          size: 10.5,
          bold: true,
          color: Colors.white,
          width: cell - 4,
        );
      }
      if (gone) {
        pen.cross(Offset(labelW + (r.thrownAfter! + .5) * cell, y), r: 5);
      }
    }
  }

  @override
  bool shouldRepaint(PipelinePainter o) =>
      o.to != to || o.from != from || o.palette != palette || o.scale != scale || o.model != model;
}

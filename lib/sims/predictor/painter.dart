import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class PredictorPainter extends CustomPainter {
  PredictorPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final PredictorModel model;
  final PredictorState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static double heightFor(double scale) => 196 * scale;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width, n = model.states;
    final cell = w / n;
    final names = n == 2 ? ['not taken', 'taken'] : ['surely not', 'probably not', 'probably', 'surely'];
    pen.text('What the predictor believes', Offset(0, 9 * scale), size: 12, color: palette.muted);
    final y = 22 * scale, h = 44 * scale;
    for (var i = 0; i < n; i++) {
      final yes = model.guess(i);
      final tone = palette.tone(yes ? 'green' : 'amber');
      final r = Rect.fromLTWH(i * cell + 3, y, cell - 6, h);
      pen.box(r, fill: tone.soft, radius: 8);
      pen.text(
        n == 2 ? '$i' : i.toRadixString(2).padLeft(2, '0'),
        r.topCenter + Offset(0, 14 * scale),
        align: Alignment.center,
        size: 14,
        mono: true,
        bold: true,
        color: tone.text,
      );
      pen.text(
        names[i],
        r.topCenter + Offset(0, 31 * scale),
        align: Alignment.center,
        size: 11.5,
        color: tone.text,
        width: cell - 12,
      );
    }
    final x = (from.counter + (to.counter - from.counter) * k) * cell + 3;
    pen.box(Rect.fromLTWH(x, y, cell - 6, h), border: palette.ink, stroke: 2.8, radius: 8);
    pen.text(
      'next guess: ${model.guess(to.counter) ? 'taken' : 'not taken'}',
      Offset(w / 2, y + h + 16 * scale),
      align: Alignment.center,
      size: 14,
      bold: true,
    );

    final p = model.pattern.length;
    final c = min((w - 62 * scale) / p, 30 * scale);
    final left = 62 * scale, top = y + h + 36 * scale;
    pen.text('it did', Offset(0, top + 12 * scale), size: 12, color: palette.muted);
    pen.text('guessed', Offset(0, top + 39 * scale), size: 12, color: palette.muted);
    for (var i = 0; i < p; i++) {
      final seen = i < to.guesses.length;
      final r = Rect.fromLTWH(left + i * c + 1, top, c - 2, 24 * scale);
      pen.box(r, fill: palette.tone('grey').soft, radius: 4);
      if (!seen) continue;
      pen.text(model.pattern[i], r.center, align: Alignment.center, size: 12.5, bold: true, width: c - 3);
      final ok = to.guesses[i] == model.taken(i);
      final g = r.shift(Offset(0, 27 * scale));
      pen.box(g, fill: (ok ? palette.good : palette.bad).solid, radius: 4);
      pen.text(
        to.guesses[i] ? 'T' : 'N',
        g.center,
        align: Alignment.center,
        size: 12.5,
        bold: true,
        color: Colors.white,
        width: c - 3,
      );
    }
    if (to.guesses.isNotEmpty) {
      pen.text(
        '${model.right(to)} of ${to.guesses.length} right',
        Offset(left, top + 68 * scale),
        size: 14,
        bold: true,
      );
    }
  }

  @override
  bool shouldRepaint(PredictorPainter o) =>
      o.to != to || o.from != from || o.palette != palette || o.scale != scale || o.model != model;
}

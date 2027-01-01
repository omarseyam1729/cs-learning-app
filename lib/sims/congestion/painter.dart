import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class CongestionPainter extends CustomPainter {
  CongestionPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final CongestionModel model;
  final CwndState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static double heightFor(double scale) => 220 * scale;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final left = 26 * scale, top = 24 * scale, bottom = size.height - 20 * scale, right = size.width - 8;
    final h = to.history;
    final high = max(max(h.reduce(max), model.capacity ?? 0) * 1.15, 12.0);
    final rounds = max(h.length + 1, 14);
    Offset at(num round, num v) => Offset(left + (right - left) * round / rounds, bottom - (bottom - top) * v / high);

    pen.text('Packets on the way at once', Offset(0, 8 * scale), size: 12, color: palette.muted);
    pen.text(
      'window ${to.cwnd}',
      Offset(size.width, 8 * scale),
      align: Alignment.centerRight,
      size: 13,
      bold: true,
      color: palette.tone('blue').text,
    );
    final step = high > 60 ? 20 : (high > 30 ? 10 : 5);
    for (var v = 0; v <= high; v += step) {
      final y = at(0, v).dy;
      canvas.drawLine(Offset(left, y), Offset(right, y), Paint()..color = palette.line);
      pen.text('$v', Offset(left - 5, y), align: Alignment.centerRight, size: 10.5, color: palette.muted);
    }
    pen.text(
      'round trips',
      Offset(right, size.height - 7 * scale),
      align: Alignment.centerRight,
      size: 11,
      color: palette.muted,
    );

    void level(num v, String label, Tone tone, {required bool above}) {
      final y = at(0, v).dy;
      for (var x = left; x < right; x += 9) {
        canvas.drawLine(
          Offset(x, y),
          Offset(min(x + 5, right), y),
          Paint()
            ..color = tone.text
            ..strokeWidth = 1.5,
        );
      }
      pen.text(
        label,
        // Where the curve rarely is: early on near the top, later on below the threshold.
        above ? Offset(left + 4, y - 8 * scale) : Offset(right, y + 9 * scale),
        align: above ? Alignment.centerLeft : Alignment.centerRight,
        size: 11,
        color: tone.text,
        bold: true,
      );
    }

    if (model.capacity != null) level(model.capacity!, 'what the network can carry', palette.bad, above: true);
    level(to.ssthresh, 'threshold', palette.tone('amber'), above: false);

    final line = Paint()
      ..color = palette.tone('blue').text
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final moving = h.length > from.history.length;
    for (var i = 1; i < h.length; i++) {
      final a = at(i - 1, h[i - 1]), b = at(i, h[i]);
      canvas.drawLine(a, i == h.length - 1 && moving ? Offset.lerp(a, b, k)! : b, line);
    }
    for (final (i, v) in h.indexed) {
      if (i == h.length - 1 && moving && k < 1) continue;
      final dropped = i > 0 && v < h[i - 1];
      canvas.drawCircle(at(i, v), 3.4, Paint()..color = dropped ? palette.bad.text : palette.tone('blue').text);
    }
  }

  @override
  bool shouldRepaint(CongestionPainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

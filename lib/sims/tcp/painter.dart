import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class TcpPainter extends CustomPainter {
  TcpPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final TcpModel model;
  final TcpState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static double heightFor(double scale) => 232 * scale;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = t.value;
    final w = size.width, n = model.packets;
    final cell = min(w / n, 40 * scale);
    final left = (w - cell * n) / 2;
    double x(num i) => left + (i - .5) * cell;
    final boxH = 26 * scale;
    final topY = 40 * scale, lowY = 188 * scale;
    final blue = palette.tone('blue'), green = palette.tone('green');

    pen.text('Sender', Offset(0, 9 * scale), size: 13, bold: true);
    pen.text('tick ${to.tick}', Offset(w, 9 * scale), align: Alignment.centerRight, size: 12, color: palette.muted);

    // The window slides over the sender's packets.
    double edge(TcpState s) => min(s.base, n + 1).toDouble();
    double span(TcpState s) => min(s.window, s.rwnd).toDouble();
    final a = edge(from) + (edge(to) - edge(from)) * k;
    final b = min(a + span(from) + (span(to) - span(from)) * k, n + 1.0);
    if (b > a) {
      pen.box(
        Rect.fromLTRB(x(a - .5) - 1, topY - boxH / 2 - 5 * scale, x(b - .5) + 1, topY + boxH / 2 + 5 * scale),
        fill: blue.soft,
        border: blue.text,
        stroke: 2,
        radius: 8,
      );
    }
    void square(double cx, double cy, String s, Color fill, Color ink, {double a = 1}) {
      final r = Rect.fromCenter(center: Offset(cx, cy), width: cell - 6, height: boxH);
      pen.box(r, fill: fill.withValues(alpha: a), radius: 5);
      pen.text(s, r.center, align: Alignment.center, size: 12.5, bold: true, color: ink, width: cell - 8);
    }

    for (var i = 1; i <= n; i++) {
      final done = i < to.base, sent = i < to.next;
      square(
        x(i),
        topY,
        '$i',
        done ? green.solid : (sent ? blue.solid : palette.line),
        done || sent ? Colors.white : palette.muted,
      );
      final have = to.got.contains(i);
      final taken = model.buffer != null && i <= to.read;
      square(x(i), lowY, have ? '$i' : '', have ? green.solid : palette.line, Colors.white, a: taken ? .35 : 1);
    }
    pen.text('Receiver', Offset(0, lowY + 29 * scale), size: 13, bold: true);
    final info = model.buffer == null
        ? (to.resent == 0 ? '' : '${to.resent} sent twice')
        : 'room for ${max(0, model.buffer! - (to.got.length - to.read))} of ${model.buffer}';
    pen.text(info, Offset(w, lowY + 29 * scale), align: Alignment.centerRight, size: 12, color: palette.muted);

    final y1 = topY + boxH / 2 + 12 * scale, y2 = lowY - boxH / 2 - 9 * scale;
    final now = from.tick == to.tick ? to.tick.toDouble() : from.tick + k;
    for (final f in {...from.data, ...to.data}) {
      final part = (now - f.sent) / model.delay;
      if (part < 0 || part >= 1) continue;
      final y = y1 + (y2 - y1) * part;
      if (f.lost && part >= .44) {
        pen.cross(Offset(x(f.n), y1 + (y2 - y1) * .47));
        continue;
      }
      final r = Rect.fromCenter(center: Offset(x(f.n), y), width: cell - 10, height: 19 * scale);
      pen.box(r, fill: blue.solid, radius: 4);
      pen.text('${f.n}', r.center, align: Alignment.center, size: 11.5, bold: true, color: Colors.white);
    }
    for (final f in {...from.acks, ...to.acks}) {
      final part = (now - f.sent) / model.delay;
      if (part < 0 || part >= 1) continue;
      // An ACK names the next packet wanted, so it flies in the gap before it.
      final c = Offset(min(x(f.n - .5), w - 11 * scale), y2 + (y1 - y2) * part);
      canvas.drawCircle(c, 9.5 * scale, Paint()..color = palette.page);
      canvas.drawCircle(c, 9.5 * scale, Paint()..color = green.soft);
      pen.text('${f.n}', c, align: Alignment.center, size: 11, bold: true, color: green.text);
    }
  }

  @override
  bool shouldRepaint(TcpPainter o) =>
      o.to != to || o.from != from || o.palette != palette || o.scale != scale || o.model != model;
}

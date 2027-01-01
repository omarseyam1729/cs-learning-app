import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class SchedulerPainter extends CustomPainter {
  SchedulerPainter(
    this.from,
    this.to,
    this.t,
    this.palette,
    this.scale,
    this.cores, {
    this.show = SchedulerModel.allParts,
  }) : super(repaint: t);

  final SchedState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;
  final int cores;
  final Set<String> show;

  static const _boxH = 62.0, _gapH = 46.0, _row = 22.0;

  static double heightFor(SchedState s, int cores, double scale, {Set<String> show = SchedulerModel.allParts}) =>
      scale *
      ((show.contains('states') ? _boxH * 2 + _gapH + 14 : 0) +
          (show.contains('history') ? 22 + cores * 24 : 0) +
          (show.contains('shares') ? 6 + s.tasks.length * _row : 0));

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final w = size.width;
    final k = ease(t.value);
    var y = 0.0;
    if (show.contains('states')) y = _states(canvas, pen, w, k);
    if (show.contains('history')) y = _history(canvas, pen, w, y, k);
    if (show.contains('shares')) _shares(pen, w, y);
  }

  /// The three boxes, with every task sliding from its old place to its new
  /// one. Returns where the next part starts.
  double _states(Canvas canvas, Pen pen, double w, double k) {
    final boxW = min(w * .44, 200.0), boxH = _boxH * scale;
    final top = Rect.fromLTWH((w - boxW) / 2, 0, boxW, boxH);
    final low = boxH + _gapH * scale;
    final ready = Rect.fromLTWH(0, low, boxW, boxH);
    final blocked = Rect.fromLTWH(w - boxW, low, boxW, boxH);

    final blue = palette.tone('blue');
    for (final (r, name, sub) in [
      (top, 'Running', 'on a CPU now'),
      (ready, 'Ready', 'wants a CPU'),
      (blocked, 'Blocked', 'waiting'),
    ]) {
      pen.box(r, fill: blue.soft);
      final title = pen.text(name, r.topLeft + Offset(8, 13 * scale), size: 13.5, bold: true, color: blue.text);
      pen.text(
        sub,
        Offset(title.right + 6, title.center.dy),
        size: 11,
        color: palette.muted,
        width: r.right - title.right - 12,
      );
    }

    final up = Offset(ready.left + boxW * .62, ready.top - 3), upTo = Offset(top.left + boxW * .22, top.bottom + 3);
    final shift = Offset(18 * scale, 0);
    pen.arrow(up, upTo);
    pen.arrow(upTo + shift, up + shift);
    final down = Offset(blocked.left + boxW * .45, blocked.top - 3);
    pen.arrow(Offset(top.right - boxW * .22, top.bottom + 3), down);
    pen.arrow(Offset(blocked.left - 3, low + boxH * .72), Offset(ready.right + 3, low + boxH * .72));
    final mid = boxH + _gapH * scale / 2;
    pen.text(
      'picked',
      Offset((up.dx + upTo.dx) / 2 - 12, mid),
      align: Alignment.centerRight,
      size: 11,
      color: palette.muted,
    );
    pen.text("time's up", Offset((up.dx + upTo.dx) / 2 + 28 * scale, mid), size: 11, color: palette.muted);
    pen.text('waits', Offset((top.right - boxW * .22 + down.dx) / 2 + 12, mid), size: 11, color: palette.muted);

    Offset place(SchedState s, int i) {
      final me = s.tasks[i];
      final box = switch (me.state) {
        RunState.running => top,
        RunState.ready => ready,
        _ => blocked,
      };
      bool same(Task o) => switch (me.state) {
        RunState.running || RunState.ready => o.state == me.state,
        _ => o.state == RunState.blocked || o.state == RunState.frozen,
      };
      final n = s.tasks.take(i).where(same).length;
      return Offset(box.left + 18 * scale + n * min(24 * scale, (boxW - 30 * scale) / 5), box.top + 42 * scale);
    }

    for (final (i, task) in to.tasks.indexed) {
      final end = place(to, i);
      final start = i < from.tasks.length ? place(from, i) : end + const Offset(0, 24);
      final at = Offset.lerp(start, end, k)!;
      pen.token(at, task.name, palette.tasks[i % palette.tasks.length], r: 11 * scale);
      if (task.state == RunState.frozen) {
        canvas.drawCircle(
          at,
          13 * scale,
          Paint()
            ..color = palette.tone('red').text
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }

    return low + boxH + 14 * scale;
  }

  /// Who had the CPU lately.
  double _history(Canvas canvas, Pen pen, double w, double y, double k) {
    const window = SchedulerModel.historyMs;
    pen.text('Last $window ms', Offset(0, y + 4 * scale), size: 11.5, color: palette.muted);
    pen.text('${to.time} ms', Offset(w, y + 4 * scale), align: Alignment.centerRight, size: 11.5, color: palette.muted);
    y += 16 * scale;
    final ms = w / window;
    for (var c = 0; c < cores; c++) {
      final r = Rect.fromLTWH(0, y, w, 18 * scale);
      pen.box(r, fill: palette.line.withValues(alpha: .6), radius: 3);
      final h = to.history;
      final offset = window - h.length + (1 - k) * (to.time != from.time ? 1 : 0);
      canvas.save();
      canvas.clipRect(r);
      var i = 0;
      while (i < h.length) {
        final who = h[i][c];
        var j = i;
        while (j < h.length && h[j][c] == who) {
          j++;
        }
        if (who >= 0) {
          final bar = Rect.fromLTRB((offset + i) * ms, r.top, (offset + j) * ms - .8, r.bottom);
          canvas.drawRect(bar, Paint()..color = palette.tasks[who % palette.tasks.length]);
          if (bar.width > 13 * scale) {
            pen.text(
              to.tasks[who].name,
              bar.center,
              align: Alignment.center,
              size: 11,
              color: Colors.white,
              bold: true,
            );
          }
        }
        i = j;
      }
      canvas.restore();
      y += 24 * scale;
    }

    return y;
  }

  /// Shares of the CPU so far.
  void _shares(Pen pen, double w, double y) {
    y += 6 * scale;
    for (final (i, task) in to.tasks.indexed) {
      final cy = y + i * _row * scale + 9 * scale;
      final color = palette.tasks[i % palette.tasks.length];
      pen.text(task.name, Offset(2, cy), size: 12.5, bold: true);
      pen.text('nice ${task.nice}', Offset(20 * scale, cy), size: 11.5, color: palette.muted);
      final left = 74 * scale, right = w - 44 * scale;
      pen.box(
        Rect.fromLTRB(left, cy - 5 * scale, right, cy + 5 * scale),
        fill: palette.line.withValues(alpha: .6),
        radius: 3,
      );
      final share = to.share(i);
      if (share > 0) {
        pen.box(
          Rect.fromLTRB(left, cy - 5 * scale, left + (right - left) * share, cy + 5 * scale),
          fill: color,
          radius: 3,
        );
      }
      pen.text('${(share * 100).round()}%', Offset(w, cy), align: Alignment.centerRight, size: 12.5, bold: true);
    }
  }

  @override
  bool shouldRepaint(SchedulerPainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

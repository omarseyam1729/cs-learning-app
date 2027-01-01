import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

const _icons = {
  'laptop': Icons.laptop_mac,
  'phone': Icons.smartphone,
  'server': Icons.dns_outlined,
  'router': Icons.router_outlined,
  'switch': Icons.device_hub,
  'cloud': Icons.cloud_outlined,
  'disk': Icons.storage,
  'chip': Icons.memory,
  'memory': Icons.view_agenda_outlined,
  'person': Icons.person_outline,
  'lock': Icons.lock_outline,
  'key': Icons.key,
  'wifi': Icons.wifi,
  'globe': Icons.public,
  'mail': Icons.mail_outline,
  'file': Icons.description_outlined,
  'gear': Icons.settings_outlined,
  'clock': Icons.schedule,
  'database': Icons.storage_outlined,
  'shield': Icons.shield_outlined,
  'box': Icons.inventory_2_outlined,
  'queue': Icons.view_week_outlined,
  'bell': Icons.notifications_none,
  'attacker': Icons.bug_report_outlined,
  'code': Icons.code,
  'table': Icons.table_rows_outlined,
  'tower': Icons.cell_tower,
};

class StoryPainter extends CustomPainter {
  StoryPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final StoryModel model;
  final StoryState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _line = 15.0, _gap = 34.0, _strip = 20.0, _ladderRow = 30.0;

  /// Height of a node's box before scaling.
  static double _nodeH(StoryModel m, StoryNode n) => 12 + (n.icon == null ? 0 : 20) + 17 + (m.lines[n.id] ?? 0) * _line;

  /// Top of each row of the map, and the total at the end.
  static List<double> _rowTops(StoryModel m) {
    final rows = m.nodes.map((n) => n.y).reduce(max) + 1;
    final tops = <double>[];
    var y = 2.0;
    for (var r = 0; r < rows; r++) {
      if (m.labelled.contains(r)) y += _strip;
      tops.add(y);
      y += m.nodes.where((n) => n.y == r).fold(0.0, (h, n) => max(h, _nodeH(m, n)));
      if (r < rows - 1) y += _gap;
    }
    return tops..add(y + 2);
  }

  static double _headH(StoryModel m) => m.nodes.fold(0.0, (h, n) => max(h, _nodeH(m, n)));

  static double heightFor(StoryModel m, double scale) =>
      m.ladder ? scale * (_headH(m) + 8 + min(m.longest, m.visibleRows) * _ladderRow + 8) : scale * _rowTops(m).last;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    model.ladder ? _ladder(canvas, pen, size) : _map(canvas, pen, size);
  }

  // Map ------------------------------------------------------------------------

  Map<String, Rect> _places(Size size) {
    final tops = _rowTops(model);
    final cols = model.nodes.map((n) => n.x).reduce(max).ceil() + 1;
    final cell = size.width / cols;
    final out = <String, Rect>{};
    for (final n in model.nodes) {
      final inRow = model.nodes.where((o) => o.y == n.y);
      final rowH = inRow.fold(0.0, (h, o) => max(h, _nodeH(model, o)));
      // Room is left between neighbours for the arrows.
      final middle = inRow.length == 1 && (n.x - (cols - 1) / 2).abs() < .01;
      final w = middle ? min(size.width * .62, cell * 1.6) : min(cell * .74, 190 * scale);
      out[n.id] = Rect.fromCenter(
        center: Offset((n.x + .5) * cell, (tops[n.y] + rowH / 2) * scale),
        width: min(w, size.width),
        height: _nodeH(model, n) * scale,
      );
    }
    return out;
  }

  /// Where the line from the middle of [r] towards [to] leaves the box.
  static Offset _edge(Rect r, Offset to) {
    final c = r.center, d = to - c;
    if (d == Offset.zero) return c;
    final k = min(
      d.dx == 0 ? double.infinity : (r.width / 2 + 4) / d.dx.abs(),
      d.dy == 0 ? double.infinity : (r.height / 2 + 4) / d.dy.abs(),
    );
    return c + d * min(k, 1);
  }

  void _map(Canvas canvas, Pen pen, Size size) {
    final k = ease(t.value);
    final at = _places(size);
    for (final (a, b) in to.links) {
      if (to.hidden.contains(a) || to.hidden.contains(b)) continue;
      final fresh = !from.links.contains((a, b));
      canvas.drawLine(
        at[a]!.center,
        Offset.lerp(fresh ? at[a]!.center : at[b]!.center, at[b]!.center, k)!,
        Paint()
          ..color = palette.muted.withValues(alpha: .45)
          ..strokeWidth = 1.6,
      );
    }
    for (final n in model.nodes) {
      final was = !from.hidden.contains(n.id), now = !to.hidden.contains(n.id);
      if (!was && !now) continue;
      final a = was == now ? 1.0 : (now ? k : 1 - k);
      if (a < 1) canvas.saveLayer(at[n.id]!.inflate(4), Paint()..color = Colors.black.withValues(alpha: a));
      _node(canvas, pen, n, at[n.id]!, k);
      if (a < 1) canvas.restore();
    }
    for (final (i, m) in to.moves.indexed) {
      final a = at[m.from]!, b = at[m.to]!;
      final tone = palette.tone(m.color);
      if (m.from == m.to) {
        pen.box(a.inflate(3), border: tone.text, stroke: 2.5, radius: 11);
        continue;
      }
      var start = _edge(a, b.center), end = _edge(b, a.center);
      // Two messages between the same pair run side by side.
      final twin = to.moves.indexWhere((o) => o != m && {o.from, o.to}.containsAll({m.from, m.to}));
      if (twin >= 0) {
        final d = end - start;
        final side = Offset(-d.dy, d.dx) / max(d.distance, 1) * 7;
        start += side;
        end += side;
      }
      final stop = m.lost ? Offset.lerp(start, end, .5)! : end;
      final head = Offset.lerp(start, stop, k)!;
      if ((head - start).distance > 6) pen.arrow(start, head, color: tone.text, width: 2.4);
      canvas.drawCircle(head, (1 - k) * 6 * scale, Paint()..color = tone.solid);
      if (m.lost && k > .9) pen.cross(stop);
      if (m.label.isEmpty) continue;
      final mid = Offset.lerp(start, end, .5)!;
      final sideways = model.node(m.from).y == model.node(m.to).y;
      final upright = (start.dx - end.dx).abs() < 12;
      if (sideways) {
        final y = min(a.top, b.top) - 11 * scale - (twin >= 0 && twin < i ? -((a.height) + 20 * scale) : 0);
        _label(pen, m.label, Offset(mid.dx, y), tone, size);
      } else if (upright) {
        final t = pen.layout(m.label, size: 12, bold: true);
        final w = t.width + 14;
        t.dispose();
        final right = twin < 0 || twin > i;
        _label(pen, m.label, mid + Offset((right ? 1 : -1) * (w / 2 + 10), 0), tone, size);
      } else {
        _label(pen, m.label, mid, tone, size);
      }
    }
  }

  void _label(Pen pen, String s, Offset c, Tone tone, Size size) {
    final t = pen.layout(s, size: 12, bold: true);
    final w = min(t.width + 14, size.width);
    t.dispose();
    final r = Rect.fromCenter(
      center: Offset(c.dx.clamp(w / 2, size.width - w / 2), c.dy),
      width: w,
      height: 18 * scale,
    );
    pen.box(r, fill: palette.page, radius: 9);
    pen.box(r, fill: tone.soft, radius: 9);
    pen.text(s, r.center, align: Alignment.center, size: 12, bold: true, color: tone.text, width: w - 10);
  }

  void _node(Canvas canvas, Pen pen, StoryNode n, Rect r, double k) {
    final tone = palette.tone(n.color);
    final marked = to.marks.contains(n.id);
    pen.box(r, fill: palette.page, radius: 9);
    pen.box(r, fill: tone.soft, radius: 9);
    if (marked) pen.box(r, border: tone.text, stroke: 2.5, radius: 9);
    final text = to.texts[n.id]!;
    final w = r.width - 10;
    var y = r.top + 6 * scale;
    if (n.icon != null) {
      final icon = _icons[n.icon]!;
      final p = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 19 * scale,
            color: tone.text,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(r.center.dx - p.width / 2, y));
      p.dispose();
      y += 20 * scale;
    }
    pen.text(
      n.label,
      Offset(r.center.dx, y + 8.5 * scale),
      align: Alignment.center,
      size: 13.5,
      bold: true,
      color: tone.text,
      width: w,
    );
    y += 17 * scale;
    if (text.isNotEmpty && text.join() != from.texts[n.id]!.join() && k < 1) {
      pen.box(
        Rect.fromLTRB(r.left + 4, y, r.right - 4, y + text.length * _line * scale),
        fill: tone.solid.withValues(alpha: .28 * (1 - k)),
        radius: 4,
      );
    }
    for (final s in text) {
      pen.text(s, Offset(r.center.dx, y + _line * scale / 2), align: Alignment.center, size: 12, width: w);
      y += _line * scale;
    }
  }

  // Ladder ---------------------------------------------------------------------

  void _ladder(Canvas canvas, Pen pen, Size size) {
    final k = ease(t.value);
    final n = model.nodes.length;
    final col = size.width / n;
    final xs = {for (final (i, s) in model.nodes.indexed) s.id: (i + .5) * col};
    final headH = _headH(model) * scale;
    for (final s in model.nodes) {
      _node(
        canvas,
        pen,
        s,
        Rect.fromLTWH(xs[s.id]! - min(col * .46, 80 * scale), 0, min(col * .92, 160 * scale), headH),
        k,
      );
    }
    final top = headH + 8 * scale;
    final row = _ladderRow * scale;
    final shown = min(model.longest, model.visibleRows);
    final bottom = top + shown * row + 6 * scale;
    for (final x in xs.values) {
      canvas.drawLine(
        Offset(x, headH + 2),
        Offset(x, bottom),
        Paint()
          ..color = palette.line
          ..strokeWidth = 2,
      );
    }
    double scroll(StoryState s) => max(0, s.rows.length - shown).toDouble();
    final offset = scroll(from) + (scroll(to) - scroll(from)) * k;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, headH + 2, size.width, bottom));
    final old = to.rows.length - to.moves.length;
    for (final (i, m) in to.rows.indexed) {
      final y = top + (i - offset) * row + 21 * scale;
      if (y < top - row || y > bottom + row) continue;
      // Messages of one step leave one after the other.
      final mine = i - old;
      final part = mine < 0 || to.moves.isEmpty ? 1.0 : (k * to.moves.length - mine).clamp(0.0, 1.0);
      if (part == 0) continue;
      final tone = palette.tone(m.color);
      final x1 = xs[m.from]!, x2 = xs[m.to]!;
      if (m.from == m.to) {
        _label(pen, m.label, Offset(x1, y - 6 * scale), tone, size);
        continue;
      }
      final a = Offset(x1 + (x2 > x1 ? 3 : -3), y), b = Offset(x2 + (x2 > x1 ? -3 : 3), y);
      final stop = m.lost ? Offset.lerp(a, b, .6)! : b;
      final color = mine < 0 ? tone.text.withValues(alpha: .6) : tone.text;
      pen.arrow(a, Offset.lerp(a, stop, part)!, color: color, width: mine < 0 ? 1.6 : 2.4);
      if (m.lost && part == 1) pen.cross(stop);
      pen.text(
        m.label,
        Offset((x1 + x2) / 2, y - 9 * scale),
        align: Alignment.center,
        size: 12.5,
        bold: mine >= 0,
        color: mine < 0 ? palette.muted : palette.ink,
        width: (x2 - x1).abs() - 10,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StoryPainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

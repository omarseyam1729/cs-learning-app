import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class PagingPainter extends CustomPainter {
  PagingPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final PagingModel model;
  final PageState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static double heightFor(PagingModel m, double scale) =>
      scale * (22 + 44 + 92 + 46 + (m.tlbSize == 0 ? 0 : 24 + m.tlbSize * 21));

  static String _hex(int v) => '0x${v.toRadixString(16)}';

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final k = ease(t.value);
    final w = size.width;
    final address = model.addresses[to.access];
    final split = to.phase != PagePhase.start;
    pen.text(
      'Address ${to.access + 1} of ${model.addresses.length}',
      Offset(0, 9 * scale),
      size: 12,
      color: palette.muted,
    );
    pen.text(
      '${to.reads} table ${to.reads == 1 ? 'read' : 'reads'}',
      Offset(w, 9 * scale),
      align: Alignment.centerRight,
      size: 12,
      bold: true,
    );

    // The address, cut into its parts.
    final n = model.levels;
    var y = 22 * scale;
    final colors = [
      for (var i = 0; i < n; i++) palette.tone(const ['blue', 'green', 'purple', 'amber'][i]),
    ];
    final part = w / (n + 1);
    if (!split) {
      pen.box(Rect.fromLTWH(0, y, w, 36 * scale), fill: palette.tone('grey').soft);
      pen.text(_hex(address), Offset(w / 2, y + 18 * scale), align: Alignment.center, size: 15, bold: true, mono: true);
    } else {
      for (var i = 0; i <= n; i++) {
        final tone = i < n ? colors[i] : palette.tone('grey');
        final r = Rect.fromLTWH(i * part + 2, y, part - 4, 36 * scale);
        final on = to.phase == PagePhase.walk && to.level == i + 1 || to.phase == PagePhase.done && i == n;
        pen.box(r, fill: tone.soft, border: on ? tone.text : null, stroke: 2);
        pen.text(
          '${i < n ? model.index(address, i) : address & 4095}',
          r.topCenter + Offset(0, 12 * scale),
          align: Alignment.center,
          size: 14,
          bold: true,
          color: tone.text,
          width: part - 8,
        );
        pen.text(
          i < n ? 'table ${i + 1}' : 'offset',
          r.topCenter + Offset(0, 27 * scale),
          align: Alignment.center,
          size: 10.5,
          color: palette.muted,
          width: part - 8,
        );
      }
    }
    y += 44 * scale;

    // The tables, one under each part.
    final tableW = min(part - 12, 74 * scale), tableH = 78 * scale;
    for (var i = 0; i < n; i++) {
      final cx = (i + .5) * part;
      final r = Rect.fromLTWH(cx - tableW / 2, y + 6 * scale, tableW, tableH);
      final read = split && i < to.level;
      final fresh = read && i == to.level - 1 && to.phase == PagePhase.walk;
      pen.box(r, fill: palette.card, border: palette.line, radius: 5);
      for (var j = 1; j < 5; j++) {
        final ly = r.top + tableH * j / 5;
        canvas.drawLine(Offset(r.left, ly), Offset(r.right, ly), Paint()..color = palette.line);
      }
      final entry = Rect.fromLTWH(r.left, r.top + tableH * (1 + i % 3) / 5, tableW, tableH / 5);
      if (read) {
        final page = address >> 12;
        final empty = i == n - 1 && model.pages[page] == null && to.filled[page] == null;
        pen.box(entry, fill: (empty ? palette.bad : colors[i]).solid.withValues(alpha: fresh ? k : 1), radius: 3);
        pen.text(
          empty ? 'empty' : (i == n - 1 ? 'frame' : 'next'),
          entry.center,
          align: Alignment.center,
          size: 10.5,
          color: Colors.white,
          bold: true,
          width: tableW - 4,
        );
      }
      if (read && i + 1 < n && to.level > i + 1 - (fresh ? 1 : 0)) {
        final a = entry.centerRight + const Offset(2, 0);
        final b = Offset((i + 1.5) * part - tableW / 2 - 3, y + 6 * scale + tableH * .1);
        pen.arrow(a, fresh ? Offset.lerp(a, b, k)! : b, color: colors[i].text, width: 2);
      }
    }
    y += 92 * scale;

    // Where it ends up.
    final done = to.phase == PagePhase.done;
    final box = Rect.fromLTWH(0, y, w, 38 * scale);
    final tone = palette.tone(done ? 'green' : (to.phase == PagePhase.fault ? 'red' : 'grey'));
    pen.box(box, fill: tone.soft, border: done ? tone.text : null, stroke: 2);
    pen.text(
      switch (to.phase) {
        PagePhase.done => 'Memory ${_hex(to.frame! << 12 | address & 4095)}',
        PagePhase.fault => 'Page fault',
        _ => 'Real address: not known yet',
      },
      box.center,
      align: Alignment.center,
      size: 14,
      bold: done || to.phase == PagePhase.fault,
      color: tone.text,
      width: w - 16,
    );
    y += 46 * scale;

    if (model.tlbSize == 0) return;
    pen.text('TLB', Offset(0, y + 10 * scale), size: 12.5, bold: true);
    pen.text('page and its frame, latest first', Offset(30 * scale, y + 10 * scale), size: 11.5, color: palette.muted);
    y += 22 * scale;
    for (var i = 0; i < model.tlbSize; i++) {
      final r = Rect.fromLTWH(0, y + i * 21 * scale, w, 18 * scale);
      final e = i < to.tlb.length ? to.tlb[i] : null;
      final hit = done && e != null && e.$1 == address >> 12;
      pen.box(r, fill: hit ? palette.good.soft : palette.card, radius: 4);
      if (e != null) {
        pen.text(
          '${_hex(e.$1)}   is in   ${_hex(e.$2)}',
          r.centerLeft + const Offset(8, 0),
          size: 12,
          mono: true,
          width: w - 16,
        );
      }
    }
  }

  @override
  bool shouldRepaint(PagingPainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

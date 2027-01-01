import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

/// Threads side by side, each with its code, registers and store buffer.
/// Shared memory and locks are underneath, where everyone can reach them.
class ThreadLabPainter extends CustomPainter {
  ThreadLabPainter(this.model, this.from, this.to, this.t, this.palette, this.scale) : super(repaint: t);

  final ThreadLabModel model;
  final LabState from, to;
  final Animation<double> t;
  final Palette palette;
  final double scale;

  static const _gap = 8.0, _pad = 8.0;
  static const _head = 32.0, _line = 19.0, _regs = 26.0, _buffer = 42.0, _space = 40.0, _mem = 50.0;

  static double heightFor(ThreadLabModel m, double scale) => _geometry(m, scale).total;

  static ({double threads, double buffer, double total}) _geometry(ThreadLabModel m, double scale) {
    final lines = m.programs.map((p) => p.lines.length).reduce(max);
    final buffer = m.memoryModel == MemoryModel.sc ? 0.0 : _buffer * scale;
    final threads = (_head + lines * _line + _regs + 6) * scale + buffer;
    return (threads: threads, buffer: buffer, total: threads + (_space + _mem) * scale + 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    final g = _geometry(model, scale);
    final n = model.programs.length;
    final colW = (size.width - _gap * (n - 1)) / n;
    Rect col(int i) => Rect.fromLTWH(i * (colW + _gap), 0, colW, g.threads);

    final k = ease(t.value);
    // Values change when the moving token arrives, not before.
    final arrived = k >= .96;
    final shown = arrived ? to : from;

    final longest = model.programs.expand((p) => p.lines).reduce((a, b) => a.length >= b.length ? a : b);
    final codeSize = pen.fit(longest, colW - _pad * 2, size: 13, mono: true);
    final regsTop = g.threads - g.buffer - _regs * scale;

    // Shared memory and locks.
    final names = [...model.shared.keys, ...model.locks];
    final memTop = g.threads + _space * scale;
    final slotW = min(110.0 * scale, (size.width - _gap * (names.length - 1)) / names.length);
    final memLeft = (size.width - slotW * names.length - _gap * (names.length - 1)) / 2;
    Rect slot(String name) =>
        Rect.fromLTWH(memLeft + names.indexOf(name) * (slotW + _gap), memTop, slotW, _mem * scale);

    for (var i = 0; i < n; i++) {
      _thread(pen, i, col(i), codeSize, regsTop, g.buffer, shown, k);
    }

    pen.text(
      'shared by all threads',
      Offset(size.width / 2, memTop - 11 * scale),
      align: Alignment.center,
      size: 11.5,
      color: palette.muted,
    );
    for (final name in names) {
      final r = slot(name);
      final isLock = model.locks.contains(name);
      final tone = palette.tone(isLock ? 'amber' : 'green');
      pen.box(r, fill: tone.soft);
      pen.text(
        name,
        Offset(r.center.dx, r.top + 13 * scale),
        align: Alignment.center,
        size: 12,
        color: tone.text,
        bold: true,
        width: r.width - 6,
      );
      if (isLock) {
        final owner = shown.owners[name];
        pen.text(
          owner == null ? 'free' : 'held by ${model.programs[owner].name}',
          Offset(r.center.dx, r.top + 34 * scale),
          align: Alignment.center,
          size: 13,
          width: r.width - 6,
        );
      } else {
        pen.text(
          '${shown.memory[name]}',
          Offset(r.center.dx, r.top + 34 * scale),
          align: Alignment.center,
          size: 18,
          bold: true,
          mono: true,
        );
      }
    }

    if (t.value < 1) _moving(pen, col, regsTop, g.buffer, slot, k);
  }

  void _thread(Pen pen, int i, Rect r, double codeSize, double regsTop, double bufferH, LabState shown, double k) {
    final program = model.programs[i];
    final me = to.threads[i], before = from.threads[i];
    final color = palette.tasks[i];
    final active = to.effect.thread == i && to.steps != from.steps;
    pen.box(r, fill: palette.card, border: active ? color : palette.line, stroke: active ? 2 : 1.2, radius: 8);

    final headY = r.top + _head * scale / 2;
    pen.token(Offset(r.left + _pad + 10 * scale, headY), program.name, color, r: 10 * scale);
    final (status, tone) = switch (me.status) {
      ThreadStatus.ready => ('ready', palette.muted),
      ThreadStatus.blocked => ('asleep on ${me.on}', palette.tone('red').text),
      ThreadStatus.waiting => ('waits: ${me.on}', palette.tone('red').text),
      ThreadStatus.done => ('finished', palette.tone('green').text),
    };
    pen.text(
      status,
      Offset(r.left + _pad + 26 * scale, headY),
      size: 12,
      color: tone,
      width: r.width - _pad * 2 - 26 * scale,
    );

    final top = r.top + _head * scale, lh = _line * scale;
    double lineY(int pc) =>
        pc < program.code.length ? top + program.code[pc].line * lh : top + program.lines.length * lh;
    if (me.status != ThreadStatus.done) {
      final y = lineY(before.pc) + (lineY(me.pc) - lineY(before.pc)) * k;
      pen.box(
        Rect.fromLTWH(r.left + 3, y, r.width - 6, lh),
        fill: me.status == ThreadStatus.ready ? color.withValues(alpha: .22) : palette.tone('red').soft,
        radius: 4,
      );
    }
    for (final (l, raw) in program.lines.indexed) {
      final caption = raw.startsWith('#'), label = raw.endsWith(':');
      pen.text(
        caption ? raw.substring(1).trim() : raw,
        Offset(r.left + _pad, top + (l + .5) * lh),
        size: caption ? 12 : codeSize,
        mono: !caption,
        color: caption || label ? palette.muted : null,
        width: r.width - _pad * 2,
      );
    }

    final th = shown.threads[i];
    final regs = th.regs.keys.toList()..sort();
    pen.canvas.drawLine(Offset(r.left + _pad, regsTop), Offset(r.right - _pad, regsTop), Paint()..color = palette.line);
    pen.text(
      regs.isEmpty ? 'registers empty' : regs.map((n) => '$n = ${th.regs[n]}').join('  '),
      Offset(r.left + _pad, regsTop + _regs * scale / 2),
      size: 12.5,
      mono: regs.isNotEmpty,
      bold: regs.isNotEmpty,
      color: regs.isEmpty ? palette.muted : null,
      width: r.width - _pad * 2,
    );

    if (bufferH > 0) {
      final y = r.bottom - bufferH;
      pen.text('store buffer', Offset(r.left + _pad, y + 6 * scale), size: 11, color: palette.muted);
      for (var s = 0; s < 2; s++) {
        final b = _bufferSlot(r, bufferH, s);
        final full = s < th.buffer.length;
        pen.box(
          b,
          fill: full ? palette.tone('purple').soft : null,
          border: full ? palette.tone('purple').text : palette.line,
          radius: 4,
        );
        if (full) {
          final p = th.buffer[s];
          final more = s == 1 && th.buffer.length > 2 ? ' +${th.buffer.length - 2}' : '';
          pen.text(
            '${p.name}=${p.value}$more',
            b.center,
            align: Alignment.center,
            size: 11.5,
            mono: true,
            width: b.width - 4,
          );
        }
      }
    }
  }

  Rect _bufferSlot(Rect col, double h, int i) {
    final w = (col.width - _pad * 2 - 6) / 2;
    return Rect.fromLTWH(col.left + _pad + i * (w + 6), col.bottom - h + 14 * scale, w, 21 * scale);
  }

  void _moving(Pen pen, Rect Function(int) col, double regsTop, double bufferH, Rect Function(String) slot, double k) {
    final e = to.effect;
    if (to.steps == from.steps || e.name == null) return;
    final c = col(e.thread);
    final regs = Offset(c.left + c.width * .6, regsTop + _regs * scale / 2);
    // A new store lands behind the ones already waiting. A leaving one is the
    // oldest for its variable.
    final waiting = from.threads[e.thread].buffer;
    final place = e.kind == EffectKind.drain ? waiting.indexWhere((p) => p.name == e.name) : waiting.length;
    final buffer = bufferH > 0 ? _bufferSlot(c, bufferH, place.clamp(0, 1)).center : regs;
    Offset mem() => slot(e.name!).center;
    final known = model.shared.containsKey(e.name) || model.locks.contains(e.name);
    final (Offset, Offset)? way = switch (e.kind) {
      EffectKind.load => (mem(), regs),
      EffectKind.store || EffectKind.atomic => (regs, mem()),
      EffectKind.buffer => (regs, buffer),
      EffectKind.drain => (buffer, mem()),
      EffectKind.lock => (regs, mem()),
      EffectKind.unlock => (mem(), regs),
      _ => null,
    };
    if (way == null || !known) return;
    final isLock = e.kind == EffectKind.lock || e.kind == EffectKind.unlock;
    final at = Offset.lerp(way.$1, way.$2, k)!;
    if (isLock) {
      pen.token(
        at,
        e.kind == EffectKind.lock ? model.programs[e.thread].name : '–',
        palette.tone('amber').solid,
        r: 12 * scale,
      );
    } else {
      pen.token(at, '${e.value}', palette.tasks[e.thread], r: 13 * scale, size: 12.5);
    }
  }

  @override
  bool shouldRepaint(ThreadLabPainter o) => o.to != to || o.from != from || o.palette != palette || o.scale != scale;
}

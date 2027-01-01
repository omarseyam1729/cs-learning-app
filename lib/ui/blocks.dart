import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../content/models.dart';
import '../sims/sim_view.dart';
import 'md.dart';
import 'question_card.dart';
import 'theme.dart';

class BlockView extends StatelessWidget {
  const BlockView(this.block, this.pack, {super.key, this.accent, this.rows, this.onAnswered});
  final Block block;
  final Pack pack;
  final Color? accent;

  /// How many rows to show so far. All of them if null.
  final int? rows;
  final ValueChanged<bool>? onAnswered;

  @override
  Widget build(BuildContext context) {
    final b = block;
    return switch (b) {
      TextBlock() => Md(b.md, accent: accent),
      CalloutBlock() => _Callout(b),
      CodeBlock() => _captioned(context, CodePanel(b.code, output: b.output, highlight: b.highlight), b.caption),
      TableBlock() => _captioned(context, _table(context, b), b.caption),
      CompareBlock() => _captioned(context, _Compare(b), b.caption),
      LayersBlock() => _captioned(context, _layers(context, b), b.caption),
      BarsBlock() => _captioned(context, _bars(context, b), b.caption),
      QuestionBlock() => switch (pack.questions[b.questionId]) {
        null => _missing(context, 'question ${b.questionId}'),
        final q => QuestionCard(q, onAnswered: onAnswered),
      },
      SimBlock() => SimCard(b),
      UnknownBlock() => _missing(context, b.type),
    };
  }

  Widget _captioned(BuildContext context, Widget child, String? caption) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      child,
      if (caption != null) ...[
        const SizedBox(height: 8),
        Text.rich(Md.inline(caption, Theme.of(context).textTheme.bodySmall!, Palette.of(context))),
      ],
    ],
  );

  Widget _missing(BuildContext context, String what) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Palette.of(context).tone('grey').soft, borderRadius: BorderRadius.circular(8)),
    child: Text(
      "This version of the app can't show this part ($what). The rest of the lesson works.",
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );

  Widget _table(BuildContext context, TableBlock b) {
    final p = Palette.of(context);
    final style = Theme.of(context).textTheme.bodyMedium!;
    Widget cell(String s, TextStyle st) =>
        Padding(padding: const EdgeInsets.fromLTRB(0, 9, 10, 9), child: Text.rich(Md.inline(s, st, p)));
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      columnWidths: {
        // Longer columns get more room, within reason.
        for (var c = 0; c < b.head.length; c++)
          c: FlexColumnWidth(
            sqrt([b.head[c], for (final r in b.rows) r[c]].map((s) => s.length).reduce(max).clamp(9, 60)),
          ),
      },
      children: [
        TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.ink, width: 1.2)),
          ),
          children: [for (final h in b.head) cell(h, style.copyWith(fontWeight: FontWeight.w700))],
        ),
        for (final r in b.rows.take(rows ?? b.rowCount))
          TableRow(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: p.line)),
            ),
            children: [
              for (final (i, c) in r.indexed) cell(c, i == 0 ? style.copyWith(fontWeight: FontWeight.w600) : style),
            ],
          ),
      ],
    );
  }

  Widget _layers(BuildContext context, LayersBlock b) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    // Short notes sit on the right. If one is long, they all go underneath.
    final stacked = b.rows.any((r) => (r.note?.replaceAll('`', '').length ?? 0) > 24);
    Widget row(LayerRow r) {
      final tone = p.tone(r.color);
      final label = Text(
        r.label,
        style: text.bodyMedium!.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: tone.text),
      );
      if (r.note == null) return label;
      final note = Text.rich(
        Md.inline(r.note!, text.bodyMedium!.copyWith(fontSize: stacked ? 16 : 14.5), p),
        textAlign: stacked ? null : TextAlign.right,
      );
      return stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, const SizedBox(height: 2), note])
          : Row(
              children: [
                Expanded(flex: 5, child: label),
                Expanded(flex: 6, child: note),
              ],
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in b.rows.take(rows ?? b.rowCount).indexed)
          Appear(
            enabled: b.oneByOne && i > 0,
            child: r.color == null
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(r.label, style: text.bodySmall, textAlign: TextAlign.center),
                  )
                : Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(color: p.tone(r.color).soft, borderRadius: BorderRadius.circular(10)),
                    child: row(r),
                  ),
          ),
      ],
    );
  }

  Widget _bars(BuildContext context, BarsBlock b) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final top = b.rows.map((r) => r.value).reduce(max), low = b.rows.map((r) => r.value).reduce(min);
    // On a log scale the smallest value still needs a visible bar.
    double part(double v) => b.log ? (log(v / low * 2) / log(top / low * 2)).clamp(.02, 1) : (top == 0 ? 0 : v / top);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in b.rows.take(rows ?? b.rowCount)) ...[
          Row(
            children: [
              Expanded(child: Text.rich(Md.inline(r.label, text.bodyMedium!, p))),
              const SizedBox(width: 8),
              Text(r.display, style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 2),
          FractionallySizedBox(
            widthFactor: part(r.value),
            child: Container(
              height: 8,
              decoration: BoxDecoration(color: p.tone(r.color).solid, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    );
  }
}

/// Fades in from just below, once.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: enabled && !MediaQuery.disableAnimationsOf(context) ? 0 : 1, end: 1),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOut,
    child: child,
    builder: (_, v, child) => Opacity(
      opacity: v,
      child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child),
    ),
  );
}

class _Callout extends StatelessWidget {
  const _Callout(this.b);
  final CalloutBlock b;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    if (b.style == 'key') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Md(b.md, style: text.titleLarge!.copyWith(fontSize: 22, color: p.tone('blue').text)),
      );
    }
    final (color, title) = switch (b.style) {
      'misconception' => ('red', 'Common mistake'),
      'depth' => ('amber', '“hi” at this depth'),
      _ => ('blue', null),
    };
    final tone = p.tone(color);
    final heading = b.title ?? title;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: tone.soft, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (heading != null) ...[
            Text(
              heading,
              style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700, color: tone.text),
            ),
            const SizedBox(height: 6),
          ],
          Md(b.md, style: text.bodyMedium!.copyWith(fontSize: 15.5), accent: tone.text),
        ],
      ),
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare(this.b);
  final CompareBlock b;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    Widget side(CompareSide s, String tone) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: p.tone(tone).soft, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.title,
            style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700, color: p.tone(tone).text),
          ),
          const SizedBox(height: 6),
          Md(s.md, style: text.bodyMedium, accent: p.tone(tone).text),
        ],
      ),
    );
    // Side by side only while lines stay readable.
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 480;
        return wide
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: side(b.left, 'blue')),
                    const SizedBox(width: 10),
                    Expanded(child: side(b.right, 'red')),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [side(b.left, 'blue'), const SizedBox(height: 8), side(b.right, 'red')],
              );
      },
    );
  }
}

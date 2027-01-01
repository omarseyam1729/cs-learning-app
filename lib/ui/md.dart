import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The bit of Markdown that lessons need: ## headings, lists, ``` code,
/// **bold**, *italic*, `code` and 2^16 for powers. Lines in a row form one paragraph.
class Md extends StatelessWidget {
  const Md(this.text, {super.key, this.style, this.accent});
  final String text;
  final TextStyle? style;

  /// Colour of headings and list markers.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final p = Palette.of(context);
    final base = style ?? theme.bodyLarge!;
    final color = accent ?? p.tone('blue').text;
    final out = <Widget>[];
    final para = <String>[];

    void gap(double h) {
      if (out.isNotEmpty) out.add(SizedBox(height: h));
    }

    void flush() {
      if (para.isEmpty) return;
      gap(12);
      out.add(Text.rich(inline(para.join(' '), base, p)));
      para.clear();
    }

    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final item = RegExp(r'^(-|\d+\.) (.*)$').firstMatch(line);
      if (line.startsWith('```')) {
        flush();
        final code = <String>[];
        while (++i < lines.length && !lines[i].startsWith('```')) {
          code.add(lines[i]);
        }
        gap(12);
        out.add(CodePanel(code.join('\n'), output: true));
      } else if (line.startsWith('## ')) {
        flush();
        gap(22);
        out.add(
          Semantics(
            header: true,
            child: Text.rich(inline(line.substring(3), theme.titleLarge!.copyWith(color: color), p)),
          ),
        );
      } else if (item != null) {
        flush();
        gap(8);
        out.add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  item[1] == '-' ? '•' : item[1]!,
                  style: base.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(child: Text.rich(inline(item[2]!, base, p))),
            ],
          ),
        );
      } else if (line.trim().isEmpty) {
        flush();
      } else {
        para.add(line.trim());
      }
    }
    flush();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }

  static final _marks = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`|\*(?!\s)([^*]+?)\*|(?<=[\w)])\^([−-]?\w+)');

  static TextSpan inline(String s, TextStyle base, Palette p) {
    final spans = <InlineSpan>[];
    var from = 0;
    for (final m in _marks.allMatches(s)) {
      if (m.start > from) spans.add(TextSpan(text: s.substring(from, m.start)));
      if (m[1] != null) {
        spans.add(
          TextSpan(
            style: const TextStyle(fontWeight: FontWeight.w700),
            children: [inline(m[1]!, base.copyWith(fontWeight: FontWeight.w700), p)],
          ),
        );
      } else if (m[2] != null) {
        spans.add(
          TextSpan(
            text: m[2],
            style: TextStyle(
              fontFamily: monoFont,
              fontSize: (base.fontSize ?? 17) * .93,
              backgroundColor: p.line.withValues(alpha: .55),
            ),
          ),
        );
      } else if (m[4] != null) {
        final size = base.fontSize ?? 17;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Transform.translate(
              offset: Offset(0, -size * .36),
              child: Text(m[4]!, style: base.copyWith(fontSize: size * .7, height: 1)),
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m[3],
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      from = m.end;
    }
    if (from < s.length) spans.add(TextSpan(text: s.substring(from)));
    return TextSpan(style: base, children: spans);
  }
}

/// Code is light, output is dark. Long lines scroll sideways.
class CodePanel extends StatelessWidget {
  const CodePanel(this.code, {super.key, this.output = false, this.highlight = const []});
  final String code;
  final bool output;
  final List<int> highlight;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = TextStyle(fontFamily: monoFont, fontSize: 13.5, height: 1.5, color: output ? p.outputInk : p.ink);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: output ? p.outputBg : p.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.line),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, line) in code.split('\n').indexed)
              Container(
                color: highlight.contains(i + 1) ? p.tone('amber').soft : null,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(line.isEmpty ? ' ' : line, style: style, softWrap: false),
              ),
          ],
        ),
      ),
    );
  }
}

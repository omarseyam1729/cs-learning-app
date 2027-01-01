import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import '../ui/theme.dart';
import 'home_screen.dart';
import 'lesson_screen.dart';

/// The table of contents of one module. One section is open at a time, and
/// lessons that aren't written yet say what they will cover.
class ModuleScreen extends StatefulWidget {
  const ModuleScreen({super.key, required this.pack});
  final Pack pack;

  static Route<void> route(Pack pack) => MaterialPageRoute(builder: (_) => ModuleScreen(pack: pack));

  @override
  State<ModuleScreen> createState() => _ModuleScreenState();
}

class _ModuleScreenState extends State<ModuleScreen> {
  /// Null until the learner picks a section, then -1 for none.
  int? _picked;

  Lesson? _next(AppScope app) {
    final last = widget.pack.lessons.where((l) => l.id == app.progress.lastLesson).firstOrNull;
    if (last != null && !app.progress.isRead(last.id)) return last;
    return widget.pack.lessons.where((l) => !app.progress.isRead(l.id)).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pack = widget.pack;
    final tone = Palette.of(context).tone(pack.color);
    final text = Theme.of(context).textTheme;
    final next = _next(app);
    final open = _picked ?? (next == null ? 0 : pack.groups.indexWhere((g) => g.lessons.contains(next)));
    final read = pack.lessons.where((l) => app.progress.isRead(l.id)).length;
    var number = 1;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          children: [
            Semantics(header: true, child: Text(pack.title, style: text.headlineMedium)),
            const SizedBox(height: 6),
            Text(pack.subtitle, style: text.bodyMedium!.copyWith(color: Palette.of(context).muted)),
            const SizedBox(height: 16),
            if (pack.lessons.isEmpty)
              Text('These lessons aren’t written yet. Tap one to see what it will cover.', style: text.bodyMedium)
            else ...[
              Meter(read / pack.lessons.length, tone.text),
              const SizedBox(height: 6),
              Text('$read of ${pack.lessons.length} lessons done', style: text.bodySmall),
            ],
            const SizedBox(height: 12),
            for (final (i, g) in pack.groups.indexed)
              _section(context, app, i, g, open == i, next, (number += g.lessons.length) - g.lessons.length),
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, AppScope app, int i, LessonGroup g, bool open, Lesson? next, int first) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final ready = g.lessons.where((l) => l.ready).length;
    final read = g.lessons.where((l) => app.progress.isRead(l.id)).length;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: open,
            child: InkWell(
              onTap: () => setState(() => _picked = open ? -1 : i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        g.title,
                        style: text.titleMedium!.copyWith(
                          color: ready > 0 || widget.pack.lessons.isEmpty ? p.ink : p.muted,
                        ),
                      ),
                    ),
                    Text(ready == 0 ? '${g.lessons.length} planned' : '$read of $ready', style: text.bodySmall),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(Icons.expand_more, color: p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            curve: Curves.easeOut,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        for (final (n, l) in g.lessons.indexed) _lesson(context, app, l, first + n, l == next),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _lesson(BuildContext context, AppScope app, Lesson l, int number, bool next) {
    final p = Palette.of(context);
    final tone = p.tone(widget.pack.color);
    final text = Theme.of(context).textTheme;
    final read = app.progress.isRead(l.id);
    return Material(
      color: next ? tone.soft : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => l.ready ? Navigator.of(context).push(LessonScreen.route(widget.pack, l)) : _planned(l),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: read
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Icon(Icons.check_circle, size: 22, color: tone.text, semanticLabel: 'done'),
                        )
                      : Text('$number', style: text.titleMedium!.copyWith(color: l.ready ? tone.text : p.muted)),
                ),
                Expanded(
                  child: Text(
                    l.title,
                    style: text.bodyMedium!.copyWith(fontSize: 16, color: l.ready ? p.ink : p.muted),
                  ),
                ),
                const SizedBox(width: 8),
                if (l.ready)
                  Text('${l.minutes} min', style: text.bodySmall)
                else
                  Icon(Icons.more_horiz, size: 20, color: p.muted, semanticLabel: 'not written yet'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _planned(Lesson l) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Palette.of(context).page,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      final tone = Palette.of(context).tone(widget.pack.color);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.title, style: text.titleLarge),
              const SizedBox(height: 4),
              Text('Not written yet. It will cover:', style: text.bodySmall),
              const SizedBox(height: 12),
              for (final c in l.covers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        child: Text('•', style: text.bodyMedium!.copyWith(color: tone.text)),
                      ),
                      Expanded(child: Text(c, style: text.bodyMedium!.copyWith(fontSize: 16))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

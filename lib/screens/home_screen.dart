import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import '../ui/theme.dart';
import 'lesson_screen.dart';
import 'module_screen.dart';

/// Where you were, and the modules. Nothing else.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final next = _next(app);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 40),
          children: [
            Semantics(header: true, child: Text('CS Learning', style: text.headlineMedium)),
            const SizedBox(height: 20),
            if (next != null) ...[_continue(context, app, next), const SizedBox(height: 32)],
            Semantics(header: true, child: Text('Modules', style: text.titleLarge)),
            const SizedBox(height: 6),
            for (final pack in app.library.packs) _module(context, app, pack),
            if (app.library.problems.isNotEmpty) _problems(context, app),
          ],
        ),
      ),
    );
  }

  /// The lesson left open, or else the first unread one.
  (Pack, Lesson)? _next(AppScope app) {
    final last = app.library.find(app.progress.lastLesson);
    if (last != null && !app.progress.isRead(last.$2.id)) return last;
    for (final p in app.library.packs) {
      for (final l in p.lessons) {
        if (!app.progress.isRead(l.id)) return (p, l);
      }
    }
    return null;
  }

  Widget _continue(BuildContext context, AppScope app, (Pack, Lesson) next) {
    final (pack, lesson) = next;
    final tone = Palette.of(context).tone(pack.color);
    final text = Theme.of(context).textTheme;
    final card = app.progress.place(lesson.id).clamp(0, lesson.cards.length - 1);
    const white = Colors.white;
    return Material(
      color: tone.solid,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          // Leaving the lesson should land on the module's contents.
          final nav = Navigator.of(context);
          nav.push(ModuleScreen.route(pack));
          nav.push(LessonScreen.route(pack, lesson));
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.progress.lastLesson == null ? 'Start here' : 'Continue',
                      style: text.bodyMedium!.copyWith(color: white),
                    ),
                    const SizedBox(height: 2),
                    Text(lesson.title, style: text.titleLarge!.copyWith(color: white)),
                    const SizedBox(height: 4),
                    Text(
                      card == 0
                          ? '${pack.title}, ${lesson.minutes} min'
                          : '${pack.title}, card ${card + 1} of ${lesson.cards.length}',
                      style: text.bodySmall!.copyWith(color: white),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.play_circle_fill, size: 44, color: white),
            ],
          ),
        ),
      ),
    );
  }

  Widget _module(BuildContext context, AppScope app, Pack pack) {
    final p = Palette.of(context);
    final tone = p.tone(pack.color);
    final text = Theme.of(context).textTheme;
    final ready = pack.lessons.length;
    final read = pack.lessons.where((l) => app.progress.isRead(l.id)).length;
    return InkWell(
      onTap: () => Navigator.of(context).push(ModuleScreen.route(pack)),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: tone.soft, borderRadius: BorderRadius.circular(12)),
              child: Icon(_icons[pack.icon], color: tone.text, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(pack.title, style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(ready == 0 ? 'Contents only for now' : '$read of $ready lessons done', style: text.bodySmall),
                  if (ready > 0) ...[const SizedBox(height: 8), Meter(read / ready, tone.text)],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: p.muted),
          ],
        ),
      ),
    );
  }

  static const _icons = {
    'layers': Icons.layers_outlined,
    'network': Icons.lan_outlined,
    'chip': Icons.memory,
    'threads': Icons.alt_route,
    'code': Icons.code,
    'book': Icons.menu_book_outlined,
  };

  Widget _problems(BuildContext context, AppScope app) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.bad.soft, borderRadius: BorderRadius.circular(8)),
      child: Text(
        'Problems in the content:\n${app.library.problems.join('\n')}',
        style: Theme.of(context).textTheme.bodySmall!.copyWith(color: p.ink),
      ),
    );
  }
}

/// A thin bar, filled from the left.
class Meter extends StatelessWidget {
  const Meter(this.value, this.color, {super.key});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 4,
        color: color,
        backgroundColor: Palette.of(context).line,
      ),
    ),
  );
}

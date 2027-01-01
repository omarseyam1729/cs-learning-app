import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import '../ui/theme.dart';
import 'lesson_screen.dart';

/// Every pack, drawn as the stack of layers it describes.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final next = _next(app);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
          children: [
            if (next != null) ...[_continue(context, app, next), const SizedBox(height: 32)],
            for (final pack in app.library.packs) ..._pack(context, app, pack),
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

  void _open(BuildContext context, Pack pack, Lesson lesson) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LessonScreen(pack: pack, lesson: lesson),
    ),
  );

  Widget _continue(BuildContext context, AppScope app, (Pack, Lesson) next) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final started = app.progress.lastLesson != null;
    return Material(
      color: p.tone('blue').soft,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(context, next.$1, next.$2),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      started ? 'Continue' : 'Start here',
                      style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700, color: p.tone('blue').text),
                    ),
                    const SizedBox(height: 2),
                    Text(next.$2.title, style: text.titleLarge),
                    Text('${next.$1.title}, ${next.$2.minutes} min', style: text.bodySmall),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: p.tone('blue').text),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _pack(BuildContext context, AppScope app, Pack pack) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final read = pack.lessons.where((l) => app.progress.isRead(l.id)).length;
    return [
      Text(pack.title, style: text.displaySmall),
      const SizedBox(height: 10),
      Text(pack.subtitle, style: text.bodyLarge!.copyWith(color: p.muted)),
      const SizedBox(height: 8),
      Text('$read of ${pack.lessons.length} lessons read', style: text.bodySmall),
      const SizedBox(height: 18),
      for (final g in pack.groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            g.title,
            style: text.bodyMedium!.copyWith(color: p.muted, fontWeight: FontWeight.w600),
          ),
        ),
        for (final l in g.lessons) _layer(context, app, pack, g, l),
      ],
      const SizedBox(height: 28),
    ];
  }

  Widget _layer(BuildContext context, AppScope app, Pack pack, LessonGroup g, Lesson l) {
    final text = Theme.of(context).textTheme;
    final read = app.progress.isRead(l.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: Palette.of(context).tone(g.color).solid,
        child: InkWell(
          onTap: () => _open(context, pack, l),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: Text(l.title, style: text.titleMedium!.copyWith(color: Colors.white, height: 1.2)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: Text(
                      l.tag,
                      textAlign: TextAlign.right,
                      style: text.bodySmall!.copyWith(color: Colors.white, height: 1.2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    read ? Icons.check_circle : Icons.circle_outlined,
                    size: 18,
                    color: Colors.white.withValues(alpha: read ? 1 : .55),
                    semanticLabel: read ? 'read' : 'not read yet',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _problems(BuildContext context, AppScope app) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.bad.soft, borderRadius: BorderRadius.circular(8)),
      child: Text(
        'Problems in the content:\n${app.library.problems.join('\n')}',
        style: Theme.of(context).textTheme.bodySmall!.copyWith(color: p.ink),
      ),
    );
  }
}

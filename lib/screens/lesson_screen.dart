import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import '../ui/blocks.dart';
import '../ui/theme.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.pack, required this.lesson});
  final Pack pack;
  final Lesson lesson;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppScope.of(context).progress.open(widget.lesson.id);
    });
  }

  void _finish(Lesson? next) {
    AppScope.of(context).progress.markRead(widget.lesson.id);
    final nav = Navigator.of(context);
    if (next == null) return nav.pop();
    nav.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => LessonScreen(pack: widget.pack, lesson: next),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final pack = widget.pack, lesson = widget.lesson;
    final index = pack.lessons.indexWhere((l) => l.id == lesson.id);
    final next = index + 1 < pack.lessons.length ? pack.lessons[index + 1] : null;
    final tone = p.tone(pack.groups.firstWhere((g) => g.lessons.contains(lesson)).color);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Level $index',
          style: text.titleMedium!.copyWith(color: tone.text, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(child: Text('${lesson.minutes} min', style: text.bodySmall)),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Where we are in the pack, as in the guide.
              Row(
                children: [
                  for (var i = 0; i < pack.lessons.length; i++)
                    Expanded(
                      child: Container(
                        height: 5,
                        margin: const EdgeInsets.only(right: 3),
                        color: i <= index ? tone.solid : p.line,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              Semantics(header: true, child: Text(lesson.title, style: text.headlineMedium)),
              const SizedBox(height: 10),
              Text(lesson.summary, style: text.bodyLarge!.copyWith(fontSize: 19, height: 1.4, color: p.muted)),
              for (final b in lesson.blocks) ...[const SizedBox(height: 20), BlockView(b, pack, accent: tone.text)],
              const SizedBox(height: 32),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: tone.solid,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
                ),
                onPressed: () => _finish(next),
                child: Text(
                  next == null ? 'Finish' : 'Next: ${next.title}',
                  textAlign: TextAlign.center,
                  style: text.titleMedium!.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

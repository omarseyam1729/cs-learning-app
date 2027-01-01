import 'package:cs_learning/content/node.dart';
import 'package:cs_learning/player/sim_player.dart';
import 'package:cs_learning/sims/scheduler/model.dart';
import 'package:cs_learning/sims/scheduler/painter.dart';
import 'package:cs_learning/sims/threads/model.dart';
import 'package:cs_learning/sims/threads/painter.dart';
import 'package:cs_learning/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Each drawing on a narrow phone: light, dark and with large text.
void main() {
  Future<void> shots(
    WidgetTester t,
    String name,
    double Function(double scale) height,
    CustomPainter Function(Palette p, double scale) painter,
  ) async {
    for (final (suffix, brightness, scale) in [
      ('', Brightness.light, 1.0),
      ('_dark', Brightness.dark, 1.0),
      ('_large', Brightness.light, 1.35),
    ]) {
      final p = brightness == Brightness.light ? Palette.light : Palette.dark;
      t.view
        ..physicalSize = Size(328 + 16, height(scale) + 16) * 2
        ..devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ColoredBox(
          color: p.page,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: CustomPaint(painter: painter(p, scale)),
          ),
        ),
      );
      await expectLater(find.byType(ColoredBox), matchesGoldenFile('images/$name$suffix.png'));
    }
  }

  testWidgets('scheduler, halfway through a switch', (t) async {
    final m = SchedulerModel(
      specs: const [
        TaskSpec('A'),
        TaskSpec('B', runMs: 2, sleepMs: 8),
        TaskSpec('C', nice: 5),
        TaskSpec('D', quotaMs: 5),
      ],
      cores: 2,
    );
    var from = m.initial, to = m.auto(from);
    while (to.time < 45 || from.tasks[0].state == to.tasks[0].state) {
      (from, to) = (to, m.auto(to));
    }
    await shots(
      t,
      'scheduler',
      (s) => SchedulerPainter.heightFor(to, 2, s),
      (p, s) => SchedulerPainter(from, to, AlwaysNotifier(.5), p, s, 2),
    );
  });

  testWidgets('threads: a store on its way, with locks and captions', (t) async {
    final m = ThreadLabModel.fromConfig(
      Node(
        {
          'shared': {'counter': 7},
          'locks': ['m'],
          'threads': [
            for (final n in ['A', 'B'])
              {
                'name': n,
                'code': ['lock m', '# counter++', 'load r1, counter', 'add r1, 1', 'store counter, r1', 'unlock m'],
              },
          ],
        },
        'test',
        Issues(),
      ),
    );
    var from = m.initial, to = from;
    for (final who in [0, 1, 0, 0, 0]) {
      (from, to) = (to, m.act(to, RunStep(who)));
    }
    await shots(
      t,
      'threads',
      (s) => ThreadLabPainter.heightFor(m, s),
      (p, s) => ThreadLabPainter(m, from, to, AlwaysNotifier(.5), p, s),
    );
  });

  testWidgets('threads: three cores with store buffers', (t) async {
    final m = ThreadLabModel.fromConfig(
      Node(
        {
          'shared': {'data': 0, 'ready': 0},
          'memory': 'arm',
          'threads': [
            {
              'name': 'W',
              'code': ['store data, 42', 'store ready, 1'],
            },
            {
              'name': 'R',
              'code': ['again:', 'load r1, ready', 'beq r1, 0, again', 'load r2, data'],
            },
            {
              'name': 'S',
              'code': ['load r1, data'],
            },
          ],
        },
        'test',
        Issues(),
      ),
    );
    var from = m.initial, to = from;
    for (final a in [const RunStep(1), const RunStep(0), const RunStep(0), const DrainStep(0, 1)]) {
      (from, to) = (to, m.act(to, a));
    }
    await shots(
      t,
      'buffers',
      (s) => ThreadLabPainter.heightFor(m, s),
      (p, s) => ThreadLabPainter(m, from, to, AlwaysNotifier(.6), p, s),
    );
  });
}

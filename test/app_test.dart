import 'package:cs_learning/sims/scheduler/view.dart';
import 'package:cs_learning/sims/threads/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

void main() {
  useLibrary();

  testWidgets('bundled content loads without problems', (t) async {
    expect(library.problems, isEmpty);
    await start(t);
    await shot(t, 'home');
  });

  testWidgets('home in the dark', (t) async {
    await start(t, dark: true);
    await shot(t, 'home_dark');
  });

  testWidgets('reading a lesson: answer, finish, move on, remember', (t) async {
    final progress = await start(t, lesson: 'os.what-counts');
    await tap(t, find.text('About 600'));
    expect(find.text('Right'), findsOneWidget);
    expect(progress.recall('os.q.hi-syscalls')!.right, 1);
    await tap(t, find.textContaining('Next: A process'));
    expect(find.text('Level 2'), findsOneWidget);
    expect(progress.isRead('os.what-counts'), isTrue);
    expect(progress.lastLesson, 'os.process');
  });

  testWidgets('each kind of question can be answered', (t) async {
    final progress = await start(t, lesson: 'os.process');
    await tap(t, find.text('Its stack'));
    await tap(t, find.text('Its position in the code'));
    await tap(t, find.text('Check').last);
    expect(progress.recall('os.q.threads-share')!.right, 1);
    await tap(t, find.text('Check').first);
    expect(progress.recall('os.q.redirect-order')!.wrong, 1, reason: 'never starts in the right order');

    final p3 = await start(t, lesson: 'os.syscalls');
    await t.ensureVisible(find.byType(TextField));
    await t.enterText(find.byType(TextField), '49');
    await t.pumpAndSettle();
    await tap(t, find.text('Check'));
    expect(p3.recall('os.q.buffered-trips')!.right, 1);

    final p6 = await start(t, lesson: 'os.locks');
    await tap(t, find.text('  if (balance < amount) return;'));
    expect(p6.recall('os.q.missing-lock')!.right, 1);

    final p0 = await start(t, lesson: 'os.one-idea');
    await tap(t, find.text('Show the answer'));
    await tap(t, find.text('I knew it'));
    expect(p0.recall('os.q.three-wakers')!.right, 1);
  });

  testWidgets('thread lab: lose an update by hand, then find every ending', (t) async {
    await start(t, size: const Size(360, 1000), lesson: 'os.locks');
    final lab = find.byType(ThreadLabView).first;
    Finder inLab(String s) => find.descendant(of: lab, matching: find.text(s));
    for (final who in ['A', 'B', 'A', 'B', 'A', 'B']) {
      await tap(t, inLab('Step $who'));
    }
    expect(find.descendant(of: lab, matching: find.textContaining('counter = 8, which is wrong')), findsOneWidget);
    await tap(t, inLab('Try every ordering'));
    expect(inLab('counter = 8'), findsOneWidget);
    expect(inLab('counter = 9'), findsOneWidget);

    await tap(t, inLab('Watch').first);
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 30),
    );
    expect(find.descendant(of: lab, matching: find.textContaining('which is wrong')), findsOneWidget);
  });

  testWidgets('scheduler: play, step back, change, start again', (t) async {
    await start(t, size: const Size(360, 1000), lesson: 'os.scheduler');
    final sim = find.byType(SchedulerView).first;
    Finder tip(String s) => find.descendant(of: sim, matching: find.byTooltip(s));
    await t.ensureVisible(tip('Play'));
    await t.pumpAndSettle();
    await t.tap(tip('Play'));
    for (var i = 0; i < 300; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final slider = t.widget<Slider>(find.descendant(of: sim, matching: find.byType(Slider)).first);
    expect(slider.max, greaterThan(10), reason: 'time went by while playing');
    await t.tap(tip('Pause'));
    await t.pumpAndSettle();
    await tap(t, tip('One step back'));
    await tap(t, find.descendant(of: sim, matching: find.text('Add a busy loop')));
    expect(find.descendant(of: sim, matching: find.textContaining('D joined')), findsOneWidget);
    await tap(t, tip('Start again'));
    expect(find.descendant(of: sim, matching: find.textContaining('Press play')), findsOneWidget);
  });
}

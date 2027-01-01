import 'dart:convert';

import 'package:cs_learning/content/library.dart';
import 'package:cs_learning/content/parser.dart';
import 'package:cs_learning/sims/checks.dart';
import 'package:cs_learning/sims/scheduler/view.dart';
import 'package:cs_learning/sims/threads/view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

void main() {
  useLibrary();

  testWidgets('home shows all five modules', (t) async {
    expect(library.problems, isEmpty);
    await start(t);
    for (final title in [
      'Operating systems',
      'Networking',
      'Computer architecture',
      'Threads and parallelism',
      'Low-level C++',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
    await shot(t, 'home');
    await start(t, dark: true);
    await shot(t, 'home_dark');
  });

  testWidgets('contents: one section open at a time', (t) async {
    await start(t);
    await tap(t, find.text('Operating systems'));
    expect(find.text('What counts as the OS?'), findsOneWidget, reason: 'the section with the next lesson is open');
    expect(find.text('Taking turns'), findsNothing);
    await shot(t, 'contents');
    await tap(t, find.text('Scheduling'));
    expect(find.text('Taking turns'), findsOneWidget);
    expect(find.text('What counts as the OS?'), findsNothing, reason: 'only one section at a time');
  });

  testWidgets('a planned lesson says what it will cover', (t) async {
    final all = library;
    addTearDown(() => library = all);
    final pack = jsonEncode({
      'formatVersion': 1,
      'id': 'new',
      'version': 1,
      'title': 'Databases',
      'subtitle': 'A pack with nothing written yet.',
      'color': 'green',
      'icon': 'network',
      'groups': [
        {
          'title': 'Storage',
          'lessons': [
            {
              'id': 'new.pages',
              'title': 'Pages on disk',
              'covers': ['Why not one row at a time', 'What a page holds'],
            },
          ],
        },
      ],
    });
    final parsed = await PackParser((path) async => path == 'pack.json' ? pack : null, simChecks).parse();
    library = Library([parsed.pack!], const []);
    await start(t);
    await tap(t, find.text('Databases'));
    await tap(t, find.text('Pages on disk'));
    expect(find.textContaining('Not written yet'), findsOneWidget);
    expect(find.text('What a page holds'), findsOneWidget);
    await shot(t, 'planned');
  });

  testWidgets('a card reveals itself, then slides on', (t) async {
    final progress = await start(t, lesson: 'os.one-idea');
    const first = 'Your laptop has', second = 'Yet every program';
    expect(find.textContaining(first), findsOneWidget);
    expect(find.textContaining(second), findsNothing);
    await next(t);
    expect(find.textContaining(first), findsOneWidget, reason: 'still the same card');
    expect(find.textContaining(second), findsOneWidget);
    await next(t);
    expect(find.textContaining(first), findsNothing);
    expect(find.text('Three useful lies'), findsOneWidget);
    expect(progress.place('os.one-idea'), 1);

    await t.tap(find.byTooltip('Previous card'));
    await t.pumpAndSettle();
    expect(find.textContaining(second), findsOneWidget, reason: 'nothing hides again on the way back');
  });

  testWidgets('a lesson picks up where it was left, and ends with what to remember', (t) async {
    final last = library.find('os.what-counts')!.$2.cards.length - 1;
    final progress = await start(t, lesson: 'os.what-counts', card: last);
    expect(find.text('Only two of them matter'), findsOneWidget);
    await next(t);
    expect(find.textContaining('What to remember'), findsOneWidget);
    expect(progress.isRead('os.what-counts'), isTrue);
    await shot(t, 'remember');
    await tap(t, find.text('Next: What a process is'));
    expect(find.text('Program or process?'), findsOneWidget);
    expect(progress.lastLesson, 'os.process');
  });

  testWidgets('Continue on the home screen leads to the lesson, and closing it to the contents', (t) async {
    await start(t);
    await tap(t, find.text('Start here'));
    expect(find.text('Who runs the show?'), findsOneWidget);
    await tap(t, find.byTooltip('Close'));
    expect(find.text('0 of ${library.packs.first.lessons.length} lessons done'), findsOneWidget);
  });

  testWidgets('Go deeper opens the extra detail', (t) async {
    await start(t, lesson: 'os.what-counts', card: cardTitled('os.what-counts', 'Three helpers'));
    expect(find.text('Go deeper'), findsNothing, reason: 'not before the card is complete');
    await next(t);
    await next(t);
    await tap(t, find.text('Go deeper'));
    expect(find.textContaining('Linux panics'), findsOneWidget);
  });

  testWidgets('each kind of question can be answered', (t) async {
    Future<dynamic> at(String lesson, String q) => start(t, lesson: lesson, card: cardAsking(lesson, q));

    var p = await at('os.what-counts', 'os.q.hi-syscalls');
    expect(find.text('Skip'), findsOneWidget);
    await tap(t, find.text('About 600 times'));
    expect(find.text('Right'), findsOneWidget);
    expect(find.text('Once, to print'), findsNothing, reason: 'only what matters stays');
    expect(find.text('Next'), findsOneWidget);
    expect(p.recall('os.q.hi-syscalls').right, 1);

    p = await at('os.life', 'os.q.threads-share');
    await tap(t, find.text('Its stack'));
    await tap(t, find.text('Its place in the code'));
    await tap(t, find.text('Check'));
    expect(p.recall('os.q.threads-share').right, 1);

    p = await at('os.birth', 'os.q.redirect-order');
    await tap(t, find.text('Check'));
    expect(p.recall('os.q.redirect-order').wrong, 1, reason: 'never starts in the right order');

    p = await at('os.crossing', 'os.q.buffered-trips');
    await t.enterText(find.byType(TextField), '49');
    await t.pumpAndSettle();
    await tap(t, find.text('Check'));
    expect(p.recall('os.q.buffered-trips').right, 1);

    p = await at('os.mutex', 'os.q.missing-lock');
    await tap(t, find.text('  if (balance < amount) return;'));
    expect(p.recall('os.q.missing-lock').right, 1);

    p = await at('os.one-idea', 'os.q.three-wakers');
    await tap(t, find.text('Show the answer'));
    await tap(t, find.text('I knew it'));
    expect(p.recall('os.q.three-wakers').right, 1);
  });

  testWidgets('thread lab: lose an update by hand, then find every ending', (t) async {
    await start(t, size: const Size(384, 1000), lesson: 'os.locks', card: cardTitled('os.locks', 'Lose an update'));
    final lab = find.byType(ThreadLabView);
    Finder inLab(String s) => find.descendant(of: lab, matching: find.text(s));
    expect(inLab('Try every ordering'), findsNothing, reason: 'first by hand');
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

  group('scheduler', () {
    final sim = find.byType(SchedulerView);
    Finder tip(String s) => find.descendant(of: sim, matching: find.byTooltip(s));
    Finder says(String s) => find.descendant(of: sim, matching: find.textContaining(s));
    Future<void> open(WidgetTester t, String lesson, String title) =>
        start(t, size: const Size(384, 1000), lesson: lesson, card: cardTitled(lesson, title));

    testWidgets('play, step back, switch the timer off, start again', (t) async {
      await open(t, 'os.scheduler', 'Take the timer away');
      await t.tap(tip('Play'));
      for (var i = 0; i < 300; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(t.widget<Slider>(find.descendant(of: sim, matching: find.byType(Slider))).max, greaterThan(10));
      await t.tap(tip('Pause'));
      await t.pumpAndSettle();
      await tap(t, tip('One step back'));
      await tap(t, find.descendant(of: sim, matching: find.byType(Switch)));
      expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tap(t, tip('Start again'));
      expect(says('Press play'), findsOneWidget);
    });

    testWidgets('each card shows only the controls it needs', (t) async {
      await open(t, 'os.scheduler', 'Watch them move');
      expect(find.descendant(of: sim, matching: find.byType(Switch)), findsNothing);
      expect(says('nice'), findsNothing);
      await open(t, 'os.fair-share', 'Being nice');
      expect(says('nice 5'), findsOneWidget, reason: 'B is the one to change');
    });

    testWidgets('stands still once its card has slid away', (t) async {
      await open(t, 'os.scheduler', 'Watch them move');
      await t.tap(tip('Play'));
      await t.pump(const Duration(milliseconds: 500));
      await next(t); // would never settle if it kept playing
      expect(find.text('Blocked costs nothing'), findsOneWidget);
    });

    testWidgets('the last message stays up through quiet steps', (t) async {
      await open(t, 'os.scheduler', 'Watch them move');
      await t.tap(tip('Play'));
      await t.pump();
      expect(says('Press play'), findsNothing, reason: 'it is already playing');
      await t.tap(tip('Pause'));
      await t.pumpAndSettle();
      // B runs for 2 ms and A and C for 4, so some steps report nothing.
      const message = 'The timer took the CPU from A';
      for (var i = 0; i < 30 && says(message).evaluate().isEmpty; i++) {
        await tap(t, tip('One step forward'));
      }
      expect(says(message), findsOneWidget);
      await tap(t, tip('One step forward'));
      expect(says(message), findsOneWidget);
    });
  });
}

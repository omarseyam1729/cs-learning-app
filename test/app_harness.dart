import 'dart:io';

import 'package:cs_learning/content/library.dart';
import 'package:cs_learning/content/models.dart';
import 'package:cs_learning/main.dart';
import 'package:cs_learning/progress/progress.dart';
import 'package:cs_learning/screens/lesson_screen.dart';
import 'package:cs_learning/sims/story/view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// flutter test --update-goldens --dart-define=PREVIEW=true test/layout
/// writes a picture of every card to build/preview/.
const preview = bool.fromEnvironment('PREVIEW');

late Library library;
late Directory dir;

Future<Progress> start(
  WidgetTester t, {
  Size size = const Size(360, 780),
  double textScale = 1,
  bool dark = false,
  String? lesson,
  int card = 0,
}) async {
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  t.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  final progress = Progress(File('${dir.path}/p${DateTime.now().microsecondsSinceEpoch}.json'));
  if (lesson != null) progress.open(lesson, card: card);
  // A new key, so that a second start in one test starts from nothing.
  await t.pumpWidget(CsLearningApp(key: UniqueKey(), library: library, progress: progress));
  await t.pumpAndSettle();
  if (lesson != null) {
    final (pack, l) = library.find(lesson)!;
    t.state<NavigatorState>(find.byType(Navigator)).push(LessonScreen.route(pack, l));
    await t.pumpAndSettle();
  }
  return progress;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> shot(WidgetTester t, String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('images/$name.png'));

/// Position of the card on [lesson] that satisfies [test].
int cardWhere(String lesson, bool Function(LessonCard c) test) => library.find(lesson)!.$2.cards.indexWhere(test);
int cardAsking(String lesson, String question) =>
    cardWhere(lesson, (c) => c.blocks.any((b) => b is QuestionBlock && b.questionId == question));
int cardTitled(String lesson, String title) => cardWhere(lesson, (c) => c.title == title);

/// Next, or Skip on a question.
Future<void> next(WidgetTester t) async {
  final button = find.widgetWithText(FilledButton, 'Next');
  await t.tap(button.evaluate().isNotEmpty ? button : find.widgetWithText(FilledButton, 'Skip'));
  await t.pumpAndSettle();
}

/// Lessons to look at, separated by commas. All of them if it isn't set.
final _only = (Platform.environment['LESSONS'] ?? '').split(',').where((s) => s.isNotEmpty).toSet();

/// One file per pack, so that they run side by side.
///
///   LESSONS=os.boot,os.leaks flutter test test/layout/os_test.dart
void layoutTests(String id) {
  useLibrary();
  Pack pack() => library.packs.firstWhere((p) => p.id == id);

  // A Galaxy A56 without its status and navigation bars. Nothing may need scrolling.
  testWidgets('every $id card, light', (t) async {
    await walk(t, pack(), size: const Size(384, 750), mustFit: true, suffix: 'light');
  });
  // A small phone. Cards may scroll here.
  testWidgets('every $id card, dark', (t) async {
    await walk(t, pack(), size: const Size(340, 620), dark: true, suffix: 'dark');
  });
  // The largest text most phones offer. Cards may scroll here.
  testWidgets('every $id card, large text', (t) async {
    await walk(t, pack(), size: const Size(384, 750), textScale: 1.6, suffix: 'large');
  });
}

/// Goes through every card of every lesson as a learner would, answering the
/// questions (often wrongly). Anything that overflows fails the test, and so
/// does a card taller than the screen if [mustFit].
Future<void> walk(
  WidgetTester t,
  Pack pack, {
  required Size size,
  double textScale = 1,
  bool dark = false,
  bool mustFit = false,
  String suffix = '',
}) async {
  final tooTall = <String>[];
  for (final l in pack.lessons) {
    if (_only.isNotEmpty && !_only.contains(l.id)) continue;
    await start(t, size: size, textScale: textScale, dark: dark, lesson: l.id);
    for (final (i, card) in l.cards.indexed) {
      for (var s = 0; s < card.steps; s++) {
        await next(t);
      }
      Future<void> look(String state) async {
        final scroll = t.state<ScrollableState>(
          find.descendant(of: find.byType(SingleChildScrollView).first, matching: find.byType(Scrollable)).first,
        );
        final over = scroll.position.maxScrollExtent;
        if (over > 0) tooTall.add('${l.id} card ${i + 1}$state: ${over.round()} too tall');
        if (preview) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('../../build/preview/$suffix/${l.id}_${'${i + 1}'.padLeft(2, '0')}$state.png'),
          );
        }
      }

      await look('');
      if (mustFit && card.blocks.any((b) => b is SimBlock) && await play(t)) await look('_played');
      for (final b in card.blocks.whereType<QuestionBlock>()) {
        await answer(t, pack.questions[b.questionId]!);
        await look('_answered');
      }
      await next(t);
    }
    expect(find.textContaining('Lesson done'), findsOneWidget, reason: l.id);
  }
  if (mustFit) expect(tooTall, isEmpty);
}

/// Steps an animation to its end, or for a while if it has none. False if it
/// has no steps.
Future<bool> play(WidgetTester t) async {
  final forward = find.byTooltip('One step forward');
  if (forward.evaluate().isEmpty) return false;
  double length() => t.any(find.byType(Slider)) ? t.widget<Slider>(find.byType(Slider).first).max : 0;
  await t.ensureVisible(forward);
  for (var i = 0; i < 40; i++) {
    final before = length();
    await t.tap(forward);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    if (length() > before) continue;
    // A story may be waiting for a choice.
    final choice = find.descendant(of: find.byType(StoryView), matching: find.byType(FilledButton));
    if (choice.evaluate().isEmpty) break;
    await t.tap(choice.first);
    await t.pump();
  }
  await t.pumpAndSettle();
  return true;
}

/// Gives an answer, right or wrong.
Future<void> answer(WidgetTester t, Question q) async {
  switch (q) {
    case ChoiceQuestion(multi: false):
      // The longest case: a wrong one, so that two options stay.
      final wrong = [for (var i = 0; i < q.options.length; i++) i].firstWhere((i) => !q.correct.contains(i));
      await tap(t, find.text(String.fromCharCode(65 + wrong)));
    case ChoiceQuestion():
      await tap(t, find.text('A'));
      await tap(t, find.text('B'));
      await tap(t, find.text('Check'));
    case NumberQuestion():
      await t.enterText(find.byType(TextField), '1');
      await t.pumpAndSettle();
      await tap(t, find.text('Check'));
    case OrderQuestion():
      await tap(t, find.text('Check'));
    case LineQuestion():
      await tap(t, find.text(q.lines.first));
    case RecallQuestion():
      await tap(t, find.text('Show the answer'));
      await tap(t, find.text('I knew it'));
  }
}

/// Loads the packs once per file, straight from the project.
void useLibrary() {
  setUpAll(() async {
    library = await Library.load(rootBundle);
    dir = Directory.systemTemp.createTempSync('app');
  });
  tearDownAll(() => dir.deleteSync(recursive: true));
}

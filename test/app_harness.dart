import 'dart:io';

import 'package:cs_learning/content/library.dart';
import 'package:cs_learning/main.dart';
import 'package:cs_learning/progress/progress.dart';
import 'package:cs_learning/screens/lesson_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// flutter test --update-goldens --dart-define=PREVIEW=true test/layout*
/// writes a picture of every whole lesson to build/preview/.
const preview = bool.fromEnvironment('PREVIEW');

late Library library;
late Directory dir;

Future<Progress> start(
  WidgetTester t, {
  Size size = const Size(360, 780),
  double textScale = 1,
  bool dark = false,
  String? lesson,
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
  await t.pumpWidget(CsLearningApp(library: library, progress: progress));
  await t.pumpAndSettle();
  if (lesson != null) {
    final (pack, l) = library.find(lesson)!;
    t
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          // No transition: it would take a picture of these very tall screens.
          PageRouteBuilder<void>(
            transitionDuration: Duration.zero,
            pageBuilder: (_, _, _) => LessonScreen(pack: pack, lesson: l),
          ),
        );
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

/// Loads the bundled packs once per file.
void useLibrary() {
  setUpAll(() async {
    library = await Library.load(rootBundle);
    dir = Directory.systemTemp.createTempSync('app');
  });
  tearDownAll(() => dir.deleteSync(recursive: true));
}

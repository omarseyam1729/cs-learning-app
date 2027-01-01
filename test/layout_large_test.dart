import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

/// Every lesson at full length. Anything that overflows fails the test.
void main() {
  useLibrary();

  testWidgets('every lesson lays out on a phone, large', (t) async {
    for (final l in library.packs.expand((p) => p.lessons)) {
      await start(t, size: const Size(360, 15000), textScale: 1.6, dark: false, lesson: l.id);
      expect(find.text(l.title), findsWidgets);
      if (preview) await expectLater(find.byType(MaterialApp), matchesGoldenFile('../build/preview/${l.id}_large.png'));
    }
  });
}

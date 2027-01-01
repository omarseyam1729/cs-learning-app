import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  useLibrary();

  // A small phone. Cards may scroll here.
  testWidgets('every card, dark on a small phone', (t) async {
    await walk(t, size: const Size(340, 620), dark: true, suffix: 'dark');
  });
}

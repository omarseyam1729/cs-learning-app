import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  useLibrary();

  // The largest text most phones offer. Cards may scroll here.
  testWidgets('every card, large text', (t) async {
    await walk(t, size: const Size(384, 750), textScale: 1.6, suffix: 'large');
  });
}

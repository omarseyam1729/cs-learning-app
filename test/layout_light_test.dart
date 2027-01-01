import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  useLibrary();

  // A Galaxy A56 without its status and navigation bars. Nothing may need scrolling.
  testWidgets('every card, light', (t) async {
    await walk(t, size: const Size(384, 750), mustFit: true, suffix: 'light');
  });
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app_scope.dart';
import 'content/library.dart';
import 'progress/progress.dart';
import 'screens/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationDocumentsDirectory();
  final progress = Progress(File('${dir.path}/progress.json'));
  final (library, _) = await (Library.load(rootBundle), progress.load()).wait;
  runApp(CsLearningApp(library: library, progress: progress));
}

class CsLearningApp extends StatelessWidget {
  const CsLearningApp({super.key, required this.library, required this.progress});
  final Library library;
  final Progress progress;

  @override
  Widget build(BuildContext context) => AppScope(
    library: library,
    progress: progress,
    child: MaterialApp(
      title: 'CS Learning',
      debugShowCheckedModeBanner: false,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: const HomeScreen(),
    ),
  );
}

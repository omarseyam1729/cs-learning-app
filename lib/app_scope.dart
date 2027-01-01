import 'package:flutter/widgets.dart';

import 'content/library.dart';
import 'progress/progress.dart';

/// Hands the library and the learner's progress to every screen. Widgets that
/// call [of] rebuild when progress changes.
class AppScope extends InheritedNotifier<Progress> {
  const AppScope({super.key, required this.library, required Progress progress, required super.child})
    : super(notifier: progress);

  final Library library;
  Progress get progress => notifier!;

  static AppScope of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!;
}

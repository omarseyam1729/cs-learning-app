/// What a content pack contains. Plain Dart: no Flutter imports, so the
/// command-line validator can use the same code as the app.
library;

import 'node.dart';

/// Packs written for a newer format than this are refused.
const supportedFormat = 1;

const packColors = {'green', 'blue', 'red', 'grey', 'amber', 'purple'};

class Pack {
  Pack({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.version,
    required this.color,
    required this.groups,
    required this.questions,
    required this.glossary,
  });

  final String id, title, subtitle, color;
  final int version;
  final List<LessonGroup> groups;
  final Map<String, Question> questions;
  final List<Term> glossary;

  late final List<Lesson> lessons = [for (final g in groups) ...g.lessons];
}

class LessonGroup {
  LessonGroup(this.title, this.color, this.lessons);
  final String title, color;
  final List<Lesson> lessons;
}

class Lesson {
  Lesson({
    required this.id,
    required this.title,
    required this.tag,
    required this.summary,
    required this.minutes,
    required this.needs,
    required this.blocks,
  });

  final String id, title, summary;

  /// Two or three words for the right-hand side of a layer row.
  final String tag;
  final int minutes;
  final List<String> needs;
  final List<Block> blocks;
}

class Term {
  Term(this.word, this.meaning);
  final String word, meaning;
}

// Blocks ---------------------------------------------------------------------

sealed class Block {}

class TextBlock extends Block {
  TextBlock(this.md);
  final String md;
}

/// A tinted box. [style] is one of [styles].
class CalloutBlock extends Block {
  CalloutBlock(this.style, this.title, this.md);
  static const styles = {'note', 'key', 'misconception', 'deeper', 'depth'};
  final String style;
  final String? title;
  final String md;
}

class CodeBlock extends Block {
  CodeBlock(this.code, {this.lang, this.caption, this.output = false, this.highlight = const []});
  final String code;
  final String? lang, caption;

  /// Program output is drawn dark, source code light.
  final bool output;

  /// 1-based line numbers.
  final List<int> highlight;
}

class TableBlock extends Block {
  TableBlock(this.head, this.rows, this.caption);
  final List<String> head;
  final List<List<String>> rows;
  final String? caption;
}

class CompareSide {
  CompareSide(this.title, this.md);
  final String title, md;
}

class CompareBlock extends Block {
  CompareBlock(this.left, this.right, this.caption);
  final CompareSide left, right;
  final String? caption;
}

class LayerRow {
  LayerRow(this.label, this.note, this.color);
  final String label;
  final String? note;

  /// Null draws a gap with only the label.
  final String? color;
}

class LayersBlock extends Block {
  LayersBlock(this.rows, this.caption);
  final List<LayerRow> rows;
  final String? caption;
}

class BarRow {
  BarRow(this.label, this.value, this.display, this.color);
  final String label, display, color;
  final double value;
}

class BarsBlock extends Block {
  BarsBlock(this.rows, this.log, this.caption);
  final List<BarRow> rows;
  final bool log;
  final String? caption;
}

class QuestionBlock extends Block {
  QuestionBlock(this.questionId);
  final String questionId;
}

class SimBlock extends Block {
  SimBlock(this.sim, this.title, this.goal, this.caption, this.config);
  final String sim;
  final String? title, goal, caption;
  final Map<String, Object?> config;
}

/// Something this version of the app can't show.
class UnknownBlock extends Block {
  UnknownBlock(this.type);
  final String type;
}

// Questions ------------------------------------------------------------------

sealed class Question {
  Question(this.id, this.prompt, this.explain);
  final String id, prompt, explain;
}

/// One or several right answers, as indexes into [options].
class ChoiceQuestion extends Question {
  ChoiceQuestion(super.id, super.prompt, super.explain, this.options, this.correct, this.multi);
  final List<String> options;
  final Set<int> correct;
  final bool multi;
}

class NumberQuestion extends Question {
  NumberQuestion(super.id, super.prompt, super.explain, this.answer, this.tolerance, this.unit);
  final double answer, tolerance;
  final String? unit;

  bool accepts(double v) => (v - answer).abs() <= tolerance + 1e-9;
}

/// [items] are stored in the right order and shuffled for display.
class OrderQuestion extends Question {
  OrderQuestion(super.id, super.prompt, super.explain, this.items);
  final List<String> items;
}

/// Tap the line that is wrong. [correct] holds 1-based line numbers.
class LineQuestion extends Question {
  LineQuestion(super.id, super.prompt, super.explain, this.lines, this.correct);
  final List<String> lines;
  final Set<int> correct;
}

/// Think, reveal, grade yourself.
class RecallQuestion extends Question {
  RecallQuestion(super.id, super.prompt, super.explain);
}

// A sim checks its own config, so that the validator catches mistakes in it.
typedef SimCheck = void Function(Node config);

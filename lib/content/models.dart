/// What a content pack contains. Plain Dart: no Flutter imports, so the
/// command-line validator can use the same code as the app.
library;

import 'node.dart';

/// Packs written for a newer format than this are refused.
const supportedFormat = 1;

const packColors = {'green', 'blue', 'red', 'grey', 'amber', 'purple'};
const packIcons = {'layers', 'network', 'chip', 'threads', 'code', 'book'};

class Pack {
  Pack({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.version,
    required this.color,
    required this.icon,
    required this.groups,
    required this.questions,
    required this.glossary,
  });

  final String id, title, subtitle, color, icon;
  final int version;
  final List<LessonGroup> groups;
  final Map<String, Question> questions;
  final List<Term> glossary;

  /// Everything in the table of contents, written or not.
  late final List<Lesson> contents = [for (final g in groups) ...g.lessons];

  /// Only what can be opened.
  late final List<Lesson> lessons = contents.where((l) => l.ready).toList();
}

class LessonGroup {
  LessonGroup(this.title, this.lessons);
  final String title;
  final List<Lesson> lessons;
}

class Lesson {
  Lesson({
    required this.id,
    required this.title,
    this.minutes = 0,
    this.needs = const [],
    this.cards = const [],
    this.remember = const [],
    this.covers = const [],
  });

  final String id, title;
  final int minutes;
  final List<String> needs;
  final List<LessonCard> cards;

  /// The few sentences worth keeping, shown at the end.
  final List<String> remember;

  /// What a lesson that isn't written yet will be about.
  final List<String> covers;

  bool get ready => cards.isNotEmpty;
}

/// One screen: one idea. Blocks can wait for a tap on Next, and so can rows.
class LessonCard {
  LessonCard(this.title, this.blocks, this.more);

  /// Beyond this many words a card is too much for one screen.
  static const maxWords = 60;

  final String? title;
  final List<Block> blocks;

  /// Detail for those who want it, behind a button.
  final List<Block> more;

  /// How many taps on Next it takes before everything is showing.
  late final int steps = blocks.fold(0, (n, b) => n + (b.wait ? 1 : 0) + (b.oneByOne ? b.rowCount - 1 : 0));

  /// How many rows of each block show after [step] taps. 0 hides the block.
  List<int> visibleRows(int step) {
    final out = <int>[];
    var left = step;
    for (final b in blocks) {
      if (b.wait && left-- <= 0) {
        out.addAll(List.filled(blocks.length - out.length, 0));
        return out;
      }
      if (!b.oneByOne) {
        out.add(b.rowCount);
        continue;
      }
      final rows = left.clamp(0, b.rowCount - 1);
      left -= rows;
      out.add(rows + 1);
      if (rows + 1 < b.rowCount) {
        out.addAll(List.filled(blocks.length - out.length, 0));
        return out;
      }
    }
    return out;
  }
}

class Term {
  Term(this.word, this.meaning);
  final String word, meaning;
}

// Blocks ---------------------------------------------------------------------

sealed class Block {
  /// Appears on the next tap on Next, not with the card.
  bool wait = false;

  /// Rows appear one tap at a time.
  bool oneByOne = false;
  int get rowCount => 1;
}

class TextBlock extends Block {
  TextBlock(this.md);
  final String md;
}

/// A tinted box. [style] is one of [styles].
class CalloutBlock extends Block {
  CalloutBlock(this.style, this.title, this.md);
  static const styles = {'note', 'key', 'misconception', 'depth'};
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
  @override
  int get rowCount => rows.length;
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
  @override
  int get rowCount => rows.length;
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
  @override
  int get rowCount => rows.length;
}

class QuestionBlock extends Block {
  QuestionBlock(this.questionId);
  final String questionId;
}

class SimBlock extends Block {
  SimBlock(this.sim, this.config);
  final String sim;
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

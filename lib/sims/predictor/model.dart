import '../../content/node.dart';
import '../../player/timeline.dart';

/// A one-bit or two-bit branch predictor working through what a branch did.
class PredictorState {
  const PredictorState(this.counter, this.guesses, this.note);

  /// 0 to 1, or 0 to 3. The upper half says "taken".
  final int counter;
  final List<bool> guesses;
  final String note;
}

class PredictorModel extends SimModel<PredictorState, void> {
  PredictorModel(this.pattern, this.bits, {this.start = 0, this.controls = const {}});

  factory PredictorModel.fromConfig(Node n) {
    final pattern = n.str('pattern').replaceAll(' ', '');
    if (!RegExp(r'^[TN]{2,24}$').hasMatch(pattern)) {
      n.fail('pattern', 'should be 2 to 24 letters, T for taken and N for not taken');
    }
    final bits = n.integer('bits', or: 2);
    if (bits != 1 && bits != 2) n.fail('bits', 'should be 1 or 2');
    final controls = n.stringsOr('controls').toSet();
    for (final c in controls) {
      if (c != 'bits') n.fail('controls', '"$c" is not one of: bits');
    }
    final start = n.integer('start', or: 0);
    if (start < 0 || start >= 1 << bits) n.fail('start', 'should be from 0 to ${(1 << bits) - 1}');
    return PredictorModel(pattern, bits, start: start, controls: controls);
  }

  final String pattern;
  final int bits, start;
  final Set<String> controls;
  int get states => 1 << bits;

  /// The same starting belief, with the other number of bits.
  PredictorModel withBits(int b) => PredictorModel(
    pattern,
    b,
    start: b == bits ? start : (start * 2 >= states ? (1 << b) - 1 : 0),
    controls: controls,
  );

  bool guess(int counter) => counter * 2 >= states;
  bool taken(int i) => pattern[i] == 'T';
  int right(PredictorState s) => [
    for (final (i, g) in s.guesses.indexed)
      if (g == taken(i)) i,
  ].length;

  @override
  PredictorState get initial => PredictorState(start, const [], '');

  @override
  PredictorState act(PredictorState s, void action) => s;

  @override
  PredictorState? auto(PredictorState s) {
    final i = s.guesses.length;
    if (i >= pattern.length) return null;
    final g = guess(s.counter), t = taken(i);
    final next = (s.counter + (t ? 1 : -1)).clamp(0, states - 1);
    final changed = guess(next) != g;
    String word(bool b) => b ? 'taken' : 'not taken';
    return PredictorState(
      next,
      [...s.guesses, g],
      g == t
          ? 'Guessed ${word(g)}, and it was. Right.'
          : 'Guessed ${word(g)}, but it was ${word(t)}. Wrong${changed ? ', so it changes its mind' : ', but one surprise doesn’t change its mind'}.',
    );
  }
}

/// Every simulation is a pure function from one state to the next. Anything
/// random keeps its seed inside the state, so the same steps always give the
/// same result.
abstract class SimModel<S, A> {
  S get initial;

  /// What happens next if nobody interferes, or null when it is over.
  S? auto(S state);

  /// What happens when the learner does [action].
  S act(S state, A action);
}

/// The states so far, and where we are looking. Scrubbing only moves [index].
/// Acting in the past drops the future that followed from it.
class Timeline<S, A> {
  Timeline(this.model) : _states = [model.initial];

  /// Long enough for any lesson, short enough for a phone's memory.
  static const maxLength = 5000;

  final SimModel<S, A> model;
  final List<S> _states;
  int _index = 0;

  int get index => _index;
  int get length => _states.length;
  bool get atEnd => _index == _states.length - 1;
  S get current => _states[_index];
  S get previous => _states[_index == 0 ? 0 : _index - 1];
  S operator [](int i) => _states[i];

  bool forward() {
    if (!atEnd) {
      _index++;
      return true;
    }
    if (_states.length >= maxLength) return false;
    final next = model.auto(current);
    if (next == null) return false;
    _push(next);
    return true;
  }

  bool back() {
    if (_index == 0) return false;
    _index--;
    return true;
  }

  void seek(int i) => _index = i.clamp(0, _states.length - 1);

  void act(A action) {
    _states.removeRange(_index + 1, _states.length);
    _push(model.act(current, action));
  }

  /// Starts again and plays [actions], ending up back at the start so the
  /// learner can watch them.
  void load(Iterable<A> actions) {
    reset();
    for (final a in actions) {
      _push(model.act(current, a));
    }
    _index = 0;
  }

  void reset() {
    _states
      ..clear()
      ..add(model.initial);
    _index = 0;
  }

  void _push(S s) {
    _states.add(s);
    _index = _states.length - 1;
  }
}

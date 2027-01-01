import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../ui/theme.dart';
import 'timeline.dart';

/// Moves along a [Timeline]. Views call [act] when the learner does something.
class SimController<S, A> extends ChangeNotifier {
  SimController(SimModel<S, A> model, {this.stepsPerSecond = 1.5}) : timeline = Timeline(model);

  final Timeline<S, A> timeline;

  /// At 1× speed.
  final double stepsPerSecond;
  static const speeds = [.5, 1.0, 2.0, 4.0, 8.0];

  bool _playing = false;
  double _speed = 1;

  /// Counts moves that should be animated, as opposed to scrubbing.
  int _moves = 0;

  bool get playing => _playing;
  double get speed => _speed;
  int get moves => _moves;
  S get state => timeline.current;

  void toggle() {
    _playing = !_playing;
    if (_playing) return forward();
    notifyListeners();
  }

  void pause() {
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  void forward() {
    if (timeline.forward()) {
      _moves++;
    } else {
      _playing = false;
    }
    notifyListeners();
  }

  void back() {
    _playing = false;
    timeline.back();
    notifyListeners();
  }

  void seek(int i) {
    _playing = false;
    timeline.seek(i);
    notifyListeners();
  }

  void reset() {
    _playing = false;
    timeline.reset();
    notifyListeners();
  }

  void act(A action) {
    timeline.act(action);
    _moves++;
    notifyListeners();
  }

  /// Shows a prepared run from the start.
  void show(Iterable<A> actions) {
    timeline.load(actions);
    _playing = true;
    forward();
  }

  void nextSpeed() {
    _speed = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
    notifyListeners();
  }
}

typedef SimPainterBuilder<S> = CustomPainter Function(BuildContext context, S from, S to, Animation<double> t);

/// The drawing, one line saying what just happened, and the transport
/// controls. The same for every simulation.
class SimPlayer<S, A> extends StatefulWidget {
  const SimPlayer({
    super.key,
    required this.controller,
    required this.height,
    required this.painter,
    required this.note,
    this.hint = 'Press play, or go one step at a time.',
    this.noteLines = 2,
    this.choices,
    this.controls,
  });

  final SimController<S, A> controller;
  final double Function(BuildContext context, S state) height;
  final SimPainterBuilder<S> painter;
  final String Function(S state) note;

  /// Shown until something has happened.
  final String hint;

  /// Lines kept free for the note, so that the buttons don't jump.
  final int noteLines;

  /// What the learner can do next, above the transport row.
  final WidgetBuilder? choices;

  /// Extra controls under it.
  final WidgetBuilder? controls;

  @override
  State<SimPlayer<S, A>> createState() => _SimPlayerState<S, A>();
}

class _SimPlayerState<S, A> extends State<SimPlayer<S, A>> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _t = AlwaysNotifier(1);
  Duration _last = Duration.zero;
  int _moves = 0;

  SimController<S, A> get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  void _changed() {
    final moved = c.moves != _moves;
    _moves = c.moves;
    if (moved) _clock = 0;
    _t.value = moved && !MediaQuery.disableAnimationsOf(context) ? 0 : 1;
    if ((_t.value < 1 || c.playing) && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    setState(() {});
  }

  /// Time since the last step, in steps.
  double _clock = 0;

  /// However slowly the steps follow each other, things move at least this
  /// fast and then stand still to be read.
  static const _slowest = 1.3;

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final rate = c.playing ? c.stepsPerSecond * c.speed : 2.5;
    _clock += dt * rate;
    // Arrive a little early so there is a moment to look.
    if (_t.value < 1) _t.value = (_t.value + dt * max(rate * 1.25, _slowest)).clamp(0, 1);
    if (_t.value < 1) return;
    if (!c.playing) {
      _ticker.stop();
    } else if (_clock >= 1) {
      c.forward();
    }
  }

  /// What happened last, and whether that was in this very step. Many steps
  /// have nothing to report.
  (String, bool) _note() {
    for (var i = c.timeline.index; i >= 0; i--) {
      final note = widget.note(c.timeline[i]);
      if (note.isNotEmpty) return (note, i == c.timeline.index);
    }
    return ('', false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tl = c.timeline;
    final (note, fresh) = _note();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Animation. $note',
          child: RepaintBoundary(
            child: SizedBox(
              height: widget.height(context, c.state),
              child: CustomPaint(painter: widget.painter(context, tl.previous, tl.current, _t)),
            ),
          ),
        ),
        Container(
          constraints: BoxConstraints(
            minHeight: MediaQuery.textScalerOf(context).scale(15) * 1.35 * widget.noteLines + 12,
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.centerLeft,
          child: Text(
            note.isEmpty && !c.playing ? widget.hint : note,
            style: text.bodyMedium!.copyWith(height: 1.35, color: fresh ? p.ink : p.muted),
          ),
        ),
        if (widget.choices != null) widget.choices!(context),
        // Nothing to go back to yet, so no slider, but its place is kept.
        SizedBox(
          height: 48,
          child: tl.length < 2
              ? null
              : SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    activeTrackColor: p.tone('blue').text,
                    inactiveTrackColor: p.line,
                    thumbColor: p.tone('blue').text,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  ),
                  child: Slider(
                    value: tl.index.toDouble(),
                    max: (tl.length - 1).toDouble(),
                    onChanged: (v) => c.seek(v.round()),
                    semanticFormatterCallback: (v) => 'step ${v.round()} of ${tl.length - 1}',
                  ),
                ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _button(Icons.replay, 'Start again', tl.length > 1 ? c.reset : null),
            _button(Icons.skip_previous, 'One step back', tl.index > 0 ? c.back : null),
            IconButton.filled(
              onPressed: c.toggle,
              tooltip: c.playing ? 'Pause' : 'Play',
              iconSize: 28,
              style: IconButton.styleFrom(backgroundColor: p.tone('blue').solid, foregroundColor: Colors.white),
              icon: Icon(c.playing ? Icons.pause : Icons.play_arrow),
            ),
            _button(Icons.skip_next, 'One step forward', () {
              c.pause();
              c.forward();
            }),
            TextButton(
              onPressed: c.nextSpeed,
              child: Text(
                '${c.speed == .5 ? '½' : c.speed.toInt()}×',
                semanticsLabel: 'Speed ${c.speed}',
                style: text.labelLarge,
              ),
            ),
          ],
        ),
        if (widget.controls != null) ...[const SizedBox(height: 4), widget.controls!(context)],
      ],
    );
  }

  Widget _button(IconData icon, String tip, VoidCallback? f) =>
      IconButton(onPressed: f, tooltip: tip, icon: Icon(icon));
}

/// A double the painters can listen to.
class AlwaysNotifier extends Animation<double> with ChangeNotifier {
  AlwaysNotifier(this._value);
  double _value;

  @override
  double get value => _value;
  set value(double v) {
    if (v == _value) return;
    _value = v;
    notifyListeners();
  }

  @override
  AnimationStatus get status => _value >= 1 ? AnimationStatus.completed : AnimationStatus.forward;
  @override
  void addStatusListener(AnimationStatusListener listener) {}
  @override
  void removeStatusListener(AnimationStatusListener listener) {}
}

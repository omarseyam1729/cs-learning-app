import 'package:material_ui/material_ui.dart';

import '../content/models.dart';
import '../content/node.dart';
import 'bits/model.dart';
import 'bits/view.dart';
import 'cache/model.dart';
import 'cache/painter.dart';
import 'coherence/model.dart';
import 'coherence/painter.dart';
import 'congestion/model.dart';
import 'congestion/painter.dart';
import 'logic/model.dart';
import 'logic/view.dart';
import 'paging/model.dart';
import 'paging/painter.dart';
import 'pipeline/model.dart';
import 'pipeline/painter.dart';
import 'player_view.dart';
import 'predictor/model.dart';
import 'predictor/painter.dart';
import 'scheduler/model.dart';
import 'scheduler/view.dart';
import 'speedup/model.dart';
import 'speedup/view.dart';
import 'story/model.dart';
import 'story/view.dart';
import 'tcp/model.dart';
import 'tcp/painter.dart';
import 'threads/model.dart';
import 'threads/view.dart';
import 'trace/model.dart';
import 'trace/painter.dart';

/// Turns a sim block into a running simulation. Names match checks.dart.
class SimCard extends StatefulWidget {
  const SimCard(this.block, {super.key});
  final SimBlock block;

  @override
  State<SimCard> createState() => _SimCardState();
}

class _SimCardState extends State<SimCard> {
  // Built once, so that revealing the rest of a card doesn't start it again.
  late final Widget _view = _build(Node(widget.block.config, widget.block.sim, Issues()));

  @override
  Widget build(BuildContext context) => _view;

  Widget _build(Node config) => switch (widget.block.sim) {
    'bits' => BitsView(BitsModel.fromConfig(config)),
    'logic' => LogicView(LogicModel.fromConfig(config)),
    'scheduler' => SchedulerView(SchedulerModel.fromConfig(config)),
    'speedup' => SpeedupView(SpeedupModel.fromConfig(config)),
    'story' => StoryView(StoryModel.fromConfig(config)),
    'threads' => ThreadLabView(ThreadLabModel.fromConfig(config)),
    'cache' => _cache(CacheModel.fromConfig(config)),
    'coherence' => _coherence(CoherenceModel.fromConfig(config)),
    'congestion' => _congestion(CongestionModel.fromConfig(config)),
    'paging' => PlayerView<PagingModel, PageState, void>(
      PagingModel.fromConfig(config),
      height: PagingPainter.heightFor,
      painter: PagingPainter.new,
      note: (_, s) => s.note,
      noteLines: 3,
      stepsPerSecond: .5,
    ),
    'pipeline' => _pipeline(PipelineModel.fromConfig(config)),
    'predictor' => _predictor(PredictorModel.fromConfig(config)),
    'tcp' => _tcp(TcpModel.fromConfig(config)),
    'trace' => _trace(TraceModel.fromConfig(config)),
    _ => Text('No view for "${widget.block.sim}".'),
  };

  Widget _trace(TraceModel m) => PlayerView<TraceModel, TraceState, void>(
    m,
    height: TracePainter.heightFor,
    painter: TracePainter.new,
    note: (_, s) => s.note,
    noteLines: m.longestNote > 88 ? 3 : 2,
    stepsPerSecond: .5,
  );

  Widget _cache(CacheModel m) {
    final lines = m.sets * m.ways;
    return PlayerView<CacheModel, CacheState, void>(
      m,
      height: CachePainter.heightFor,
      painter: CachePainter.new,
      note: (_, s) => s.note,
      noteLines: m.accesses.any((a) => a.write) ? 3 : 2,
      stepsPerSecond: m.matrix == null ? .6 : 3,
      settings: [
        if (m.controls.contains('order'))
          SimSetting('Visit', [
            ('by rows', (m) => m.byRows, (m) => m.inOrder(true)),
            ('by columns', (m) => !m.byRows, (m) => m.inOrder(false)),
          ]),
        if (m.controls.contains('ways'))
          SimSetting('Ways', [
            for (var w = 1; w <= lines; w *= 2)
              (w == lines ? '$w (full)' : '$w', (m) => m.ways == w, (m) => m.withWays(w)),
          ]),
      ],
    );
  }

  Widget _coherence(CoherenceModel m) => PlayerView<CoherenceModel, CoState, CoAction>(
    m,
    height: CoherencePainter.heightFor,
    painter: CoherencePainter.new,
    note: (_, s) => s.note,
    stepsPerSecond: .5,
    buttons: [for (final b in m.buttons) ('Core ${b.core} ${b.write ? 'writes' : 'reads'} ${b.name}', b)],
  );

  Widget _congestion(CongestionModel m) => PlayerView<CongestionModel, CwndState, CwndAction>(
    m,
    height: (_, scale) => CongestionPainter.heightFor(scale),
    painter: CongestionPainter.new,
    note: (_, s) => s.note,
    stepsPerSecond: 1.2,
    buttons: [
      if (m.controls.contains('loss')) ('Lose a packet', CwndAction.loss),
      if (m.controls.contains('timeout')) ('Timeout', CwndAction.timeout),
    ],
  );

  Widget _pipeline(PipelineModel m) {
    // Without forwarding it takes longer, and the columns should not jump.
    final columns = m.controls.isEmpty ? m.cycles : m.withForwarding(false).cycles;
    return PlayerView<PipelineModel, int, void>(
      m,
      height: PipelinePainter.heightFor,
      painter: (m, a, b, t, p, s) => PipelinePainter(m, a, b, t, p, s, columns),
      note: (m, c) => m.note(c),
      stepsPerSecond: .8,
      settings: [
        if (m.controls.contains('forwarding'))
          SimSetting('Forwarding', [
            ('on', (m) => m.forwarding, (m) => m.withForwarding(true)),
            ('off', (m) => !m.forwarding, (m) => m.withForwarding(false)),
          ]),
      ],
    );
  }

  Widget _predictor(PredictorModel m) => PlayerView<PredictorModel, PredictorState, void>(
    m,
    height: (_, scale) => PredictorPainter.heightFor(scale),
    painter: PredictorPainter.new,
    note: (_, s) => s.note,
    stepsPerSecond: .8,
    settings: [
      if (m.controls.contains('bits'))
        SimSetting('Memory', [
          ('1 bit', (m) => m.bits == 1, (m) => m.withBits(1)),
          ('2 bits', (m) => m.bits == 2, (m) => m.withBits(2)),
        ]),
    ],
  );

  Widget _tcp(TcpModel m) => PlayerView<TcpModel, TcpState, TcpAction>(
    m,
    height: (_, scale) => TcpPainter.heightFor(scale),
    painter: TcpPainter.new,
    note: (_, s) => s.note,
    stepsPerSecond: 2,
    buttons: [if (m.controls.contains('lose')) ('Lose the next packet', LoseNext())],
    settings: [
      if (m.controls.contains('window'))
        SimSetting('Window', [
          for (final w in const [1, 2, 4, 8]) ('$w', (m) => m.window == w, (m) => m.withWindow(w)),
        ]),
    ],
  );
}

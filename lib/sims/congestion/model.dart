import 'dart:math';

import '../../content/node.dart';
import '../../player/timeline.dart';

/// TCP Reno's congestion window, one round trip per step: double in slow
/// start, add one after that, halve on a loss, start over on a timeout.
class CwndState {
  const CwndState(this.history, this.ssthresh, this.note);

  /// The window in each round trip so far.
  final List<int> history;
  final int ssthresh;
  final String note;
  int get cwnd => history.last;
  int get round => history.length - 1;
}

enum CwndAction { loss, timeout }

class CongestionModel extends SimModel<CwndState, CwndAction> {
  CongestionModel({this.start = 1, this.ssthresh = 16, this.capacity, this.controls = const {}});

  factory CongestionModel.fromConfig(Node n) {
    const all = {'loss', 'timeout'};
    final controls = n.stringsOr('controls').toSet();
    for (final c in controls) {
      if (!all.contains(c)) n.fail('controls', '"$c" is not one of: ${all.join(', ')}');
    }
    final m = CongestionModel(
      start: n.integer('start', or: 1),
      ssthresh: n.integer('ssthresh', or: 16),
      capacity: n.raw('capacity') == null ? null : n.integer('capacity'),
      controls: controls,
    );
    if (m.start < 1) n.fail('start', 'should be 1 or more');
    if (m.ssthresh < 2) n.fail('ssthresh', 'should be 2 or more');
    return m;
  }

  final int start, ssthresh;

  /// What the network can carry. A window above it loses a packet.
  final int? capacity;
  final Set<String> controls;
  static const maxRounds = 40;

  @override
  CwndState get initial => CwndState([start], ssthresh, '');

  @override
  CwndState? auto(CwndState s) {
    if (s.round >= maxRounds) return null;
    if (capacity != null && s.cwnd > capacity!) return act(s, CwndAction.loss);
    if (s.cwnd < s.ssthresh) {
      final next = min(s.cwnd * 2, s.ssthresh);
      return CwndState(
        [...s.history, next],
        s.ssthresh,
        next == s.ssthresh
            ? 'The threshold of ${s.ssthresh} is reached. From here, one more per round trip.'
            : 'Slow start: every ACK allows one more, so the window doubles to $next.',
      );
    }
    return CwndState([...s.history, s.cwnd + 1], s.ssthresh, 'Congestion avoidance: one more, ${s.cwnd + 1}.');
  }

  @override
  CwndState act(CwndState s, CwndAction action) {
    final half = max(2, s.cwnd ~/ 2);
    return switch (action) {
      CwndAction.loss => CwndState([...s.history, half], half, 'A packet is lost. Cut the window in half, to $half.'),
      CwndAction.timeout => CwndState(
        [...s.history, 1],
        half,
        'Nothing came back at all. Start again from 1, and remember $half as the threshold.',
      ),
    };
  }
}

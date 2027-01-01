import 'dart:math';

import '../../content/node.dart';
import '../../player/timeline.dart';

/// A sliding window with cumulative acknowledgements, in ticks. A packet takes
/// [TcpModel.delay] ticks to cross.
///
/// Kept: the window, cumulative ACKs, fast retransmit after three duplicate
/// ACKs, the retransmission timer, a receive buffer that can fill up.
/// Left out: congestion control (the congestion simulation has that), SACK,
/// delayed ACKs, byte numbering.
class Flight {
  const Flight(this.n, this.sent, {this.lost = false, this.window = 0});

  /// Packet number, or for an ACK the next one wanted.
  final int n, sent, window;
  final bool lost;
}

class TcpState {
  const TcpState({
    required this.window,
    this.tick = 0,
    this.base = 1,
    this.next = 1,
    this.data = const [],
    this.acks = const [],
    this.got = const {},
    this.read = 0,
    this.rwnd = 1 << 20,
    this.dup = 0,
    this.sentAt = const {},
    this.loseNext = false,
    this.resent = 0,
    this.note = '',
  });

  final int window, tick;

  /// Oldest packet not yet acknowledged, and the next new one to send.
  final int base, next;
  final List<Flight> data, acks;
  final Set<int> got;

  /// How many the application has taken out of the receive buffer.
  final int read;

  /// The space the receiver last announced.
  final int rwnd;
  final int dup, resent;
  final Map<int, int> sentAt;
  final bool loseNext;
  final String note;
}

sealed class TcpAction {}

class LoseNext extends TcpAction {}

class TcpModel extends SimModel<TcpState, TcpAction> {
  TcpModel({
    this.packets = 10,
    this.window = 4,
    this.delay = 4,
    this.lose = const {},
    this.buffer,
    this.readEvery = 1,
    this.controls = const {},
  });

  factory TcpModel.fromConfig(Node n) {
    int range(String key, int or, int lo, int hi) {
      final v = n.integer(key, or: or);
      if (v < lo || v > hi) n.fail(key, 'should be from $lo to $hi');
      return v;
    }

    const all = {'lose', 'window'};
    final controls = n.stringsOr('controls').toSet();
    for (final c in controls) {
      if (!all.contains(c)) n.fail('controls', '"$c" is not one of: ${all.join(', ')}');
    }
    return TcpModel(
      packets: range('packets', 10, 1, 12),
      window: range('window', 4, 1, 12),
      delay: range('delay', 4, 2, 8),
      lose: {
        if (n.raw('lose') != null)
          for (final v in n.list('lose')) v is int ? v : n.fail('lose', 'should be packet numbers'),
      },
      buffer: n.raw('buffer') == null ? null : range('buffer', 4, 1, 12),
      readEvery: range('readEvery', 1, 1, 20),
      controls: controls,
    );
  }

  final int packets, window, delay, readEvery;

  /// Packets whose first copy disappears.
  final Set<int> lose;

  /// Room at the receiver. Null is plenty.
  final int? buffer;
  final Set<String> controls;

  /// Longer than a round trip.
  int get timeout => delay * 2 + 4;

  TcpModel withWindow(int w) => TcpModel(
    packets: packets,
    window: w,
    delay: delay,
    lose: lose,
    buffer: buffer,
    readEvery: readEvery,
    controls: controls,
  );

  @override
  TcpState get initial => TcpState(window: window, rwnd: buffer ?? 1 << 20);

  static int inOrder(Set<int> got) {
    var n = 0;
    while (got.contains(n + 1)) {
      n++;
    }
    return n;
  }

  @override
  TcpState act(TcpState s, TcpAction action) => TcpState(
    window: s.window,
    tick: s.tick,
    base: s.base,
    next: s.next,
    data: s.data,
    acks: s.acks,
    got: s.got,
    read: s.read,
    rwnd: s.rwnd,
    dup: s.dup,
    sentAt: s.sentAt,
    loseNext: true,
    resent: s.resent,
    note: 'The next packet sent will be lost.',
  );

  @override
  TcpState? auto(TcpState s) {
    if (s.base > packets) return null;
    final tick = s.tick + 1;
    var data = s.data, acks = s.acks;
    var got = s.got;
    var (base, next, dup, read, rwnd, resent, loseNext) = (s.base, s.next, s.dup, s.read, s.rwnd, s.resent, s.loseNext);
    final sentAt = {...s.sentAt};
    final notes = <String>[];
    int room(Set<int> g, int r) => buffer == null ? 1 << 20 : max(0, buffer! - (g.length - r));

    // The receiving side.
    final out = <Flight>[];
    for (final f in data.where((f) => !f.lost && tick - f.sent >= delay)) {
      final had = inOrder(got);
      got = {...got, f.n};
      final have = inOrder(got);
      out.add(Flight(have + 1, tick, window: room(got, read)));
      if (f.n > had + 1) {
        notes.add('${f.n} arrived, but ${had + 1} is missing. The receiver asks for ${had + 1} again.');
      } else if (have > f.n) {
        notes.add('The gap is filled. The receiver now has everything up to $have.');
      }
    }
    data = [
      for (final f in data)
        if (tick - f.sent < (f.lost ? delay / 2 : delay)) f,
    ];
    if (buffer != null && tick % readEvery == 0 && read < inOrder(got)) {
      final wasFull = room(got, read) == 0;
      read++;
      if (wasFull) {
        out.add(Flight(inOrder(got) + 1, tick, window: room(got, read)));
        notes.add('The application read one. The receiver announces room for 1.');
      }
    }

    // The sending side.
    int? again;
    for (final a in acks.where((a) => tick - a.sent >= delay)) {
      if (a.n > base) {
        base = a.n;
        dup = 0;
        if (base > packets) notes.add('All $packets are acknowledged, after $tick ticks.');
      } else if (a.n == base && a.window <= rwnd && base < next) {
        dup++;
        if (dup == 3) {
          again = base;
          notes.add('Three ACKs in a row still ask for $base. It must be lost, so send it again now.');
        }
      }
      rwnd = a.window;
    }
    acks = [
      for (final a in acks)
        if (tick - a.sent < delay) a,
      ...out,
    ];
    if (again == null && base < next && tick - (sentAt[base] ?? tick) >= timeout) {
      again = base;
      dup = 0;
      notes.add('No ACK for $base in time. The timer runs out and it is sent again.');
    }
    final limit = min(window, rwnd);
    if (again != null) {
      data = [...data, Flight(again, tick)];
      sentAt[again] = tick;
      resent++;
    } else if (next <= packets && next < base + limit) {
      final lost = loseNext || lose.contains(next);
      data = [...data, Flight(next, tick, lost: lost)];
      if (lost) notes.add('Packet $next is lost on the way.');
      loseNext = false;
      sentAt[next] = tick;
      next++;
      if (next == base + limit && next <= packets && s.tick < delay + window && notes.isEmpty) {
        notes.add('$limit sent and none acknowledged yet: the window is full, so the sender waits.');
      }
    } else if (next <= packets && rwnd == 0 && s.rwnd != 0) {
      notes.add('The receiver has no room left. The sender must stop.');
    }
    if (tick == 1 && notes.isEmpty) {
      notes.add('The window allows $limit packet${limit == 1 ? '' : 's'} on the way at once.');
    }
    return TcpState(
      window: window,
      tick: tick,
      base: base,
      next: next,
      data: data,
      acks: acks,
      got: got,
      read: read,
      rwnd: rwnd,
      dup: dup,
      sentAt: sentAt,
      loseNext: loseNext,
      resent: resent,
      note: notes.isEmpty ? '' : notes.last,
    );
  }
}

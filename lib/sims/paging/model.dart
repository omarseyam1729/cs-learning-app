import '../../content/node.dart';
import '../../player/timeline.dart';

/// Translating addresses with 4 KB pages: split, TLB, page walk, page fault.
class PageState {
  const PageState({
    this.step = 0,
    this.access = 0,
    this.phase = PagePhase.start,
    this.level = 0,
    this.tlb = const [],
    this.reads = 0,
    this.frame,
    this.filled = const {},
    this.note = '',
  });
  final int step;

  /// Which of the addresses we are on.
  final int access;
  final PagePhase phase;

  /// How many tables have been read for this address.
  final int level;

  /// (page, frame), most recently used first.
  final List<(int, int)> tlb;

  /// Reads of page tables in memory so far.
  final int reads;
  final int? frame;

  /// Pages that got their frame from a fault.
  final Map<int, int> filled;
  final String note;
}

enum PagePhase { start, split, tlb, walk, fault, done }

class PagingModel extends SimModel<PageState, void> {
  PagingModel(this.pages, this.faults, this.addresses, this.tlbSize, this.levels);

  factory PagingModel.fromConfig(Node n) {
    int hex(Object? v, String key) {
      final x = v is String && v.startsWith('0x') ? int.tryParse(v.substring(2), radix: 16) : null;
      return x ?? n.fail(key, '$v should be text such as "0x7f5bec50f000"');
    }

    Map<int, int> map(String key) {
      if (n.raw(key) == null) return const {};
      final c = n.child(key);
      return {for (final k in c.keys) hex(k, key): hex(c.raw(k), key)};
    }

    final levels = n.integer('levels', or: 4);
    if (levels < 1 || levels > 4) n.fail('levels', 'should be from 1 to 4');
    final m = PagingModel(
      map('pages'),
      map('faults'),
      [for (final a in n.list('addresses')) hex(a, 'addresses')],
      n.integer('tlb', or: 0),
      levels,
    );
    if (m.addresses.isEmpty) n.fail('addresses', 'needs at least one');
    for (final a in m.addresses) {
      if (a >= 1 << (12 + 9 * levels)) n.fail('addresses', '0x${a.toRadixString(16)} is too big for $levels levels');
      if (!m.pages.containsKey(a >> 12) && !m.faults.containsKey(a >> 12)) {
        n.fail('addresses', 'page 0x${(a >> 12).toRadixString(16)} is neither in "pages" nor in "faults"');
      }
    }
    return m;
  }

  /// Page number to frame number. [faults] are only filled in when touched.
  final Map<int, int> pages, faults;
  final List<int> addresses;
  final int tlbSize, levels;

  /// The index into the table of level [i], counted from the top, 0 first.
  int index(int address, int i) => (address >> (12 + 9 * (levels - 1 - i))) & 511;

  @override
  PageState get initial => const PageState();

  @override
  PageState act(PageState s, void action) => s;

  @override
  PageState? auto(PageState s) {
    PageState to(
      PagePhase phase,
      String note, {
      int? access,
      int? level,
      List<(int, int)>? tlb,
      int? reads,
      int? frame,
      Map<int, int>? filled,
    }) => PageState(
      step: s.step + 1,
      access: access ?? s.access,
      phase: phase,
      level: level ?? s.level,
      tlb: tlb ?? s.tlb,
      reads: reads ?? s.reads,
      frame: frame,
      filled: filled ?? s.filled,
      note: note,
    );
    final address = addresses[s.access];
    final page = address >> 12;
    String hex(int v) => '0x${v.toRadixString(16)}';
    PageState split(int access) => to(
      PagePhase.split,
      'Cut the address into $levels table ${levels == 1 ? 'number' : 'numbers'} and an offset.',
      access: access,
      level: 0,
    );
    PageState arrive(int frame, String how, List<(int, int)> tlb, {int? reads}) => to(
      PagePhase.done,
      '$how Add the offset, and the real address is ${hex(frame << 12 | address & 4095)}.',
      tlb: tlb,
      reads: reads,
      frame: frame,
    );
    List<(int, int)> remember(int frame) => tlbSize == 0
        ? const []
        : [
            (page, frame),
            for (final e in s.tlb)
              if (e.$1 != page) e,
          ].take(tlbSize).toList();
    switch (s.phase) {
      case PagePhase.start:
        return split(0);
      case PagePhase.split:
        if (tlbSize == 0) return _walk(s, to, page, address);
        final hit = s.tlb.where((e) => e.$1 == page).firstOrNull;
        if (hit != null) return arrive(hit.$2, 'TLB hit: no tables to read.', remember(hit.$2));
        return to(PagePhase.tlb, 'The TLB doesn’t know this page. The CPU has to walk the tables.');
      case PagePhase.tlb || PagePhase.fault:
        return _walk(s, to, page, address);
      case PagePhase.walk:
        if (s.level < levels) return _walk(s, to, page, address);
        final frame = pages[page] ?? s.filled[page];
        if (frame == null) {
          return to(
            PagePhase.fault,
            'The last entry is empty: a page fault. The kernel finds a free frame, fills in the entry, and the CPU tries again.',
            level: 0,
            filled: {...s.filled, page: faults[page]!},
          );
        }
        return arrive(frame, 'The last entry holds the frame.', remember(frame));
      case PagePhase.done:
        return s.access + 1 < addresses.length ? split(s.access + 1) : null;
    }
  }

  PageState _walk(
    PageState s,
    PageState Function(PagePhase, String, {int? level, int? reads}) to,
    int page,
    int address,
  ) {
    final l = s.level + 1;
    return to(
      PagePhase.walk,
      l == 1
          ? 'Read entry ${index(address, 0)} of the first table. It says where the next table is.'
          : 'Read entry ${index(address, l - 1)} of table $l.',
      level: l,
      reads: s.reads + 1,
    );
  }
}

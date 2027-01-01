import '../../content/node.dart';
import '../../player/timeline.dart';

/// A small cache with LRU replacement and write-back. Addresses are bytes.
class CacheLine {
  const CacheLine(this.tag, {this.dirty = false, this.used = 0});
  final int tag, used;
  final bool dirty;
}

class CacheState {
  const CacheState({
    this.step = 0,
    required this.sets,
    this.hits = 0,
    this.misses = 0,
    this.writebacks = 0,
    this.hit,
    this.way = 0,
    this.results = const [],
    this.note = '',
  });

  /// Accesses made so far.
  final int step;
  final List<List<CacheLine?>> sets;
  final int hits, misses, writebacks;

  /// About the latest access.
  final bool? hit;
  final int way;
  final List<bool> results;
  final String note;
}

class CacheAccess {
  const CacheAccess(this.address, this.write, [this.cell]);
  final int address;
  final bool write;

  /// (row, column) when the address is part of a matrix.
  final (int, int)? cell;
}

class CacheModel extends SimModel<CacheState, void> {
  CacheModel({
    required this.sets,
    required this.ways,
    required this.lineBytes,
    required this.accesses,
    required this.addressBits,
    this.matrix,
    this.byRows = true,
    this.controls = const {},
  });

  factory CacheModel.fromConfig(Node n) {
    int power(String key, int or) {
      final v = n.integer(key, or: or);
      if (v < 1 || v & (v - 1) != 0) n.fail(key, 'should be a power of two');
      return v;
    }

    const all = {'ways', 'order'};
    final controls = n.stringsOr('controls').toSet();
    for (final c in controls) {
      if (!all.contains(c)) n.fail('controls', '"$c" is not one of: ${all.join(', ')}');
    }
    final sets = power('sets', 4), ways = power('ways', 1), line = power('lineBytes', 4);
    if (n.raw('matrix') != null) {
      final m = n.child('matrix');
      final rows = m.integer('rows'), cols = m.integer('cols'), elem = m.integer('elementBytes', or: 4);
      final order = m.oneOf('order', {'rows', 'columns'}, or: 'rows');
      if (rows < 1 || cols < 1 || rows * cols > 128) m.fail('rows', 'a matrix may have up to 128 elements');
      m.done();
      return CacheModel.matrix(sets, ways, line, (rows, cols, elem), order == 'rows', controls);
    }
    if (controls.contains('order')) n.fail('controls', '"order" needs a matrix');
    final bits = n.integer('addressBits', or: 8);
    return CacheModel(
      sets: sets,
      ways: ways,
      lineBytes: line,
      addressBits: bits,
      controls: controls,
      accesses: [
        for (final a in n.list('accesses'))
          switch (a) {
            int v when v >= 0 && v < 1 << bits => CacheAccess(v, false),
            String s when s.startsWith('w') && int.tryParse(s.substring(1)) != null => CacheAccess(
              int.parse(s.substring(1)),
              true,
            ),
            _ => n.fail('accesses', '$a should be an address below ${1 << bits}, or "w12" to write to 12'),
          },
      ],
    );
  }

  factory CacheModel.matrix(int sets, int ways, int line, (int, int, int) m, bool byRows, Set<String> controls) {
    final (rows, cols, elem) = m;
    CacheAccess at(int r, int c) => CacheAccess((r * cols + c) * elem, false, (r, c));
    return CacheModel(
      sets: sets,
      ways: ways,
      lineBytes: line,
      addressBits: (rows * cols * elem - 1).bitLength,
      matrix: m,
      byRows: byRows,
      controls: controls,
      accesses: byRows
          ? [
              for (var r = 0; r < rows; r++)
                for (var c = 0; c < cols; c++) at(r, c),
            ]
          : [
              for (var c = 0; c < cols; c++)
                for (var r = 0; r < rows; r++) at(r, c),
            ],
    );
  }

  final int sets, ways, lineBytes, addressBits;
  final List<CacheAccess> accesses;

  /// Rows, columns, bytes per element.
  final (int, int, int)? matrix;
  final bool byRows;
  final Set<String> controls;

  /// The same number of lines, arranged with [w] in each set.
  CacheModel withWays(int w) => CacheModel(
    sets: sets * ways ~/ w,
    ways: w,
    lineBytes: lineBytes,
    accesses: accesses,
    addressBits: addressBits,
    matrix: matrix,
    byRows: byRows,
    controls: controls,
  );

  CacheModel inOrder(bool rows) => CacheModel.matrix(sets, ways, lineBytes, matrix!, rows, controls);

  int get offsetBits => lineBytes.bitLength - 1;
  int get indexBits => sets.bitLength - 1;
  int setOf(int a) => (a >> offsetBits) & (sets - 1);
  int tagOf(int a) => a >> (offsetBits + indexBits);

  @override
  CacheState get initial => CacheState(sets: [for (var i = 0; i < sets; i++) List.filled(ways, null)]);

  @override
  CacheState act(CacheState s, void action) => s;

  @override
  CacheState? auto(CacheState s) {
    if (s.step >= accesses.length) return null;
    final a = accesses[s.step];
    final set = setOf(a.address), tag = tagOf(a.address);
    final lines = [...s.sets[set]];
    var way = lines.indexWhere((l) => l?.tag == tag);
    final hit = way >= 0;
    var writebacks = s.writebacks;
    final where = sets == 1 ? 'The only set' : 'Set $set';
    String note;
    if (hit) {
      note = '$where holds this line: a hit.';
    } else {
      way = lines.indexWhere((l) => l == null);
      if (way >= 0) {
        note = '$where has no such line: a miss. Fetch $lineBytes bytes from memory.';
      } else {
        way = 0;
        for (var i = 1; i < ways; i++) {
          if (lines[i]!.used < lines[way]!.used) way = i;
        }
        final old = lines[way]!;
        note =
            'A miss, and ${ways == 1 ? 'the place is taken. The old line goes' : 'the set is full. The line unused for longest goes'}'
            '${old.dirty ? ', written back first' : ''}.';
        if (old.dirty) writebacks++;
      }
    }
    lines[way] = CacheLine(tag, dirty: a.write || (hit && lines[way]!.dirty), used: s.step + 1);
    if (a.write) note += ' The write stays in the cache, marked “changed”.';
    return CacheState(
      step: s.step + 1,
      sets: [for (final (i, l) in s.sets.indexed) i == set ? lines : l],
      hits: s.hits + (hit ? 1 : 0),
      misses: s.misses + (hit ? 0 : 1),
      writebacks: writebacks,
      hit: hit,
      way: way,
      results: [...s.results, hit],
      note: note,
    );
  }
}

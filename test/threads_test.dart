import 'package:cs_learning/content/node.dart';
import 'package:cs_learning/sims/threads/model.dart';
import 'package:flutter_test/flutter_test.dart';

ThreadLabModel lab(Map<String, Object?> config) => ThreadLabModel.fromConfig(Node(config, 'test', Issues()));

Map<String, Object?> thread(String name, List<String> code) => {'name': name, 'code': code};

Set<String> endings(ThreadLabModel m) {
  final e = m.explore();
  expect(e.complete, isTrue);
  return {for (final x in e.endings) x.label};
}

void main() {
  const inc = ['load r1, counter', 'add r1, 1', 'store counter, r1'];
  const locked = ['lock m', ...inc, 'unlock m'];

  final race = lab({
    'shared': {'counter': 7},
    'threads': [thread('A', inc), thread('B', inc)],
    'expect': 'counter == 9',
  });

  test('two unprotected increments of 7 can end at 8', () {
    // The table in level 6: load, load, add, add, store, store.
    var s = race.initial;
    for (final t in [0, 1, 0, 1, 0, 1]) {
      s = race.act(s, RunStep(t));
    }
    expect(s.finished, isTrue);
    expect(s.memory['counter'], 8);
    expect(endings(race), {'counter = 8', 'counter = 9'});
  });

  test('every ending can be replayed to what it promised', () {
    for (final e in race.explore().endings) {
      var s = race.initial;
      for (final a in e.path) {
        s = race.act(s, a);
      }
      expect(race.label(s), e.label);
      expect(e.good, e.label == 'counter = 9');
    }
  });

  test('a lock or an atomic leaves only the right ending', () {
    expect(
      endings(
        lab({
          'shared': {'counter': 7},
          'locks': ['m'],
          'threads': [thread('A', locked), thread('B', locked)],
        }),
      ),
      {'counter = 9'},
    );
    expect(
      endings(
        lab({
          'shared': {'counter': 7},
          'threads': [
            thread('A', ['atomic_add counter, 1']),
            thread('B', ['atomic_add counter, 1']),
          ],
        }),
      ),
      {'counter = 9'},
    );
  });

  ThreadLabModel twoLocks(List<String> first, List<String> second) => lab({
    'shared': {'total': 0},
    'locks': ['m', 'n'],
    'threads': [
      for (final (i, l) in [first, second].indexed)
        thread(['A', 'B'][i], [
          for (final x in l) 'lock $x',
          'atomic_add total, 1',
          for (final x in l.reversed) 'unlock $x',
        ]),
    ],
    'expect': 'total == 2',
  });

  test('locks in opposite order can deadlock in four steps, same order cannot', () {
    final m = twoLocks(['m', 'n'], ['n', 'm']);
    final dead = m.explore().endings.singleWhere((e) => e.deadlock);
    expect(dead.path.length, 4);
    expect(dead.good, isFalse);
    expect(endings(twoLocks(['m', 'n'], ['m', 'n'])), {'total = 2'});
  });

  ThreadLabModel litmus(String memory, {bool fence = false}) => lab({
    'shared': {'X': 0, 'Y': 0},
    'memory': memory,
    'threads': [
      thread('A', ['store X, 1', if (fence) 'fence', 'load r1, Y']),
      thread('B', ['store Y, 1', if (fence) 'fence', 'load r1, X']),
    ],
    'show': ['A.r1', 'B.r1'],
  });

  test('both cores read 0 on x86, unless there is a fence', () {
    const both = 'A.r1 = 0, B.r1 = 0';
    expect(endings(litmus('sc')), isNot(contains(both)));
    expect(endings(litmus('tso')), contains(both));
    expect(endings(litmus('arm')), contains(both));
    expect(endings(litmus('tso', fence: true)), isNot(contains(both)));
  });

  ThreadLabModel flag(String memory, String store) => lab({
    'shared': {'data': 0, 'ready': 0},
    'memory': memory,
    'threads': [
      thread('W', ['store data, 42', '$store ready, 1']),
      thread('R', ['again:', 'load.acq r1, ready', 'beq r1, 0, again', 'load r2, data']),
    ],
    'show': ['R.r2'],
  });

  test('data then flag: safe on x86, broken on ARM without a release store', () {
    expect(endings(flag('tso', 'store')), {'R.r2 = 42'});
    expect(endings(flag('arm', 'store')), {'R.r2 = 0', 'R.r2 = 42'});
    expect(endings(flag('arm', 'store.rel')), {'R.r2 = 42'});
  });

  test('a condition variable wakes the consumer with the lock held again', () {
    final m = lab({
      'shared': {'items': 0},
      'locks': ['m'],
      'threads': [
        thread('C', [
          'lock m',
          'check:',
          'load r1, items',
          'bne r1, 0, take',
          'wait ready, m',
          'jmp check',
          'take:',
          'sub r1, 1',
          'store items, r1',
          'unlock m',
        ]),
        thread('P', ['lock m', 'store items, 1', 'signal ready', 'unlock m']),
      ],
      'expect': 'items == 0 && C.r1 == 0',
    });
    final e = m.explore();
    expect(e.complete, isTrue);
    expect(e.endings.map((x) => (x.label, x.good)), [('items = 0', true)]);
  });

  test('mistakes in a program name the line', () {
    for (final (code, message) in [
      ('lod r1, counter', 'unknown instruction'),
      ('load r1', 'takes 2 values, found 1'),
      ('load r1, count', 'not listed in "shared"'),
      ('load x, counter', 'should be a register'),
      ('jmp nowhere', 'no label'),
    ]) {
      expect(
        () => lab({
          'shared': {'counter': 0},
          'threads': [
            thread('A', ['mov r1, 1', code]),
          ],
        }),
        throwsA(
          isA<ContentError>()
              .having((e) => e.where, 'where', contains('line 2'))
              .having((e) => e.message, 'message', contains(message)),
        ),
      );
    }
  });
}

import 'package:cs_learning/content/models.dart';
import 'package:cs_learning/content/node.dart';
import 'package:cs_learning/sims/checks.dart';
import 'package:cs_learning/sims/sim_view.dart';
import 'package:cs_learning/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One example of every simulation that JSON configures, after [steps] steps:
/// light, dark and with large text.
final gallery = <String, (String, int, Map<String, Object?>)>{
  'story_map': (
    'story',
    2,
    {
      'nodes': [
        {
          'id': 'pc',
          'label': 'Laptop',
          'icon': 'laptop',
          'at': [0, 0],
          'text': '10.0.0.5',
        },
        {
          'id': 'sw',
          'label': 'Switch',
          'icon': 'switch',
          'at': [1, 0],
          'color': 'amber',
          'text': ['port 1: ?', 'port 2: ?'],
        },
        {
          'id': 'srv',
          'label': 'Server',
          'icon': 'server',
          'at': [2, 0],
          'color': 'green',
          'text': '10.0.0.9',
        },
        {
          'id': 'tab',
          'label': 'Table',
          'at': [1, 1],
          'color': 'purple',
          'text': 'empty',
        },
      ],
      'links': [
        ['pc', 'sw'],
        ['sw', 'srv'],
        ['sw', 'tab'],
      ],
      'steps': [
        {
          'note': 'The laptop sends a frame.',
          'move': [
            {'from': 'pc', 'to': 'sw', 'label': 'frame'},
          ],
        },
        {
          'note': 'The switch learns where the laptop is, and passes the frame on.',
          'move': [
            {'from': 'sw', 'to': 'tab', 'label': 'laptop = port 1', 'color': 'purple'},
            {'from': 'sw', 'to': 'srv', 'label': 'frame'},
          ],
          'set': {'tab': 'laptop: port 1'},
          'mark': ['tab'],
        },
      ],
    },
  ),
  'story_ladder': (
    'story',
    3,
    {
      'layout': 'ladder',
      'nodes': [
        {'id': 'c', 'label': 'Client', 'icon': 'laptop', 'text': 'CLOSED'},
        {'id': 's', 'label': 'Server', 'icon': 'server', 'color': 'green', 'text': 'LISTEN'},
      ],
      'steps': [
        {
          'note': 'Hello, my numbers start at 1000.',
          'move': [
            {'from': 'c', 'to': 's', 'label': 'SYN seq=1000'},
          ],
          'set': {'c': 'SYN-SENT'},
        },
        {
          'note': 'Lost.',
          'move': [
            {'from': 's', 'to': 'c', 'label': 'SYN+ACK', 'color': 'blue', 'lost': true},
          ],
          'set': {'s': 'SYN-RECEIVED'},
        },
        {
          'note': 'Sent again.',
          'move': [
            {'from': 's', 'to': 's', 'label': 'waits 1 s', 'color': 'grey'},
            {'from': 's', 'to': 'c', 'label': 'SYN+ACK', 'color': 'blue'},
          ],
          'ask': [
            {
              'label': 'Answer',
              'steps': [
                {
                  'note': 'Done.',
                  'move': [
                    {'from': 'c', 'to': 's', 'label': 'ACK'},
                  ],
                },
              ],
            },
            {
              'label': 'Stay silent',
              'steps': [
                {'note': 'The server gives up.'},
              ],
            },
          ],
        },
      ],
    },
  ),
  'trace': (
    'trace',
    5,
    {
      'code': [
        'void grow(int* p) {',
        '  *p = 6;',
        '}',
        'int main() {',
        '  int* a = new int(5);',
        '  grow(a);',
        '  delete a;',
        '}',
      ],
      'steps': [
        {'line': 4, 'call': 'main'},
        {
          'line': 5,
          'vars': {'a': '->h'},
          'heap': {'h': 'int 5'},
        },
        {
          'line': 1,
          'call': 'grow',
          'vars': {'p': '->h'},
        },
        {
          'line': 2,
          'heap': {'h': 'int 6'},
          'out': 'six\n',
        },
        {
          'line': 7,
          'ret': true,
          'free': ['h'],
          'note': 'The memory is given back, but a still points there.',
        },
      ],
    },
  ),
  'tcp': (
    'tcp',
    9,
    {
      'packets': 10,
      'window': 4,
      'lose': [2],
      'controls': ['lose', 'window'],
    },
  ),
  'congestion': (
    'congestion',
    17,
    {
      'ssthresh': 16,
      'capacity': 24,
      'controls': ['loss', 'timeout'],
    },
  ),
  'paging': (
    'paging',
    5,
    {
      'addresses': ['0x7f5bec50f123', '0x7f5bec50f200'],
      'pages': {'0x7f5bec50f': '0x1a2b3'},
      'tlb': 2,
    },
  ),
  'cache': (
    'cache',
    6,
    {
      'sets': 4,
      'ways': 2,
      'lineBytes': 4,
      'addressBits': 6,
      'accesses': [0, 1, 'w16', 32, 33, 48, 2],
    },
  ),
  'cache_matrix': (
    'cache',
    12,
    {
      'sets': 4,
      'ways': 1,
      'lineBytes': 16,
      'matrix': {'rows': 8, 'cols': 8},
      'controls': ['order'],
    },
  ),
  'pipeline': (
    'pipeline',
    9,
    {
      'program': [
        'lw r1, 0(r2)',
        'add r3, r1, r4',
        {'code': 'beq r3, r5, end', 'mispredicted': true},
        'sub r6, r1, r2',
        'or r7, r6, r1',
        'add r8, r1, r1',
      ],
      'controls': ['forwarding'],
    },
  ),
  'coherence': (
    'coherence',
    2,
    {
      'line': ['a', 'b'],
      'script': ['0w a', '1w b'],
      'buttons': ['0w a', '1w b'],
    },
  ),
  'predictor': (
    'predictor',
    6,
    {
      'pattern': 'TTTNTTTN',
      'start': 3,
      'controls': ['bits'],
    },
  ),
  'bits': ('bits', 0, {'value': 200}),
  'bits_add': ('bits', 0, {'mode': 'add', 'value': 100, 'other': 50}),
  'bits_float': ('bits', 0, {'mode': 'float32', 'value': .1}),
  'bits_ipv4': ('bits', 0, {'mode': 'ipv4', 'address': '192.168.1.77', 'prefix': 26}),
  'logic': (
    'logic',
    0,
    {
      'inputs': ['A', 'B', 'C'],
      'gates': [
        {
          'id': 'x',
          'op': 'xor',
          'in': ['A', 'B'],
          'at': [1, 0],
        },
        {
          'id': 'a',
          'op': 'and',
          'in': ['A', 'B'],
          'at': [1, 2],
        },
        {
          'id': 's',
          'op': 'xor',
          'in': ['x', 'C'],
          'at': [2, 0],
        },
        {
          'id': 'b',
          'op': 'and',
          'in': ['x', 'C'],
          'at': [2, 1],
        },
        {
          'id': 'o',
          'op': 'or',
          'in': ['b', 'a'],
        },
      ],
      'outputs': {'Sum': 's', 'Carry': 'o'},
      'on': ['A', 'C'],
      'table': true,
    },
  ),
  'logic_latch': (
    'logic',
    0,
    {
      'inputs': ['R', 'S'],
      'gates': [
        {
          'id': 'q',
          'op': 'nor',
          'in': ['R', 'n'],
          'at': [1, 0],
        },
        {
          'id': 'n',
          'op': 'nor',
          'in': ['q', 'S'],
          'at': [1, 1],
        },
      ],
      'outputs': {'Q': 'q', 'not Q': 'n'},
      'on': ['q'],
    },
  ),
  'speedup': ('speedup', 0, {'parallel': 90, 'cores': 16}),
};

void main() {
  for (final MapEntry(key: name, value: (sim, steps, config)) in gallery.entries) {
    testWidgets(name, (t) async {
      final issues = Issues();
      final node = Node(config, name, issues);
      simChecks[sim]!(node);
      node.done();
      expect(issues.warnings, isEmpty);
      for (final (suffix, brightness, scale) in [
        ('', Brightness.light, 1.0),
        ('_dark', Brightness.dark, 1.0),
        ('_large', Brightness.light, 1.35),
      ]) {
        t.view
          ..physicalSize = const Size(360, 700) * 2
          ..devicePixelRatio = 2;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: appTheme(brightness),
            home: MediaQuery(
              data: MediaQueryData(size: const Size(360, 700), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(padding: const EdgeInsets.all(8), child: SimCard(SimBlock(sim, config))),
              ),
            ),
          ),
        );
        for (var i = 0; i < steps; i++) {
          await t.tap(find.byTooltip('One step forward'));
          // The last step is caught halfway.
          i == steps - 1 ? await t.pump(const Duration(milliseconds: 1)) : await t.pumpAndSettle();
        }
        if (steps > 0) await t.pump(const Duration(milliseconds: 150));
        if (suffix.isEmpty && steps > 0) {
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('images/sim_${name}_moving.png'));
        }
        await t.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('images/sim_$name$suffix.png'));
      }
    });
  }
}

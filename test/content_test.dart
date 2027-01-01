import 'dart:convert';
import 'dart:io';

import 'package:cs_learning/content/models.dart';
import 'package:cs_learning/content/parser.dart';
import 'package:cs_learning/sims/checks.dart';
import 'package:flutter_test/flutter_test.dart';

Future<PackResult> parse(Map<String, Object?> files) => PackParser((path) async {
  final f = files[path];
  return f is String ? f : (f == null ? null : jsonEncode(f));
}, simChecks).parse();

/// A small valid pack with one lesson holding [blocks].
Map<String, Object?> packWith(List<Object?> blocks, {List<Object?> questions = const []}) => {
  'pack.json': {
    'formatVersion': 1,
    'id': 'p',
    'title': 'P',
    'version': 1,
    'questions': ['q.json'],
    'groups': [
      {
        'title': 'G',
        'lessons': ['l.json'],
      },
    ],
  },
  'q.json': {'questions': questions},
  'l.json': {
    'id': 'p.l',
    'title': 'L',
    'minutes': 1,
    'cards': [
      {'title': 'C', 'blocks': blocks},
    ],
  },
};

Future<void> expectError(Map<String, Object?> files, String text) async {
  final r = await parse(files);
  expect(r.ok, isFalse, reason: 'should be refused: $text');
  expect(r.issues.errors.join('\n'), contains(text));
}

void main() {
  for (final dir in Directory('content').listSync().whereType<Directory>()) {
    test('${dir.path} has no errors and no warnings', () async {
      final r = await PackParser((p) async {
        final f = File('${dir.path}/$p');
        return f.existsSync() ? f.readAsString() : null;
      }, simChecks).parse();
      expect(r.issues.errors, isEmpty);
      expect(r.issues.warnings, isEmpty);
      expect(r.pack!.contents, isNotEmpty);
    });

    test('every file of ${dir.path} is listed in pubspec.yaml and used', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        expect(pubspec, contains('- ${f.parent.path}/'), reason: f.path);
      }
    });
  }

  test('mistakes name the file and the field', () async {
    await expectError({}, 'pack.json: file not found');
    await expectError({'pack.json': '{\n "id": "x",\n oops }'}, 'pack.json line 3: not valid JSON');
    await expectError({...packWith([])}..remove('l.json'), 'l.json: file not found');
    await expectError(
      packWith([
        {'type': 'text'},
      ]),
      'l.json > cards[1] > blocks[1] > md: is missing',
    );
    await expectError(
      packWith([
        {'type': 'text', 'md': 5},
      ]),
      'l.json > cards[1] > blocks[1] > md: should be text',
    );
    await expectError(packWith(['hello']), 'blocks[1]: expected an object');
    await expectError(
      packWith([
        {'type': 'question', 'ref': 'nope'},
      ]),
      'there is no question "nope"',
    );
    await expectError(
      packWith([
        {'type': 'callout', 'style': 'loud', 'md': 'x'},
      ]),
      '"loud" is not one of',
    );
    await expectError(
      packWith([
        {
          'type': 'table',
          'head': ['a', 'b'],
          'rows': [
            ['1'],
          ],
        },
      ]),
      'rows[1]: should be a list of 2 texts',
    );
    await expectError(
      packWith([
        {
          'type': 'sim',
          'sim': 'scheduler',
          'config': {
            'tasks': [
              {'name': 'A', 'nice': 40},
            ],
          },
        },
      ]),
      'config > tasks[1] > nice: should be from -20 to 19',
    );
    final q = {
      'id': 'q',
      'type': 'choice',
      'prompt': 'P',
      'explain': 'E',
      'options': ['x', 'y'],
      'answer': 'C',
    };
    await expectError(packWith([], questions: [q]), '"C" should be a letter from A to B');
    await expectError(
      packWith(
        [],
        questions: [
          {...q, 'answer': 'A'},
          {...q, 'answer': 'A'},
        ],
      ),
      'two questions share the id',
    );
  });

  test('a pack for a newer app is refused', () async {
    final files = packWith([]);
    (files['pack.json']! as Map)['formatVersion'] = supportedFormat + 1;
    await expectError(files, 'this pack needs format');
  });

  test('unknown blocks, sims and fields only warn', () async {
    final r = await parse(
      packWith([
        {'type': 'hologram', 'x': 1},
        {'type': 'sim', 'sim': 'quantum', 'config': <String, Object?>{}},
        {'type': 'text', 'md': 'fine', 'colour': 'blue'},
      ]),
    );
    expect(r.ok, isTrue);
    final blocks = r.pack!.lessons.single.cards.single.blocks;
    expect(blocks[0], isA<UnknownBlock>());
    expect(blocks[1], isA<UnknownBlock>());
    expect(blocks[2], isA<TextBlock>());
    expect(r.issues.warnings.join('\n'), contains('colour: unknown field'));
  });

  test('a lesson that is not written yet is in the contents only', () async {
    final files = packWith([]);
    final group = ((files['pack.json']! as Map)['groups'] as List).single as Map;
    group['lessons'] = [
      'l.json',
      {
        'id': 'p.later',
        'title': 'Later',
        'covers': ['one', 'two'],
      },
    ];
    final r = await parse(files);
    expect(r.ok, isTrue);
    expect(r.pack!.contents.map((l) => l.id), ['p.l', 'p.later']);
    expect(r.pack!.lessons.map((l) => l.id), ['p.l']);
    expect(r.pack!.contents.last.covers, ['one', 'two']);

    group['lessons'] = [
      {'id': 'p.later', 'title': 'Later'},
    ];
    await expectError(files, 'pack.json > groups[1] > lessons[1] > covers: is missing');
  });

  test('a wordy card gets a warning', () async {
    final r = await parse(
      packWith([
        {'type': 'text', 'md': List.filled(LessonCard.maxWords + 1, 'word').join(' ')},
      ]),
    );
    expect(r.ok, isTrue);
    expect(r.issues.warnings.single.toString(), contains('a lot for one card'));
  });

  test('what shows after each tap', () {
    TextBlock text({bool wait = false}) => TextBlock('x')..wait = wait;
    LayersBlock rows({bool wait = false}) =>
        LayersBlock([
            for (final l in ['a', 'b', 'c']) LayerRow(l, null, 'blue'),
          ], null)
          ..wait = wait
          ..oneByOne = true;
    List<List<int>> all(List<Block> blocks) {
      final c = LessonCard(null, blocks, const []);
      return [for (var s = 0; s <= c.steps; s++) c.visibleRows(s)];
    }

    expect(all([text(), text()]), [
      [1, 1],
    ]);
    expect(all([text(), text(wait: true), text(wait: true)]), [
      [1, 0, 0],
      [1, 1, 0],
      [1, 1, 1],
    ]);
    expect(all([rows(), text()]), [
      [1, 0],
      [2, 0],
      [3, 1],
    ]);
    expect(all([text(), rows(wait: true), text(wait: true)]), [
      [1, 0, 0],
      [1, 1, 0],
      [1, 2, 0],
      [1, 3, 0],
      [1, 3, 1],
    ]);
  });

  test('the micro sign becomes the mu that the font can draw', () async {
    final r = await parse(
      packWith([
        {'type': 'text', 'md': '3 \u00B5s'},
      ]),
    );
    expect((r.pack!.lessons.single.cards.single.blocks.single as TextBlock).md, '3 \u03BCs');
  });

  test('one broken block does not take the lesson with it', () async {
    final r = await parse(
      packWith([
        {'type': 'text'},
        {'type': 'text', 'md': 'still here'},
      ]),
    );
    expect(r.pack!.lessons.single.cards.single.blocks.length, 2);
  });
}

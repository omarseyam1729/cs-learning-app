import 'package:material_ui/material_ui.dart';

import '../../ui/md.dart';
import '../../ui/theme.dart';
import 'model.dart';

/// Bits to tap. Everything they mean is worked out again at once.
class BitsView extends StatefulWidget {
  const BitsView(this.model, {super.key});
  final BitsModel model;

  @override
  State<BitsView> createState() => _BitsViewState();
}

class _BitsViewState extends State<BitsView> {
  late int a = widget.model.value, b = widget.model.other, prefix = widget.model.prefix;
  BitsModel get m => widget.model;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: switch (m.mode) {
      BitsMode.integer => _integer(context),
      BitsMode.add => _add(context),
      BitsMode.float32 => _float(context),
      BitsMode.ipv4 => _ipv4(context),
    },
  );

  /// One row of eight or fewer. [tone] colours each bit.
  Widget _row(
    BuildContext context,
    int value,
    int high,
    int low, {
    required Tone Function(int bit) tone,
    ValueChanged<int>? flip,
    bool weights = false,
    double height = 46,
  }) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        for (var i = high; i >= low; i--)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Column(
                children: [
                  if (weights) FittedBox(child: Text('${1 << i}', style: text.bodySmall!.copyWith(fontSize: 12))),
                  Semantics(
                    button: flip != null,
                    label: 'bit $i is ${value >> i & 1}',
                    excludeSemantics: true,
                    child: Material(
                      color: value >> i & 1 == 1 ? tone(i).solid : tone(i).soft,
                      borderRadius: BorderRadius.circular(7),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(7),
                        onTap: flip == null ? null : () => flip(value ^ 1 << i),
                        child: SizedBox(
                          height: height,
                          width: double.infinity,
                          child: Center(
                            child: FittedBox(
                              child: Text(
                                '${value >> i & 1}',
                                style: text.titleMedium!.copyWith(
                                  fontFamily: monoFont,
                                  fontWeight: FontWeight.w700,
                                  color: value >> i & 1 == 1 ? Colors.white : p.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _fact(BuildContext context, String name, String value, {Tone? tone}) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(name, style: text.bodyMedium),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: text.titleMedium!.copyWith(fontFamily: monoFont, fontWeight: FontWeight.w700, color: tone?.text),
            ),
          ),
        ],
      ),
    );
  }

  String _minus(int v) => '$v'.replaceFirst('-', '−');
  String _hex(int v) => '0x${v.toRadixString(16).toUpperCase().padLeft(m.bits ~/ 4, '0')}';

  List<Widget> _integer(BuildContext context) {
    final p = Palette.of(context);
    final n = m.bits;
    Tone tone(int i) => p.tone(m.show.contains('signed') && i == n - 1 ? 'red' : 'blue');
    return [
      for (var high = n - 1; high > 0; high -= 8)
        _row(
          context,
          a,
          high,
          high - 7 < 0 ? 0 : high - 7,
          tone: tone,
          weights: n <= 8,
          flip: (v) => setState(() => a = v),
        ),
      const SizedBox(height: 10),
      if (m.show.contains('unsigned')) _fact(context, 'Unsigned', '$a'),
      if (m.show.contains('signed'))
        _fact(context, 'Two’s complement', _minus(BitsModel.signed(a, n)), tone: p.tone('red')),
      if (m.show.contains('hex')) _fact(context, 'Hexadecimal', _hex(a)),
    ];
  }

  List<Widget> _add(BuildContext context) {
    final p = Palette.of(context);
    final n = m.bits, mask = (1 << n) - 1;
    final sum = a + b, r = sum & mask;
    final sa = BitsModel.signed(a, n), sb = BitsModel.signed(b, n), sr = BitsModel.signed(r, n);
    final carry = sum > mask, overflow = sa + sb != sr;
    final text = Theme.of(context).textTheme;
    Widget line(String sign, int v, String tone, ValueChanged<int>? flip) => Row(
      children: [
        SizedBox(width: 20, child: Text(sign, style: text.titleLarge)),
        Expanded(
          child: _row(context, v, n - 1, 0, tone: (_) => p.tone(tone), flip: flip, height: 38),
        ),
      ],
    );
    return [
      line('', a, 'blue', (v) => setState(() => a = v)),
      line('+', b, 'purple', (v) => setState(() => b = v)),
      Divider(height: 10, color: p.ink),
      line('=', r, 'green', null),
      const SizedBox(height: 8),
      _fact(context, 'Unsigned', '$a + $b = $r', tone: carry ? p.bad : null),
      _fact(
        context,
        'Signed',
        '${_minus(sa)} + ${sb < 0 ? '(${_minus(sb)})' : sb} = ${_minus(sr)}',
        tone: overflow ? p.bad : null,
      ),
      _fact(context, 'Carry flag', carry ? '1, unsigned is wrong' : '0', tone: carry ? p.bad : null),
      _fact(context, 'Overflow flag', overflow ? '1, signed is wrong' : '0', tone: overflow ? p.bad : null),
    ];
  }

  List<Widget> _float(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    Tone tone(int i) => p.tone(i == 31 ? 'red' : (i >= 23 ? 'amber' : 'blue'));
    return [
      for (final high in [31, 23, 15, 7])
        _row(context, a, high, high - 7, tone: tone, height: 36, flip: (v) => setState(() => a = v)),
      const SizedBox(height: 6),
      Text.rich(
        TextSpan(
          children: [
            for (final (word, t) in [('sign   ', 'red'), ('exponent   ', 'amber'), ('fraction', 'blue')])
              TextSpan(
                text: word,
                style: TextStyle(color: p.tone(t).text, fontWeight: FontWeight.w700),
              ),
          ],
        ),
        style: text.bodyMedium,
      ),
      const SizedBox(height: 6),
      Text(BitsModel.floatText(a), style: text.headlineMedium!.copyWith(fontFamily: monoFont, fontSize: 24)),
      const SizedBox(height: 2),
      Text.rich(Md.inline(BitsModel.floatParts(a), text.bodyLarge!.copyWith(color: p.muted), p)),
    ];
  }

  List<Widget> _ipv4(BuildContext context) {
    final p = Palette.of(context);
    final mask = BitsModel.mask(prefix), network = a & mask, last = network | ~mask & 0xFFFFFFFF;
    final size = 1 << (32 - prefix);
    Tone tone(int i) => p.tone(31 - i < prefix ? 'blue' : 'amber');
    return [
      for (final high in [31, 23, 15, 7])
        Row(
          children: [
            SizedBox(
              width: 40,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('${a >> (high - 7) & 255}', style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            Expanded(
              child: _row(context, a, high, high - 7, tone: tone, height: 27, flip: (v) => setState(() => a = v)),
            ),
          ],
        ),
      Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              '/$prefix',
              style: Theme.of(context).textTheme.titleLarge!.copyWith(color: p.tone('blue').text),
            ),
          ),
          Expanded(
            child: Slider(
              value: prefix.toDouble(),
              min: 8,
              max: 32,
              divisions: 24,
              onChanged: (v) => setState(() => prefix = v.round()),
              semanticFormatterCallback: (v) => 'prefix ${v.round()}',
            ),
          ),
        ],
      ),
      _fact(context, 'Mask', BitsModel.ip(mask), tone: p.tone('blue')),
      _fact(context, 'Network', BitsModel.ip(network)),
      _fact(context, 'Broadcast', BitsModel.ip(last)),
      _fact(context, 'For devices', prefix >= 31 ? '$size' : '$size − 2 = ${size - 2}'),
    ];
  }
}

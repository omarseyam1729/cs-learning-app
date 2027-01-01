import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';

class SpeedupView extends StatefulWidget {
  const SpeedupView(this.model, {super.key});
  final SpeedupModel model;

  @override
  State<SpeedupView> createState() => _SpeedupViewState();
}

class _SpeedupViewState extends State<SpeedupView> {
  late double percent = widget.model.parallel.toDouble();
  late int cores = widget.model.cores;

  static String _x(double v) => v >= 20 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    final text = Theme.of(context).textTheme;
    final scale = Pen.scaleOf(context);
    final limit = m.limit(percent);
    final speed = '${_x(m.at(cores, percent))}× faster on $cores ${cores == 1 ? 'core' : 'cores'}';
    Widget slider(String label, double v, double lo, double hi, int steps, ValueChanged<double> f) => Row(
      children: [
        SizedBox(width: 118, child: Text(label, style: text.bodyMedium)),
        Expanded(
          child: Slider(
            value: v,
            min: lo,
            max: hi,
            divisions: steps,
            onChanged: f,
            semanticFormatterCallback: (_) => label,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: speed,
          child: SizedBox(
            height: 190 * scale,
            child: CustomPaint(painter: SpeedupPainter(m, percent, cores, Palette.of(context), scale)),
          ),
        ),
        const SizedBox(height: 8),
        Text(speed, style: text.titleLarge),
        Text(
          limit == null
              ? (m.law == 'amdahl' ? 'Nothing holds it back.' : 'The work grows with the cores.')
              : 'Even with endless cores: ${_x(limit)}×',
          style: text.bodyMedium!.copyWith(color: Palette.of(context).muted),
        ),
        slider('${percent.round()}% parallel', percent, 50, 100, 50, (v) => setState(() => percent = v)),
        slider(
          '$cores ${cores == 1 ? 'core' : 'cores'}',
          log(cores) / ln2,
          0,
          6,
          6,
          (v) => setState(() => cores = 1 << v.round()),
        ),
      ],
    );
  }
}

class SpeedupPainter extends CustomPainter {
  SpeedupPainter(this.model, this.percent, this.cores, this.palette, this.scale);
  final SpeedupModel model;
  final double percent, scale;
  final int cores;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Pen(canvas, palette, scale);
    const top = SpeedupModel.maxCores;
    final left = 26 * scale, bottom = size.height - 20 * scale, right = size.width - 8, high = 20 * scale;
    // Both axes double at every line, so a perfect speedup is a straight line.
    Offset at(double c, double v) =>
        Offset(left + (right - left) * log(c) / log(top), bottom - (bottom - high) * log(max(v, 1)) / log(top));
    for (var c = 1; c <= top; c *= 2) {
      final p = at(c.toDouble(), c.toDouble());
      canvas.drawLine(Offset(left, p.dy), Offset(right, p.dy), Paint()..color = palette.line);
      pen.text('$c×', Offset(left - 4, p.dy), align: Alignment.centerRight, size: 10.5, color: palette.muted);
      pen.text('$c', Offset(p.dx, bottom + 10 * scale), align: Alignment.center, size: 10.5, color: palette.muted);
    }
    pen.text('speedup', Offset(0, 7 * scale), size: 11.5, color: palette.muted);
    pen.text(
      'cores',
      Offset(right, bottom - 9 * scale),
      align: Alignment.centerRight,
      size: 11.5,
      color: palette.muted,
    );
    canvas.drawLine(
      at(1, 1),
      at(top.toDouble(), top.toDouble()),
      Paint()
        ..color = palette.muted.withValues(alpha: .6)
        ..strokeWidth = 1.5,
    );
    final path = Path();
    for (var i = 0; i <= 60; i++) {
      final c = pow(top, i / 60).toDouble();
      final p = percent / 100;
      final p0 = at(c, model.law == 'amdahl' ? 1 / (1 - p + p / c) : 1 - p + p * c);
      i == 0 ? path.moveTo(p0.dx, p0.dy) : path.lineTo(p0.dx, p0.dy);
    }
    final blue = palette.tone('blue').text;
    canvas.drawPath(
      path,
      Paint()
        ..color = blue
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(at(cores.toDouble(), model.at(cores, percent)), 6.5, Paint()..color = blue);
    pen.text('perfect', at(20, 27), align: Alignment.bottomRight, size: 11.5, color: palette.muted);
  }

  @override
  bool shouldRepaint(SpeedupPainter o) => true;
}

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Small helpers shared by the simulation painters.
class Pen {
  Pen(this.canvas, this.p, this.scale);
  final Canvas canvas;
  final Palette p;

  /// The reader's text size, held to a range the drawings can take.
  final double scale;

  static double scaleOf(BuildContext c) => MediaQuery.textScalerOf(c).scale(1).clamp(.9, 1.35);

  TextPainter layout(String s, {double size = 12, Color? color, bool bold = false, bool mono = false, double? width}) =>
      TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: mono ? monoFont : 'Atkinson',
            fontSize: size * scale,
            color: color ?? p.ink,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            height: 1.15,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: max(0, width ?? double.infinity));

  /// The largest size up to [size] at which [s] is no wider than [width].
  double fit(String s, double width, {double size = 12, bool bold = false, bool mono = false}) {
    final t = layout(s, size: size, bold: bold, mono: mono);
    final w = t.width;
    t.dispose();
    return w <= width ? size : max(6.5 / scale, size * width / w * .99);
  }

  /// [align] is the point of the text box that lands on [at]. Text wider than
  /// [width] is drawn smaller.
  Rect text(
    String s,
    Offset at, {
    Alignment align = Alignment.centerLeft,
    double size = 12,
    Color? color,
    bool bold = false,
    bool mono = false,
    double? width,
  }) {
    if (width != null) size = fit(s, width, size: size, bold: bold, mono: mono);
    final t = layout(s, size: size, color: color, bold: bold, mono: mono, width: width);
    final pos = at - align.alongSize(t.size);
    t.paint(canvas, pos);
    final r = pos & t.size;
    t.dispose();
    return r;
  }

  void box(Rect r, {Color? fill, Color? border, double radius = 6, double stroke = 1.2}) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
    if (fill != null) canvas.drawRRect(rr, Paint()..color = fill);
    if (border != null) {
      canvas.drawRRect(
        rr,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }
  }

  void arrow(Offset a, Offset b, {Color? color, double width = 1.4}) {
    final paint = Paint()
      ..color = color ?? p.muted
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(a, b, paint);
    final d = (b - a).direction;
    const size = 7.0;
    canvas.drawPath(
      Path()
        ..moveTo(b.dx, b.dy)
        ..lineTo(b.dx - size * cos(d - .45), b.dy - size * sin(d - .45))
        ..lineTo(b.dx - size * cos(d + .45), b.dy - size * sin(d + .45))
        ..close(),
      paint..style = PaintingStyle.fill,
    );
  }

  /// Lost, or thrown away.
  void cross(Offset c, {double r = 6}) {
    final paint = Paint()
      ..color = p.bad.text
      ..strokeWidth = r * .55
      ..strokeCap = StrokeCap.round;
    final d = r * scale;
    canvas.drawLine(c - Offset(d, d), c + Offset(d, d), paint);
    canvas.drawLine(c + Offset(d, -d), c + Offset(-d, d), paint);
  }

  void token(Offset c, String s, Color color, {double r = 11, double size = 12}) {
    canvas.drawCircle(c, r, Paint()..color = color);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = p.page
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    text(s, c, align: Alignment.center, size: size, color: Colors.white, bold: true);
  }
}

/// Starts and stops gently.
double ease(double t) => Curves.easeInOutCubic.transform(t.clamp(0, 1));

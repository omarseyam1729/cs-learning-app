import 'package:material_ui/material_ui.dart';

const monoFont = 'AtkinsonMono';

/// One named colour: a strong shade, a pale one for backgrounds, and a shade
/// for text on the page.
class Tone {
  const Tone(this.solid, this.soft, this.text);
  final Color solid, soft, text;
}

/// The colours of the OS guide, with a dark version.
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.page,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.outputBg,
    required this.outputInk,
    required this.tones,
    required this.tasks,
  });

  final Color page, card, ink, muted, line, outputBg, outputInk;
  final Map<String, Tone> tones;

  /// Told apart by letter as well as by colour.
  final List<Color> tasks;

  Tone tone(String? name) => tones[name] ?? tones['grey']!;
  Tone get good => tone('green');
  Tone get bad => tone('red');

  static Palette of(BuildContext c) => Theme.of(c).extension<Palette>()!;

  static const light = Palette(
    page: Color(0xFFFFFFFF),
    card: Color(0xFFF6F7F9),
    ink: Color(0xFF16181D),
    muted: Color(0xFF5C626D),
    line: Color(0xFFE3E5EA),
    outputBg: Color(0xFF16181D),
    outputInk: Color(0xFFE9EBEF),
    tones: {
      'green': Tone(Color(0xFF0B7466), Color(0xFFD9ECE8), Color(0xFF0B7466)),
      'blue': Tone(Color(0xFF2B4C9B), Color(0xFFDDE3F2), Color(0xFF2B4C9B)),
      'red': Tone(Color(0xFFA63A1E), Color(0xFFF0DAD3), Color(0xFFA63A1E)),
      'grey': Tone(Color(0xFF4A4F59), Color(0xFFE3E5EA), Color(0xFF4A4F59)),
      'amber': Tone(Color(0xFF855A00), Color(0xFFF7EBCF), Color(0xFF855A00)),
      'purple': Tone(Color(0xFF6A3FA0), Color(0xFFEAE0F5), Color(0xFF6A3FA0)),
    },
    tasks: [
      Color(0xFF2B4C9B), Color(0xFFA63A1E), Color(0xFF0B7466), //
      Color(0xFF855A00), Color(0xFF6A3FA0), Color(0xFF4A4F59),
    ],
  );

  static const dark = Palette(
    page: Color(0xFF121418),
    card: Color(0xFF1C1F26),
    ink: Color(0xFFECEEF2),
    muted: Color(0xFFA3A9B5),
    line: Color(0xFF31353F),
    outputBg: Color(0xFF08090B),
    outputInk: Color(0xFFE2E5EA),
    tones: {
      'green': Tone(Color(0xFF0E7A6B), Color(0xFF15332F), Color(0xFF6FCDBD)),
      'blue': Tone(Color(0xFF3A5DB0), Color(0xFF1E2A48), Color(0xFF9DB5F2)),
      'red': Tone(Color(0xFFB04425), Color(0xFF43231A), Color(0xFFF0A48E)),
      'grey': Tone(Color(0xFF565C68), Color(0xFF2A2E37), Color(0xFFC1C6D0)),
      'amber': Tone(Color(0xFF8A6210), Color(0xFF3A2E12), Color(0xFFE3BE6B)),
      'purple': Tone(Color(0xFF7A50B0), Color(0xFF322545), Color(0xFFCBAEF0)),
    },
    tasks: [
      Color(0xFF4A6FC8), Color(0xFFC4573A), Color(0xFF14897A), //
      Color(0xFF9C7118), Color(0xFF8A60C2), Color(0xFF6B7280),
    ],
  );

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < .5 || other == null ? this : other;
}

ThemeData appTheme(Brightness b) {
  final p = b == Brightness.light ? Palette.light : Palette.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: p.tone('blue').solid,
    brightness: b,
  ).copyWith(primary: p.tone('blue').text, surface: p.page, onSurface: p.ink, outline: p.muted);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: p.page,
    fontFamily: 'Atkinson',
    extensions: [p],
    appBarTheme: AppBarTheme(backgroundColor: p.page, foregroundColor: p.ink, elevation: 0, scrolledUnderElevation: 0),
    textTheme: TextTheme(
      displaySmall: TextStyle(
        fontSize: 38,
        height: 1.08,
        fontWeight: FontWeight.w700,
        color: p.ink,
        letterSpacing: -.5,
      ),
      headlineMedium: TextStyle(
        fontSize: 29,
        height: 1.12,
        fontWeight: FontWeight.w700,
        color: p.ink,
        letterSpacing: -.3,
      ),
      titleLarge: TextStyle(fontSize: 21, height: 1.25, fontWeight: FontWeight.w700, color: p.ink),
      titleMedium: TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w600, color: p.ink),
      bodyLarge: TextStyle(fontSize: 17, height: 1.5, color: p.ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.45, color: p.ink),
      bodySmall: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
      labelLarge: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    ),
  );
}

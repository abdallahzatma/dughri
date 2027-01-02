import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'core.dart';

class Brand {
  static const cobalt = Color(0xFF2436D6);
  static const saffron = Color(0xFFFFC43D);
  static const ink = Color(0xFF101437);
  static const ice = Color(0xFFF3F5FD);
}

/// Colors that change between light and dark.
class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.text,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.ok,
    required this.bad,
    required this.warn,
    required this.warnBg,
  });
  final Color bg, surface, surface2, text, muted, line, accent, onAccent, ok, bad, warn, warnBg;

  static const light = Tones(
    bg: Brand.ice,
    surface: Colors.white,
    surface2: Color(0xFFE8EBFA),
    text: Brand.ink,
    muted: Color(0xFF565C80),
    line: Color(0xFFD5DAF3),
    accent: Brand.cobalt,
    onAccent: Colors.white,
    ok: Color(0xFF0B7A62),
    bad: Color(0xFFB4232C),
    warn: Color(0xFF7A5200),
    warnBg: Color(0xFFFFF0CC),
  );
  static const dark = Tones(
    bg: Color(0xFF0B0E28),
    surface: Color(0xFF161B45),
    surface2: Color(0xFF20265A),
    text: Color(0xFFEEF0FF),
    muted: Color(0xFFA9AFD8),
    line: Color(0xFF2D3470),
    accent: Color(0xFF8C9BFF),
    onAccent: Color(0xFF0B0E28),
    ok: Color(0xFF4FD8B8),
    bad: Color(0xFFFF8A90),
    warn: Color(0xFFFFD675),
    warnBg: Color(0xFF3A2E12),
  );

  @override
  Tones copyWith() => this;
  @override
  Tones lerp(Tones? other, double t) => t < .5 || other == null ? this : other;
}

extension TonesOf on BuildContext {
  Tones get tones => Theme.of(this).extension<Tones>()!;
}

ThemeData themeFor(Tones t, Brightness b) => ThemeData(
  brightness: b,
  fontFamily: 'Alexandria',
  // Alexandria has no shekel sign; Android's own font supplies it.
  fontFamilyFallback: const ['Roboto'],
  scaffoldBackgroundColor: t.bg,
  colorScheme: ColorScheme.fromSeed(seedColor: Brand.cobalt, brightness: b).copyWith(
    primary: t.accent,
    onPrimary: t.onAccent,
    surface: t.surface,
    onSurface: t.text,
    onSurfaceVariant: t.muted,
    outline: t.line,
    outlineVariant: t.line,
    error: t.bad,
  ),
  extensions: [t],
  appBarTheme: AppBarTheme(backgroundColor: t.bg, foregroundColor: t.text, surfaceTintColor: Colors.transparent),
  bottomSheetTheme: BottomSheetThemeData(backgroundColor: t.bg, surfaceTintColor: Colors.transparent),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: t.surface,
    indicatorColor: Brand.saffron,
    iconTheme: WidgetStateProperty.resolveWith(
      (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Brand.ink : t.muted),
    ),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (s) =>
          TextStyle(fontFamily: 'Alexandria', fontSize: 12, color: s.contains(WidgetState.selected) ? t.text : t.muted),
    ),
  ),
  segmentedButtonTheme: SegmentedButtonThemeData(
    style: SegmentedButton.styleFrom(
      backgroundColor: t.surface,
      foregroundColor: t.text,
      selectedBackgroundColor: t.accent,
      selectedForegroundColor: t.onAccent,
      side: BorderSide(color: t.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(fontFamily: 'Alexandria', fontSize: 14, fontWeight: FontWeight.w700),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: t.surface,
    hintStyle: TextStyle(color: t.muted, fontWeight: FontWeight.w400),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: t.line),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: t.line),
    ),
  ),
);

/// The mark: a dal drawn in one stroke, with a coin travelling along it.
/// [progress] draws the stroke and then rolls the coin in.
class DalMark extends CustomPainter {
  const DalMark({this.progress = 1, this.stroke = Colors.white});
  final double progress;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final path = Path()
      ..moveTo(57, 17)
      ..cubicTo(71, 31, 80, 46, 80, 59)
      ..cubicTo(80, 70, 73, 76, 62, 76)
      ..lineTo(20, 76);
    final drawn = (progress / .65).clamp(0.0, 1.0);
    final PathMetric m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * drawn),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 17
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = stroke,
    );
    final coin = ((progress - .65) / .35).clamp(0.0, 1.0);
    if (coin > 0) {
      canvas.drawCircle(Offset(32 + 26 * (1 - coin), 43), 12.5, Paint()..color = Brand.saffron.withValues(alpha: coin));
    }
  }

  @override
  bool shouldRepaint(DalMark old) => old.progress != progress || old.stroke != stroke;
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .16),
    decoration: BoxDecoration(color: Brand.cobalt, borderRadius: BorderRadius.circular(size * .28)),
    child: const CustomPaint(painter: DalMark()),
  );
}

/// The one big action button.
class BigButton extends StatelessWidget {
  const BigButton(this.label, {super.key, required this.onPressed, this.quiet = false});
  final String label;
  final VoidCallback? onPressed;
  final bool quiet;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? context.tones.surface2 : Brand.cobalt,
          foregroundColor: quiet ? context.tones.text : Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          textStyle: const TextStyle(fontFamily: 'Alexandria', fontSize: 18, fontWeight: FontWeight.w800),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: context.tones.surface,
    borderRadius: BorderRadius.circular(26),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Text(text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
  );
}

/// A rounded initial for a person.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 46});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: context.tones.surface2, borderRadius: BorderRadius.circular(size * .35)),
    child: Text(
      name.isEmpty ? '؟' : name.characters.first,
      style: TextStyle(fontSize: size * .38, fontWeight: FontWeight.w800, color: context.tones.accent),
    ),
  );
}

/// Phone numbers and codes always read left to right.
class Ltr extends StatelessWidget {
  const Ltr(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => Text(text, textDirection: TextDirection.ltr, style: style);
}

void toast(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(message, textAlign: TextAlign.center),
      behavior: SnackBarBehavior.floating,
    ),
  );

Future<T?> showPanelSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (c) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(18, 0, 18, 22 + MediaQuery.of(c).viewInsets.bottom),
    child: builder(c),
  ),
);

/// A wallet's name on one line. It shrinks to fit instead of being cut off.
class WalletLabel extends StatelessWidget {
  const WalletLabel(this.wallet, {super.key});
  final String wallet;
  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(walletNames[wallet]!, maxLines: 1, softWrap: false));
}

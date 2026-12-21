import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';

/// The look of the app. Its colour and cloth follow the outfit: wine and pinstripes on classic days, denim twill on casual ones,
/// olive on the day off. People who switched animations off on their phone get everything without movement.
const _seeds = {Genre.classic: Color(0xFF7A2E3E), Genre.casual: Color(0xFF2F5F8F)}, _rest = Color(0xFF5C6650);

/// Undyed wool, by day and by night. Every surface is this with some of the day's dye in it.
const _wool = {Brightness.light: Color(0xFFF6F2EC), Brightness.dark: Color(0xFF161416)};
Color dyed(Brightness b, Color dye, double share) => Color.lerp(_wool[b], dye, share)!;

ThemeData theme(Brightness b, [Genre? mood]) {
  final dye = _seeds[mood] ?? _rest, light = b == Brightness.light, strong = light ? dye : Color.lerp(dye, Colors.white, 0.55)!;
  final c = ColorScheme.fromSeed(seedColor: dye, brightness: b).copyWith(
      primary: strong, onPrimary: light ? Colors.white : const Color(0xFF161416), surface: _wool[b], surfaceContainerLowest: light ? const Color(0xFFFFFDFA) : const Color(0xFF211E21),
      surfaceContainerHigh: dyed(b, dye, light ? 0.12 : 0.22), primaryContainer: dyed(b, dye, light ? 0.24 : 0.5), onPrimaryContainer: light ? Color.lerp(dye, Colors.black, 0.45) : Colors.white,
      secondaryContainer: dyed(b, dye, light ? 0.18 : 0.42), onSecondaryContainer: light ? Color.lerp(dye, Colors.black, 0.45) : Colors.white);
  final base = ThemeData(colorScheme: c, fontFamily: 'Outfit');
  final t = base.textTheme;
  return base.copyWith(
      textTheme: t.copyWith(
          displaySmall: t.displaySmall?.copyWith(fontSize: 40, height: 1.05, fontWeight: FontWeight.w600, letterSpacing: -1),
          headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.5),
          titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          titleMedium: t.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 0)),
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, scrolledUnderElevation: 0, titleTextStyle: t.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: c.onSurface)),
      cardTheme: CardThemeData(elevation: 0, color: c.surfaceContainerLowest.withValues(alpha: b == Brightness.light ? 0.82 : 0.6), margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
      chipTheme: ChipThemeData(
          backgroundColor: c.surfaceContainerLowest, selectedColor: c.primary, checkmarkColor: c.onPrimary, side: BorderSide(color: c.outlineVariant), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          labelStyle: WidgetStateTextStyle.resolveWith((s) => t.labelLarge!.copyWith(color: s.contains(WidgetState.selected) ? c.onPrimary : c.onSurface))),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.surfaceContainerLowest),
              foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.onSurface))),
      floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: c.primary, foregroundColor: c.onPrimary),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface),
      dialogTheme: DialogThemeData(backgroundColor: c.surface),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: c.surfaceContainerLowest.withValues(alpha: 0.85), border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))));
}

bool still(BuildContext c) => MediaQuery.disableAnimationsOf(c);

/// Slow folds of cloth behind a screen. One round takes 40 seconds.
class Cloth extends StatefulWidget {
  const Cloth({super.key, required this.child, this.mood, this.moving = true});
  final Widget child;
  final Genre? mood;
  final bool moving;
  @override
  State<Cloth> createState() => _ClothState();
}

class _ClothState extends State<Cloth> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(seconds: 40), value: 0.15);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.moving && !still(context) ? a.repeat() : a.stop();
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ColoredBox(
        color: c.surface,
        child: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: CustomPaint(painter: _Folds(a, c))),
          RepaintBoundary(child: CustomPaint(painter: Weave(widget.mood, c.primary.withValues(alpha: c.brightness == Brightness.light ? 0.055 : 0.07)))),
          widget.child,
        ]));
  }
}

class _Folds extends CustomPainter {
  _Folds(this.a, this.c) : super(repaint: a);
  final Animation<double> a;
  final ColorScheme c;

  @override
  void paint(Canvas canvas, Size s) {
    final t = a.value * 2 * pi, light = c.brightness == Brightness.light;
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [dyed(c.brightness, c.primary, light ? 0.30 : 0.20), dyed(c.brightness, c.primary, light ? 0.08 : 0.05), dyed(c.brightness, c.primary, light ? 0.22 : 0.14)])
              .createShader(Offset.zero & s));
    for (var i = 0; i < 5; i++) {
      // Whole numbers of rounds, so that the movement has no visible start or end.
      final turn = t * (i.isEven ? 1 : -1), base = s.height * (0.12 + 0.2 * i), high = s.height * (0.05 + 0.012 * i);
      double y(double x) => base + high * sin(x * 2.2 + i * 1.7 + turn) + high * 0.5 * sin(x * 4.1 - i + turn * 2) + (x - 0.5) * s.height * 0.16;
      final p = Path()..moveTo(0, y(0));
      for (var k = 1; k <= 24; k++) {
        p.lineTo(s.width * k / 24, y(k / 24));
      }
      p
        ..lineTo(s.width, y(1) + s.height * 0.3)
        ..lineTo(0, y(0) + s.height * 0.3)
        ..close();
      // Bright along the edge and fading below it: that is what makes it read as a fold.
      canvas.drawPath(
          p,
          Paint()
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.primary.withValues(alpha: light ? 0.13 : 0.10), c.primary.withValues(alpha: 0)])
                .createShader(Rect.fromLTWH(0, base - high, s.width, s.height * 0.3)));
    }
  }

  @override
  bool shouldRepaint(_Folds o) => o.c != c;
}

/// Pinstripes, denim twill, or plain linen.
class Weave extends CustomPainter {
  const Weave(this.mood, this.colour, {this.scale = 1});
  final Genre? mood;
  final Color colour;
  final double scale;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = colour
      ..strokeWidth = scale;
    canvas.clipRect(Offset.zero & s);
    switch (mood) {
      case Genre.classic:
        for (var x = 9.0 * scale; x < s.width; x += 18 * scale) {
          canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
        }
      case Genre.casual:
        for (var x = -s.height; x < s.width; x += 6 * scale) {
          canvas.drawLine(Offset(x, s.height), Offset(x + s.height, 0), p);
        }
      case null:
        for (var x = 0.0; x < s.width; x += 10 * scale) {
          canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
        }
        for (var y = 0.0; y < s.height; y += 10 * scale) {
          canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
        }
    }
  }

  @override
  bool shouldRepaint(Weave o) => o.mood != mood || o.colour != colour;
}

/// A small cloth sample with the kind of day next to it.
class Swatch extends StatelessWidget {
  const Swatch(this.mood, this.label, {super.key});
  final Genre? mood;
  final String label;
  @override
  Widget build(BuildContext context) {
    final seed = _seeds[mood] ?? _rest;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(borderRadius: BorderRadius.circular(6), child: Container(width: 20, height: 20, color: seed, child: CustomPaint(painter: Weave(mood, Colors.white.withValues(alpha: 0.4), scale: 0.6)))),
      const SizedBox(width: 8), Flexible(child: Text(label, style: Theme.of(context).textTheme.titleMedium)),
    ]);
  }
}

/// Marks when a screen came up, so that only its first moment is animated and scrolling back is not.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child});
  final Widget child;
  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> {
  final since = Stopwatch()..start();
  @override
  Widget build(BuildContext context) => _Since(since, child: widget.child);
}

class _Since extends InheritedWidget {
  const _Since(this.watch, {required super.child});
  final Stopwatch watch;
  @override
  bool updateShouldNotify(_Since o) => false;
}

/// Rises softly into place, a little later than the one before it.
class Appear extends StatefulWidget {
  const Appear(this.index, {super.key, required this.child});
  final int index;
  final Widget child;
  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final int wait = 55 * min(widget.index, 7);
  late final a = AnimationController(vsync: this, duration: Duration(milliseconds: 480 + wait));
  late final way = CurvedAnimation(parent: a, curve: Interval(wait / (480 + wait), 1, curve: Curves.easeOutCubic));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (a.value > 0) return;
    final up = context.getInheritedWidgetOfExactType<_Since>()?.watch;
    still(context) || (up != null && up.elapsedMilliseconds > 1500) ? a.value = 1 : a.forward();
  }

  @override
  void dispose() {
    way.dispose();
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: way,
      child: AnimatedBuilder(animation: way, builder: (_, child) => Transform.translate(offset: Offset(0, 26 * (1 - way.value)), child: child), child: widget.child));
}

/// Gives way a little under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child});
  final Widget child;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  void _set(bool v) => setState(() => down = v);
  @override
  Widget build(BuildContext context) => Listener(
      onPointerDown: (_) => _set(true), onPointerUp: (_) => _set(false), onPointerCancel: (_) => _set(false),
      child: AnimatedScale(scale: down && !still(context) ? 0.97 : 1, duration: const Duration(milliseconds: 140), curve: Curves.easeOut, child: widget.child));
}

/// Content that is replaced fades over while the new one settles into place. Give the child a key.
class Change extends StatelessWidget {
  const Change({super.key, required this.child, this.pop = false});
  final Widget child;
  final bool pop;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
      duration: Duration(milliseconds: still(context) ? 0 : pop ? 450 : 520), reverseDuration: Duration(milliseconds: still(context) ? 0 : 200),
      switchInCurve: pop ? Curves.elasticOut : Curves.easeOutCubic, switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, a) => pop ? ScaleTransition(scale: a, child: child) : FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child)),
      child: child);
}

/// A band of light that passes over something that is still being made.
class Sheen extends StatefulWidget {
  const Sheen({super.key, required this.child});
  final Widget child;
  @override
  State<Sheen> createState() => _SheenState();
}

class _SheenState extends State<Sheen> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still(context) ? a.stop() : a.repeat();
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(
            child: IgnorePointer(
                child: RepaintBoundary(
                    child: AnimatedBuilder(
                        animation: a,
                        builder: (_, _) {
                          final x = -2.0 + 4 * Curves.easeInOut.transform(a.value);
                          return DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment(x - 0.7, -0.4), end: Alignment(x + 0.7, 0.4), colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0)])));
                        })))),
      ]);
}

/// Lists melt into the background at the top instead of being cut off.
class SoftTop extends StatelessWidget {
  const SoftTop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ShaderMask(
      blendMode: BlendMode.dstIn, shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: const [Colors.transparent, Colors.black], stops: [0, 14 / max(r.height, 15)]).createShader(r), child: child);
}

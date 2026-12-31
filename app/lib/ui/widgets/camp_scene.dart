import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/world.dart';

enum CampMode {
  flame('campfire'), dark('wind'), rain('rain');

  const CampMode(this.sound);
  final String sound;
}

/// The engine awards fire even for partial spending and for a free gift.
/// Never infer a failure just from rain or from the remaining inventory.
CampMode? campMode(Json stop, String weather, {String? shelter}) {
  if (shelter == 'roof' || shelter == 'open') return null;
  if (stop['nofire'] != true && (stop['free'] == true || toI(stop['matches']) > 0)) {
    return CampMode.flame;
  }
  const wetScenes = {'n1_rain_tarp', 'n3_wet_matches', 'n3_ladoga_storm', 'n4_thunderstorm'};
  return weather == 'rain' || wetScenes.contains(stop['scene'])
      ? CampMode.rain
      : CampMode.dark;
}

class CampScene extends StatefulWidget {
  const CampScene(this.mode, {super.key});
  final CampMode mode;

  @override
  State<CampScene> createState() => _CampSceneState();
}

class _CampSceneState extends State<CampScene> with WidgetsBindingObserver {
  final _time = ValueNotifier<double>(0);
  Timer? _timer;
  bool _enabled = false;
  bool _foreground = true;
  bool _lookingUp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    if (!_foreground || !_enabled) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
      final seconds = (_time.value + .05) % 120;
      _time.value = seconds;
      final phase = seconds % 15;
      final up = phase >= 4 && phase < 9;
      if (up != _lookingUp && widget.mode == CampMode.flame) {
        setState(() => _lookingUp = up);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: RepaintBoundary(
          child: Stack(fit: StackFit.expand, children: [
            Image.asset('assets/art/scenes/camp_${widget.mode.name}.webp',
                key: ValueKey(widget.mode), fit: BoxFit.cover, excludeFromSemantics: true),
            if (widget.mode == CampMode.flame)
              ClipPath(
                clipper: const _GazeClip(),
                child: AnimatedOpacity(
                  opacity: _lookingUp ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Image.asset('assets/art/scenes/camp_sky.webp',
                      fit: BoxFit.cover, excludeFromSemantics: true),
                ),
              ),
            RepaintBoundary(child: CustomPaint(painter: _Weather(widget.mode, _time))),
          ]),
        ),
      ),
    ),
  );
}

// Only the head and collar change between poses. The rest of the frame stays still.
class _GazeClip extends CustomClipper<Path> {
  const _GazeClip();

  @override
  Path getClip(Size size) => Path()..addOval(Rect.fromLTWH(
      size.width * .167, size.height * .26, size.width * .20, size.height * .26));

  @override
  bool shouldReclip(_GazeClip oldClipper) => false;
}

class _Weather extends CustomPainter {
  _Weather(this.mode, this.time) : super(repaint: time);
  final CampMode mode;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    canvas.save();
    canvas.scale(size.width / 1448, size.height / 1086);
    canvas.clipRRect(RRect.fromRectAndRadius(
        const Rect.fromLTRB(19, 16, 1429, 1070), const Radius.circular(48)));
    final p = Paint()..strokeCap = StrokeCap.round;
    if (mode == CampMode.rain) {
      for (var i = 0; i < 145; i++) {
        final depth = (i * .618) % 1;
        final y = (i * 197 + t * (520 + depth * 740)) % 1130;
        final x = (i * 593 - y * .09) % 1450;
        if (x > 1020 && x < 1240 && y > 550 && y < 790) continue;
        p..color = const Color(0xffc7e6ff).withOpacity(.10 + .26 * depth)
          ..strokeWidth = 1 + depth * 1.6;
        canvas.drawLine(Offset(x, y), Offset(x - 3, y + 14 + 23 * depth), p);
      }
    } else {
      for (var i = 0; i < 35; i++) {
        final s = .5 + .5 * math.sin(t * (1.2 + i % 4) + i * 7);
        p.color = const Color(0xffe6f4ff).withOpacity(.15 + .7 * s);
        canvas.drawCircle(Offset(630.0 + i * 211 % 448, 35.0 + i * 139 % 160), 1 + 2 * s, p);
      }
      final u = (t % 15 - 5.2) / .95;
      if (u >= 0 && u <= 1) {
        final head = Offset(1045 - u * 318, 42 + u * 167);
        final tail = head + const Offset(95, -50);
        final light = Colors.white.withOpacity(math.sin(math.pi * u));
        canvas.drawLine(tail, head, Paint()
          ..strokeWidth = 4
          ..shader = LinearGradient(colors: [light, const Color(0x00ffffff)],
              begin: Alignment.bottomLeft, end: Alignment.topRight)
              .createShader(Rect.fromPoints(head, tail)));
        canvas.drawCircle(head, 4, p..color = light);
      }
      if (mode == CampMode.flame) _fire(canvas, t);
    }
    canvas.restore();
  }

  void _fire(Canvas canvas, double t) {
    const center = Offset(778, 825);
    final pulse = .5 + .3 * math.sin(11 * t) + .2 * math.sin(17 * t);
    canvas.drawCircle(center, 255, Paint()..shader = RadialGradient(colors: [
      const Color(0xffffad38).withOpacity(.12 + .22 * pulse), const Color(0x00ff9616),
    ]).createShader(Rect.fromCircle(center: center, radius: 255)));
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 7; i++) {
      final x = 739.0 + 13 * i;
      final a = i * 3 + t * (6 + i % 3);
      final h = 70 + 42 * math.sin(a) + 60 * math.sin(i * math.pi / 6);
      final dx = 13 * math.sin(a * .7);
      final flame = Path()..moveTo(x - 14, 835)
        ..cubicTo(x - 23, 790, x + dx * 2, 840 - h * .65, x + dx, 835 - h)
        ..cubicTo(x + 24 + dx, 845 - h * .5, x + 7, 795, x + 14, 835)..close();
      canvas.drawPath(flame, Paint()..shader = const LinearGradient(
          begin: Alignment.bottomCenter, end: Alignment.topCenter,
          colors: [Color(0x00ffdf58), Color(0xafffee81), Color(0xafff7b12), Color(0x00ff4700)],
          stops: [0, .35, .76, 1]).createShader(flame.getBounds()));
    }
    for (var i = 0; i < 23; i++) {
      final u = (t / (1.3 + i % 5 * .35) + i * .618) % 1;
      final x = 778 + (i % 7 - 3) * (8 + u * 13) + 18 * math.sin(8 * u + i);
      final y = 817 - (210 + i % 6 * 34) * u;
      p..strokeWidth = 1.5 + 3 * (1 - u)
        ..color = const Color(0xffffba49).withOpacity(1 - u * u);
      canvas.drawLine(Offset(x, y), Offset(x + 2, y - 6), p);
    }
  }

  @override
  bool shouldRepaint(_Weather oldDelegate) => oldDelegate.mode != mode || oldDelegate.time != time;
}

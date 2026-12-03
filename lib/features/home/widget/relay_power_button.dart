import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hiddify/core/widget/ambient_motion.dart';
import 'package:hiddify/features/home/widget/relay_surface.dart';

class RelayPowerButton extends HookWidget {
  const RelayPowerButton({
    super.key,
    required this.title,
    required this.connected,
    required this.transitioning,
    required this.reduceMotion,
    this.onPressed,
    this.onErrorDetails,
    this.errorDetailsLabel,
  });

  final String title;
  final bool connected;
  final bool transitioning;
  final bool reduceMotion;
  final VoidCallback? onPressed;
  final VoidCallback? onErrorDetails;
  final String? errorDetailsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final noMotion = reduceMotion || MediaQuery.disableAnimationsOf(context);
    final visible = useValueListenable(appSeen);
    final focused = useValueListenable(windowFocused);
    final motion = useAnimationController(
      duration: transitioning ? const Duration(milliseconds: 1700) : const Duration(milliseconds: 4600),
    );
    useEffect(() {
      if (!noMotion && visible && focused && (connected || transitioning)) {
        motion.repeat();
      } else {
        motion.stop();
        motion.value = 0;
      }
      return null;
    }, [connected, transitioning, noMotion, visible, focused]);

    final highlight = connected ? const Color(0xffbe9bff) : const Color(0xff9170ff);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 202,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _Orbits(motion, highlight, connected || transitioning, transitioning)),
                ),
              ),
              Semantics(
                label: title,
                button: true,
                child: SizedBox.square(
                  dimension: 112,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: connected
                            ? const [Color(0xffbd9aff), relayViolet, Color(0xff41199f)]
                            : const [Color(0xff9271f3), Color(0xff6737db), Color(0xff391977)],
                      ),
                      border: Border.all(color: Colors.white54, width: 1.4),
                      boxShadow: [
                        BoxShadow(
                          color: relayViolet.withValues(alpha: .33),
                          offset: const Offset(0, 9),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onPressed,
                        child: const Center(
                          child: Icon(Icons.power_settings_new_rounded, color: Colors.white, size: 44),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: noMotion ? Duration.zero : const Duration(milliseconds: 220),
          child: Text(
            title,
            key: ValueKey(title),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: dark ? const Color(0xfff6edff) : const Color(0xff24153d),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (onErrorDetails case final handler?) TextButton(onPressed: handler, child: Text(errorDetailsLabel ?? '')),
      ],
    );
  }
}

class _Orbits extends CustomPainter {
  _Orbits(this.motion, this.color, this.active, this.searching) : super(repaint: motion);

  final Animation<double> motion;
  final Color color;
  final bool active;
  final bool searching;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final radius = math.min(size.width, size.height) / 2 - 4;
    for (final ring in [.65, .81, .94]) {
      paint.color = color.withValues(alpha: .25);
      canvas.drawCircle(center, radius * ring, paint);
    }

    for (var index = 0; index < 60; index++) {
      final angle = index * math.pi / 30;
      final vector = Offset(math.cos(angle), math.sin(angle));
      paint.color = color.withValues(alpha: index % 5 == 0 ? .66 : .28);
      canvas.drawLine(center + vector * (radius - (index % 5 == 0 ? 7 : 3)), center + vector * radius, paint);
    }
    if (!active) return;

    final angle = motion.value * 2 * math.pi - math.pi / 2;
    final sweepBounds = Rect.fromCircle(center: center, radius: radius * .94);
    final sweep = Paint()
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: [color.withValues(alpha: 0), color.withValues(alpha: 0), color.withValues(alpha: .55)],
        stops: const [0, .78, 1],
      ).createShader(sweepBounds);
    canvas.drawArc(sweepBounds, angle - 1.38, 1.37, true, sweep);
    paint
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.8
      ..color = color;
    canvas.drawArc(sweepBounds, angle - .74, .72, false, paint);
    final marker = center + Offset(math.cos(angle), math.sin(angle)) * radius * .94;
    canvas.drawCircle(marker, 7, Paint()..color = color.withValues(alpha: .28));
    canvas.drawCircle(marker, 3.1, Paint()..color = color);
    for (final phase in [0.0, .5]) {
      final progress = (motion.value + phase) % 1;
      paint
        ..strokeWidth = searching ? 2 : 1.2
        ..color = color.withValues(alpha: (1 - progress) * (searching ? .65 : .38));
      canvas.drawCircle(center, radius * (.60 + progress * .36), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _Orbits oldDelegate) =>
      oldDelegate.color != color || oldDelegate.active != active || oldDelegate.searching != searching;
}

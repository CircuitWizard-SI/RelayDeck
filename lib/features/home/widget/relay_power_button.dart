import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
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
    final motion = useAnimationController(
      duration: const Duration(milliseconds: 3200),
    );
    useEffect(() {
      if (!noMotion && (connected || transitioning)) {
        motion.repeat();
      } else {
        motion.stop();
        motion.value = 0;
      }
      return null;
    }, [connected, transitioning, noMotion]);

    final highlight = connected
        ? const Color(0xffbe9bff)
        : const Color(0xff9170ff);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 170,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Orbits(
                      motion,
                      highlight,
                      connected || transitioning,
                    ),
                  ),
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
                            ? const [
                                Color(0xffbd9aff),
                                relayViolet,
                                Color(0xff41199f),
                              ]
                            : const [
                                Color(0xff9271f3),
                                Color(0xff6737db),
                                Color(0xff391977),
                              ],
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
                          child: Icon(
                            Icons.power_settings_new_rounded,
                            color: Colors.white,
                            size: 44,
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
        AnimatedSwitcher(
          duration: noMotion
              ? Duration.zero
              : const Duration(milliseconds: 220),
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
        if (onErrorDetails case final handler?)
          TextButton(onPressed: handler, child: Text(errorDetailsLabel ?? '')),
      ],
    );
  }
}

class _Orbits extends CustomPainter {
  _Orbits(this.motion, this.color, this.active) : super(repaint: motion);

  final Animation<double> motion;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final radius in [64.0, 73.0, 82.0]) {
      paint.color = color.withValues(alpha: .22);
      canvas.drawCircle(center, radius, paint);
    }
    if (!active) return;
    final angle = motion.value * 2 * math.pi - math.pi / 2;
    paint
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 73),
      angle - .58,
      .58,
      false,
      paint,
    );
    final marker = center + Offset(math.cos(angle), math.sin(angle)) * 73;
    canvas.drawCircle(marker, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _Orbits oldDelegate) =>
      oldDelegate.color != color || oldDelegate.active != active;
}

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
    this.degraded = false,
    this.onPressed,
    this.onErrorDetails,
    this.errorDetailsLabel,
  });

  final String title;
  final bool connected;
  final bool transitioning;
  final bool reduceMotion;
  final bool degraded;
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
    final pressed = useState(false);

    final motion = useAnimationController(
      duration: transitioning ? const Duration(milliseconds: 1500) : const Duration(milliseconds: 4400),
    );
    useEffect(() {
      if (!noMotion && visible && focused && (connected || transitioning || degraded)) {
        motion.repeat();
      } else {
        motion.stop();
        motion.value = 0;
      }
      return null;
    }, [connected, transitioning, degraded, noMotion, visible, focused]);

    final (orbitColor, secondaryOrbit, coreColors, badgeColor) = switch ((connected, transitioning, degraded)) {
      (_, true, _) => (
        relayCyan,
        const Color(0xffb794ff),
        const [Color(0xff9f7aea), relayViolet, Color(0xff1e3a8a)],
        relayCyan,
      ),
      (_, _, true) => (
        relayAmber,
        relayRose,
        const [Color(0xffffb562), Color(0xffe0662c), Color(0xff7c2015)],
        relayAmber,
      ),
      (true, _, _) => (
        relayMint,
        relayCyan,
        const [Color(0xff42f5c5), Color(0xff10b981), Color(0xff1d2b78)],
        relayEmerald,
      ),
      _ => (
        const Color(0xff8e7cc3),
        const Color(0xff6b5ca5),
        dark
            ? const [Color(0xff52407c), Color(0xff312354), Color(0xff1a1230)]
            : const [Color(0xff8f74e8), Color(0xff6744cf), Color(0xff42228f)],
        theme.colorScheme.onSurfaceVariant,
      ),
    };

    final activeMotion = connected || transitioning || degraded;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 214,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Orbits(
                      motion: motion,
                      primary: orbitColor,
                      secondary: secondaryOrbit,
                      active: activeMotion,
                      searching: transitioning,
                      dark: dark,
                    ),
                  ),
                ),
              ),
              Semantics(
                label: title,
                button: true,
                child: AnimatedScale(
                  scale: pressed.value ? .93 : 1.0,
                  duration: noMotion ? Duration.zero : const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  child: AnimatedContainer(
                    duration: noMotion ? Duration.zero : const Duration(milliseconds: 340),
                    curve: Curves.easeOutCubic,
                    width: 118,
                    height: 118,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: coreColors,
                      ),
                      border: Border.all(
                        color: activeMotion
                            ? orbitColor.withValues(alpha: .82)
                            : Colors.white.withValues(alpha: dark ? .24 : .52),
                        width: activeMotion ? 2.0 : 1.4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (activeMotion ? orbitColor : relayViolet).withValues(alpha: activeMotion ? .44 : .25),
                          offset: const Offset(0, 10),
                          blurRadius: activeMotion ? 28 : 18,
                          spreadRadius: activeMotion ? 1 : 0,
                        ),
                        if (activeMotion)
                          BoxShadow(
                            color: secondaryOrbit.withValues(alpha: .28),
                            blurRadius: 38,
                            spreadRadius: -2,
                          ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onPressed,
                        onHighlightChanged: (value) => pressed.value = value,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Subtle specular arc at top-left of the power core
                            Positioned(
                              top: 6,
                              left: 18,
                              right: 18,
                              height: 36,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(60),
                                      bottom: Radius.circular(20),
                                    ),
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.white.withValues(alpha: .30),
                                        Colors.white.withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Icon(
                              degraded
                                  ? Icons.bolt_rounded
                                  : connected
                                  ? Icons.power_settings_new_rounded
                                  : Icons.power_settings_new_rounded,
                              color: Colors.white,
                              size: 46,
                              shadows: [
                                Shadow(color: Colors.black.withValues(alpha: .28), blurRadius: 8),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: noMotion ? Duration.zero : const Duration(milliseconds: 220),
          child: RelayStatusPill(
            key: ValueKey('$title-$connected-$transitioning-$degraded'),
            label: title,
            color: badgeColor,
            showDot: activeMotion,
            icon: activeMotion ? null : Icons.power_off_rounded,
          ),
        ),
        if (onErrorDetails case final handler?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: TextButton(onPressed: handler, child: Text(errorDetailsLabel ?? '')),
          ),
      ],
    );
  }
}

class _Orbits extends CustomPainter {
  _Orbits({
    required this.motion,
    required this.primary,
    required this.secondary,
    required this.active,
    required this.searching,
    required this.dark,
  }) : super(repaint: motion);

  final Animation<double> motion;
  final Color primary;
  final Color secondary;
  final bool active;
  final bool searching;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 5;

    // Ambient halo behind the button core
    if (active) {
      final breath = .85 + .15 * math.sin(motion.value * 2 * math.pi);
      canvas.drawCircle(
        center,
        radius * .92,
        Paint()
          ..shader = RadialGradient(
            colors: [
              primary.withValues(alpha: (dark ? .24 : .16) * breath),
              secondary.withValues(alpha: (dark ? .08 : .05) * breath),
              primary.withValues(alpha: 0),
            ],
            stops: const [0, .58, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius * .92)),
      );
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final ring in [.64, .80, .94]) {
      paint.color = primary.withValues(alpha: active ? .26 : .18);
      canvas.drawCircle(center, radius * ring, paint);
    }

    // 60-tick telemetry dial
    for (var index = 0; index < 60; index++) {
      final angle = index * math.pi / 30;
      final vector = Offset(math.cos(angle), math.sin(angle));
      final major = index % 5 == 0;
      paint
        ..strokeWidth = major ? 1.4 : .9
        ..color = primary.withValues(alpha: major ? (active ? .72 : .42) : (active ? .28 : .16));
      canvas.drawLine(center + vector * (radius - (major ? 7.5 : 3.2)), center + vector * radius, paint);
    }
    if (!active) return;

    // Outer sweeping radar arc + glowing comet marker
    final angle = motion.value * 2 * math.pi - math.pi / 2;
    final outerBounds = Rect.fromCircle(center: center, radius: radius * .94);
    final sweep = Paint()
      ..shader = SweepGradient(
        transform: GradientRotation(angle),
        colors: [primary.withValues(alpha: 0), primary.withValues(alpha: 0), primary.withValues(alpha: .42)],
        stops: const [0, .74, 1],
      ).createShader(outerBounds);
    canvas.drawArc(outerBounds, angle - 1.45, 1.44, true, sweep);

    paint
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.0
      ..color = primary;
    canvas.drawArc(outerBounds, angle - .78, .76, false, paint);

    final marker = center + Offset(math.cos(angle), math.sin(angle)) * radius * .94;
    canvas.drawCircle(marker, 8, Paint()..color = primary.withValues(alpha: .32));
    canvas.drawCircle(marker, 3.4, Paint()..color = Colors.white);

    // Counter-rotating secondary telemetry arc on middle ring
    final counterAngle = -motion.value * 2 * math.pi + math.pi / 3;
    final midBounds = Rect.fromCircle(center: center, radius: radius * .80);
    paint
      ..strokeWidth = 2.0
      ..color = secondary.withValues(alpha: .82);
    canvas.drawArc(midBounds, counterAngle, .95, false, paint);
    final counterMarker = center + Offset(math.cos(counterAngle), math.sin(counterAngle)) * radius * .80;
    canvas.drawCircle(counterMarker, 4.8, Paint()..color = secondary.withValues(alpha: .28));
    canvas.drawCircle(counterMarker, 2.2, Paint()..color = secondary);

    // Expanding pulse waves
    for (final phase in [0.0, .5]) {
      final progress = (motion.value + phase) % 1;
      paint
        ..strokeWidth = searching ? 2.1 : 1.2
        ..color = primary.withValues(alpha: (1 - progress) * (searching ? .68 : .36));
      canvas.drawCircle(center, radius * (.58 + progress * .38), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _Orbits oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.active != active ||
      oldDelegate.searching != searching ||
      oldDelegate.dark != dark;
}

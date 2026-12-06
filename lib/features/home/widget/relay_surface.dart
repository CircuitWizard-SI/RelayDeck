import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const relayViolet = Color(0xff6d3df5);
const relayCyan = Color(0xff22d3ee);
const relayEmerald = Color(0xff10b981);
const relayMint = Color(0xff2ef2b8);
const relayAmber = Color(0xfff59e0b);
const relayRose = Color(0xfff43f5e);

const _lightCanvas = Color(0xfff6f3fe);
const _darkCanvas = Color(0xff0f0a1d);

class RelaySurface extends StatelessWidget {
  const RelaySurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.active = false,
    this.accentColor,
    this.borderRadius = 22,
    this.glow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool active;
  final Color? accentColor;
  final double borderRadius;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final accent = accentColor ?? s.primary;
    final borderColor = active || accentColor != null
        ? accent.withValues(alpha: dark ? .72 : .55)
        : (dark ? Colors.white.withValues(alpha: .10) : s.outlineVariant.withValues(alpha: .85));

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: borderColor, width: active ? 1.35 : 1),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              (accentColor ?? relayViolet).withValues(alpha: dark ? (active ? .18 : .11) : (active ? .06 : .025)),
              s.surfaceContainerLowest,
            ),
            Color.alphaBlend(relayViolet.withValues(alpha: dark ? .08 : .03), s.surfaceContainerLow),
            Color.alphaBlend(
              (accentColor ?? relayViolet).withValues(alpha: dark ? (active ? .26 : .20) : (active ? .13 : .08)),
              s.surfaceContainerHigh,
            ),
          ],
          stops: const [0, .58, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : relayViolet).withValues(alpha: dark ? .36 : .10),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
          if (active || glow)
            BoxShadow(
              color: accent.withValues(alpha: dark ? .24 : .16),
              blurRadius: 26,
              spreadRadius: -4,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class RelayStage extends StatelessWidget {
  const RelayStage({super.key, required this.child, this.maxWidth = 1140});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: IgnorePointer(
            child: CustomPaint(painter: _StageGrid(s.primary, dark: dark)),
          ),
        ),
        SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SizedBox.expand(child: child),
            ),
          ),
        ),
      ],
    );
  }
}

class _StageGrid extends CustomPainter {
  _StageGrid(this.color, {required this.dark});

  final Color color;
  final bool dark;

  Size? _cachedSize;
  List<Offset>? _cachedPoints;

  List<Offset> _pointsFor(Size size) {
    if (_cachedSize == size && _cachedPoints != null) return _cachedPoints!;
    final points = <Offset>[];
    for (double y = 18; y < size.height; y += 26) {
      for (double x = 18; x < size.width; x += 26) {
        points.add(Offset(x, y));
      }
    }
    _cachedSize = size;
    _cachedPoints = points;
    return points;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Upper-right aurora violet glow
    final violetGlow = Alignment.topRight.alongSize(size) + const Offset(-84, 72);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: dark ? .20 : .13), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: violetGlow, radius: math.min(size.width * .78, 560))),
    );

    // Lower-left cyan counter-glow for subtle depth
    final cyanGlow = Alignment.bottomLeft.alongSize(size) + const Offset(72, -96);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [relayCyan.withValues(alpha: dark ? .11 : .07), relayCyan.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: cyanGlow, radius: math.min(size.width * .68, 440))),
    );

    // Batched telemetry dot matrix (single drawPoints call instead of thousands of drawCircle calls)
    final points = _pointsFor(size);
    if (points.isNotEmpty) {
      final dotPaint = Paint()
        ..color = color.withValues(alpha: dark ? .11 : .08)
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(ui.PointMode.points, points, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_StageGrid oldDelegate) => color != oldDelegate.color || dark != oldDelegate.dark;
}

class RelayGlyph extends StatelessWidget {
  const RelayGlyph(this.icon, {super.key, this.active = false, this.accentColor, this.size = 42});

  final IconData icon;
  final bool active;
  final Color? accentColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? s.primary;
    return Container(
      alignment: Alignment.center,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .32),
        gradient: active
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent, Color.lerp(accent, relayViolet, .35) ?? accent],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: dark ? .24 : .14),
                  accent.withValues(alpha: dark ? .12 : .07),
                ],
              ),
        border: Border.all(color: accent.withValues(alpha: active ? .45 : .24)),
        boxShadow: active
            ? [BoxShadow(color: accent.withValues(alpha: .28), blurRadius: 12, offset: const Offset(0, 3))]
            : null,
      ),
      child: Icon(icon, color: active ? Colors.white : accent, size: size * .50),
    );
  }
}

class RelaySectionTitle extends StatelessWidget {
  const RelaySectionTitle({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
    this.accentColor,
    this.active = false,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;
  final Color? accentColor;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        RelayGlyph(icon, accentColor: accentColor, active: active),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              if (detail != null)
                Text(
                  detail!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}

class RelayStatusPill extends StatelessWidget {
  const RelayStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.showDot = false,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool showDot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: dark ? .18 : .12),
        border: Border.all(color: color.withValues(alpha: dark ? .42 : .30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [BoxShadow(color: color.withValues(alpha: .75), blurRadius: 6)],
              ),
            ),
            const SizedBox(width: 6),
          ] else if (icon != null) ...[
            Icon(icon, size: compact ? 13 : 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: dark ? Color.lerp(color, Colors.white, .25) : color,
                fontWeight: FontWeight.w700,
                fontFeatures: const [ui.FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RelayMetricTile extends StatelessWidget {
  const RelayMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.accentColor,
    this.icon,
  });

  final String label;
  final String value;
  final Color? accentColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? s.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Color.alphaBlend(accent.withValues(alpha: dark ? .10 : .05), s.surfaceContainerLow),
        border: Border.all(color: accent.withValues(alpha: dark ? .24 : .16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12, color: accent),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: s.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: accentColor != null ? (dark ? Color.lerp(accent, Colors.white, .25) : accent) : s.onSurface,
              fontFeatures: const [ui.FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

Future<T?> showRelayModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 560,
  double maxHeightFactor = .84,
  EdgeInsetsGeometry contentPadding = const EdgeInsets.fromLTRB(16, 10, 16, 14),
}) {
  final noMotion = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(maxWidth: maxWidth),
    sheetAnimationStyle: noMotion
        ? AnimationStyle.noAnimation
        : const AnimationStyle(duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 210)),
    builder: (sheetContext) {
      final s = Theme.of(sheetContext).colorScheme;
      return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        child: RelaySurface(
          padding: EdgeInsets.zero,
          borderRadius: 26,
          glow: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * maxHeightFactor),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: [
                          s.primary.withValues(alpha: .45),
                          relayCyan.withValues(alpha: .45),
                        ],
                      ),
                    ),
                  ),
                ),
                Flexible(
                  child: Padding(padding: contentPadding, child: builder(sheetContext)),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class RelayPageBanner extends StatelessWidget {
  const RelayPageBanner({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.accentColor,
    this.active = false,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Color? accentColor;
  final bool active;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return RelaySurface(
      active: active,
      accentColor: accentColor,
      glow: active,
      child: RelaySectionTitle(
        icon: icon,
        title: title,
        detail: detail,
        accentColor: accentColor,
        active: active,
        action: trailing,
      ),
    );
  }
}

class RelaySettingsGroup extends StatelessWidget {
  const RelaySettingsGroup({
    super.key,
    required this.children,
    this.title,
    this.icon,
    this.accentColor,
    this.active = false,
  });

  final List<Widget> children;
  final String? title;
  final IconData? icon;
  final Color? accentColor;
  final bool active;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final accent = accentColor ?? s.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title case final heading?)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: accent),
                  const SizedBox(width: 6),
                ],
                Text(
                  heading,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                  ),
                ),
              ],
            ),
          ),
        RelaySurface(
          padding: const EdgeInsets.symmetric(vertical: 4),
          borderRadius: 20,
          active: active,
          accentColor: active ? accent : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 56,
                    endIndent: 16,
                    color: s.outlineVariant.withValues(alpha: .42),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class RelayScan extends StatelessWidget {
  const RelayScan({super.key, required this.active, this.accentColor});

  final bool active;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final color = accentColor ?? s.primary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: !active || MediaQuery.disableAnimationsOf(context)
          ? ColoredBox(color: active ? color : s.outlineVariant.withValues(alpha: .5), child: const SizedBox(height: 3))
          : LinearProgressIndicator(minHeight: 3, color: color, backgroundColor: color.withValues(alpha: .16)),
    );
  }
}

ThemeData relayTheme(ThemeData theme, {bool trueBlack = false}) {
  final dark = theme.brightness == Brightness.dark;
  final s = ColorScheme.fromSeed(seedColor: relayViolet, brightness: theme.brightness);
  final canvas = trueBlack
      ? Colors.black
      : dark
      ? _darkCanvas
      : _lightCanvas;
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  final buttonRound = RoundedRectangleBorder(borderRadius: BorderRadius.circular(15));
  final typography = theme.textTheme.copyWith(
    titleLarge: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.35),
    titleMedium: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    headlineSmall: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6),
  );
  return theme.copyWith(
    colorScheme: s,
    scaffoldBackgroundColor: canvas,
    textTheme: typography,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: s.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: typography.titleLarge?.copyWith(color: s.onSurface),
    ),
    cardTheme: CardThemeData(
      shape: round.copyWith(side: BorderSide(color: s.outlineVariant)),
      color: s.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shadowColor: s.primary.withValues(alpha: .18),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: buttonRound,
        textStyle: typography.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: buttonRound,
        side: BorderSide(color: s.outlineVariant),
        textStyle: typography.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: s.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      shape: round,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: trueBlack ? Colors.black : s.surfaceContainerLow,
      indicatorColor: s.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(typography.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: trueBlack ? Colors.black : s.surfaceContainerLow,
      indicatorColor: s.primaryContainer,
      selectedIconTheme: IconThemeData(color: s.onPrimaryContainer),
      selectedLabelTextStyle: typography.labelLarge?.copyWith(color: s.onPrimaryContainer, fontWeight: FontWeight.w800),
      unselectedLabelTextStyle: typography.labelLarge?.copyWith(color: s.onSurfaceVariant),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: s.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: s.outlineVariant),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: s.surfaceContainerHigh,
      shape: round.copyWith(side: BorderSide(color: s.outlineVariant)),
    ),
    dialogTheme: DialogThemeData(
      shape: round.copyWith(side: BorderSide(color: s.outlineVariant)),
      backgroundColor: s.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: s.primary,
      foregroundColor: s.onPrimary,
      shape: round,
    ),
    dividerTheme: DividerThemeData(color: s.outlineVariant.withValues(alpha: .7), thickness: 1),
  );
}

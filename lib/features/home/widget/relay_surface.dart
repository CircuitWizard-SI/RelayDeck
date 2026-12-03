import 'dart:math' as math;

import 'package:flutter/material.dart';

const relayViolet = Color(0xff6d3df5);
const _lightCanvas = Color(0xfff7f4fd);
const _darkCanvas = Color(0xff160f24);

class RelaySurface extends StatelessWidget {
  const RelaySurface({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.active = false});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: active ? s.primary : s.outlineVariant),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(relayViolet.withValues(alpha: dark ? .12 : .025), s.surfaceContainerLowest),
            Color.alphaBlend(relayViolet.withValues(alpha: dark ? .09 : .035), s.surfaceContainerLow),
            Color.alphaBlend(relayViolet.withValues(alpha: dark ? .27 : .10), s.surfaceContainerHigh),
          ],
          stops: const [0, .64, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : relayViolet).withValues(alpha: dark ? .32 : .12),
            blurRadius: 20,
            offset: const Offset(0, 8),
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
    final s = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _StageGrid(s.primary),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: SizedBox.expand(child: child),
          ),
        ),
      ),
    );
  }
}

class _StageGrid extends CustomPainter {
  const _StageGrid(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Alignment.topRight.alongSize(size) + const Offset(-96, 80);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: .14), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: glow, radius: math.min(size.width * .72, 530))),
    );

    final paint = Paint()..color = color.withValues(alpha: .09);
    for (double y = 18; y < size.height; y += 24) {
      for (double x = 18; x < size.width; x += 24) {
        canvas.drawCircle(Offset(x, y), .8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StageGrid oldDelegate) => color != oldDelegate.color;
}

class RelayGlyph extends StatelessWidget {
  const RelayGlyph(this.icon, {super.key, this.active = false});

  final IconData icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.center,
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: active ? s.primary : s.primaryContainer,
        border: Border.all(color: s.primary.withValues(alpha: .18)),
      ),
      child: Icon(icon, color: active ? s.onPrimary : s.onPrimaryContainer, size: 22),
    );
  }
}

class RelaySectionTitle extends StatelessWidget {
  const RelaySectionTitle({super.key, required this.icon, required this.title, this.detail, this.action});

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        RelayGlyph(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (detail != null)
                Text(detail!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
        if (action != null) action!,
      ],
    );
  }
}

class RelayScan extends StatelessWidget {
  const RelayScan({super.key, required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: !active || MediaQuery.disableAnimationsOf(context)
          ? ColoredBox(color: active ? s.primary : s.outlineVariant, child: const SizedBox(height: 3))
          : LinearProgressIndicator(minHeight: 3, color: s.primary, backgroundColor: s.primaryContainer),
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
    listTileTheme: ListTileThemeData(
      iconColor: s.onSurfaceVariant,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      shape: round,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: s.surfaceContainerLow,
      indicatorColor: s.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(typography.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: s.surfaceContainerLow,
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
    dividerTheme: DividerThemeData(color: s.outlineVariant, thickness: 1),
  );
}

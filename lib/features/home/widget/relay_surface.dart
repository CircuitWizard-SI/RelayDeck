import 'package:flutter/material.dart';

const relayViolet = Color(0xff6d3df5);

class RelaySurface extends StatelessWidget {
  const RelaySurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xff2b2045), Color(0xff20182f)]
              : const [Colors.white, Color(0xfff3edff)],
        ),
        border: Border.all(
          color: dark ? const Color(0xff594180) : const Color(0xffe6d8fe),
        ),
        boxShadow: [
          BoxShadow(
            color: dark ? Colors.black38 : const Color(0x1a5124b6),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

ThemeData relayTheme(ThemeData theme) {
  return theme.copyWith(
    colorScheme: ColorScheme.fromSeed(
      seedColor: relayViolet,
      brightness: theme.brightness,
    ),
    scaffoldBackgroundColor: theme.brightness == Brightness.dark
        ? const Color(0xff171125)
        : const Color(0xfff8f7fc),
  );
}

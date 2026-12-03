import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:hiddify/utils/utils.dart';

enum TransitionType { slide, fade }

Page<dynamic> customTransition(TransitionType transition, LocalKey pageKey, Widget child) {
  // On iOS, use CupertinoPage so pages get the native interactive (edge-swipe)
  // back gesture. CustomTransitionPage does not support that gesture.
  if (PlatformUtils.isIOS) {
    return CupertinoPage<dynamic>(key: pageKey, child: child);
  }
  return CustomTransitionPage<dynamic>(
    key: pageKey,
    child: child,
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final motion = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: motion,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: transition == TransitionType.slide ? const Offset(.055, .02) : const Offset(0, .035),
            end: Offset.zero,
          ).animate(motion),
          textDirection: Directionality.of(context),
          child: child,
        ),
      );
    },
  );
}

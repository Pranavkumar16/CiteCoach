import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// A pushed reader returns to its caller. A direct link has no caller.
class ReaderNavigation extends StatelessWidget {
  const ReaderNavigation(
      {super.key, required this.child, required this.fallback});
  final Widget child;
  final String fallback;

  static void leave(BuildContext context, String fallback) {
    if (ModalRoute.of(context)?.isCurrent == false) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(fallback);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: context.canPop(),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && context.mounted) leave(context, fallback);
        },
        child: child,
      );
}

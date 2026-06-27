import 'package:flutter/material.dart';

class NoBackGesture extends StatelessWidget {
  final Widget child;

  const NoBackGesture({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // block automatic pop
      onPopInvoked: (didPop) {
        // Do nothing — this blocks system back
      },
      child: child,
    );
  }
}
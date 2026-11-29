import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const SystemUiOverlayStyle whiteStatusBarStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.white,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemStatusBarContrastEnforced: false,
);

class WhiteStatusBar extends StatelessWidget {
  const WhiteStatusBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: whiteStatusBarStyle,
      child: ColoredBox(
        color: Colors.white,
        child: SafeArea(bottom: false, left: false, right: false, child: child),
      ),
    );
  }
}

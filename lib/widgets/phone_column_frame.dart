import 'package:flutter/material.dart';

import '../platform/host.dart';

/// Windows 上把整页收进手机宽度。安卓不挂这个组件。
class PhoneColumnFrame extends StatelessWidget {
  const PhoneColumnFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: phoneColumnMaxWidth),
          child: child,
        ),
      ),
    );
  }
}

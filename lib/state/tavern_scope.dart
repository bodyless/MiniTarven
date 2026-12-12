import 'package:flutter/material.dart';

import 'tavern_controller.dart';

class TavernScope extends InheritedNotifier<TavernController> {
  const TavernScope({super.key, required TavernController controller, required super.child})
      : super(notifier: controller);

  static TavernController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<TavernScope>();
    assert(scope != null, 'TavernScope 不在树上');
    return scope!.notifier!;
  }
}

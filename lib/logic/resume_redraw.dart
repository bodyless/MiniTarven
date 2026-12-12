import 'dart:async';

import 'package:flutter/widgets.dart';

/// 回到前台后补画的时间点。新表面经常晚于 onResume 才挂上，只画一次会落空。
const resumeRedrawDelays = <Duration>[
  Duration.zero,
  Duration(milliseconds: 300),
  Duration(milliseconds: 800),
];

/// 回到前台时按 [delays] 多次调用 [redraw]。离开前台或销毁时取消还没触发的补画。
class ResumeRedraw {
  ResumeRedraw(this.redraw, {this.delays = resumeRedrawDelays});

  final void Function() redraw;
  final List<Duration> delays;
  final List<Timer> _timers = [];

  void onLifecycle(AppLifecycleState state) {
    _cancel();
    if (state != AppLifecycleState.resumed) return;
    for (final delay in delays) {
      _timers.add(Timer(delay, redraw));
    }
  }

  void dispose() => _cancel();

  void _cancel() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }
}

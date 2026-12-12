import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/app.dart';
import 'package:mini_tarven/logic/resume_redraw.dart';

void main() {
  test('应用本身能构造', () {
    expect(const MiniTarvenApp(), isA<MiniTarvenApp>());
  });

  testWidgets('回到前台会按延迟补画，离开前台会取消还没到的补画', (tester) async {
    final redraws = <int>[];
    final redraw = ResumeRedraw(
      () => redraws.add(redraws.length),
      delays: const [Duration.zero, Duration(milliseconds: 300)],
    );
    redraw.onLifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
    expect(redraws, isEmpty);

    redraw.onLifecycle(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 1));
    expect(redraws, [0]);

    redraw.onLifecycle(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 300));
    expect(redraws, [0]);

    redraw.onLifecycle(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 300));
    expect(redraws, [0, 1, 2]);
    redraw.dispose();
  });

  test('默认补画不止一次，并且一次比一次晚', () {
    expect(resumeRedrawDelays.length, greaterThan(1));
    for (var i = 1; i < resumeRedrawDelays.length; i++) {
      expect(resumeRedrawDelays[i] > resumeRedrawDelays[i - 1], isTrue);
    }
  });
}

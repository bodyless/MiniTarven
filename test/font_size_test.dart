import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_tarven/models/app_settings.dart';
import 'package:mini_tarven/screens/settings_screen.dart';
import 'package:mini_tarven/services/repository.dart';
import 'package:mini_tarven/state/tavern_controller.dart';
import 'package:mini_tarven/state/tavern_scope.dart';
import 'package:mini_tarven/theme/tavern_theme.dart';

void main() {
  test('四档字号的倍率', () {
    expect(AppSettings(fontSize: AppSettings.fontSmall).textScale, 0.8);
    expect(AppSettings(fontSize: AppSettings.fontMedium).textScale, 1);
    expect(AppSettings(fontSize: AppSettings.fontLarge).textScale, 1.25);
    expect(AppSettings(fontSize: AppSettings.fontExtraLarge).textScale, 1.5);
    expect(AppSettings(fontSize: 'nope').textScale, 1);
  });

  test('特大字号能保存并读回，不认识的值回到中', () {
    final saved = AppSettings.fromJson(AppSettings(fontSize: AppSettings.fontExtraLarge).toJson());
    expect(saved.fontSize, AppSettings.fontExtraLarge);
    expect(saved.textScale, AppSettings.textScaleExtraLarge);

    final fallback = AppSettings.fromJson({'fontSize': 'huge'});
    expect(fallback.fontSize, AppSettings.fontMedium);
  });

  testWidgets('显示页有特大，不列出各档倍率', (tester) async {
    final settings = AppSettings();
    settings.ensureCollections();
    final controller = TavernController(Repository(Directory.systemTemp.createTempSync('font-size')));
    controller.settings = settings;

    await tester.pumpWidget(MaterialApp(
      theme: tavernTheme(),
      home: TavernScope(controller: controller, child: const SettingsScreen()),
    ));
    await tester.tap(find.text('显示'));
    await tester.pumpAndSettle();

    expect(find.text('特大'), findsOneWidget);
    expect(find.textContaining('倍'), findsNothing);
  });
}
